#!/usr/bin/env bash
# ---
# title: k8s_test
# description: 로컬 k3s(개발 VM 안) 플랫폼 테스트 — 가짜 systemctl·sudo·podman·k3s·kubectl·curl 로 k8s.sh 사전 검사(VM 메모리·Testcontainers·SonarQube·예산 초과 거부)와 up·profile·smoke·stop·down 절차, 이미지 import·Secret·Job 실패·끈 프로필 PVC 삭제, k3s API 준비 대기·일시 오류 재시도, k3s-install.sh 고정 버전·멱등, test·test-integration·e2e·Makefile 의 k3s 자동 정지, 매니페스트 렌더의 resources·예산·오프라인 스키마 검증을 검증
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2027-01-01'
# ---
# shellcheck disable=SC2016 # sh -c '...' 안의 $ 는 하위 셸에서 풀린다
# [설계 메모] 로컬 k3s 플랫폼 테스트 (TASK-36). scripts/test.sh 가 호출한다.
#   - 매니페스트: kubectl kustomize 렌더 + kubeconform 오프라인 검증(scripts/k8s-validate.sh), 모든 컨테이너의 requests/limits,
#     프로필 예산(deploy/k8s/budgets.txt) ≥ 매니페스트의 메모리 한도 합계, Flyway 마이그레이션 Job, imagePullPolicy: Never
#   - 절차 강제: scripts/k8s.sh 의 사전 검사(VM 메모리·Testcontainers·SonarQube·예산), make test·test-integration·e2e 의 k3s 자동 정지
#   - 설치: deploy/rocky/k3s-install.sh 의 고정 버전·sha256·부팅 때 켜지 않기·metrics-server 끔·멱등(가짜 curl·rpm·dnf·sha256sum)
# 실제 VM·k3s·Podman 은 부르지 않는다(PATH 앞에 둔 가짜 명령, VM_PROXY=0). 렌더 검사는 진짜 kubectl(kustomize 내장)을 쓰고,
# kubectl·kubeconform 이 없으면 경고 후 건너뛴다(REQUIRE_LINTERS=1 이면 실패 — CI).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1

failures=0
passes=0
OUT=""
RC=0

check() {  # ---- 1
  local name="$1"; shift
  local out
  if out="$("$@" 2>&1)"; then
    passes=$((passes + 1)); echo "  ok   - $name"
  else
    failures=$((failures + 1)); echo "  FAIL - $name"
    printf '%s\n' "$out" | sed 's/^/         | /' | tail -40
  fi
}
run_capture() { OUT="$("$@" 2>&1)"; RC=$?; }
has_text() { grep -qF -- "$1" <<<"$OUT" || { echo "missing text: $1"; echo "--- output:"; echo "$OUT"; return 1; }; }
lacks_text() { ! grep -qF -- "$1" <<<"$OUT" || { echo "unexpected text: $1"; echo "--- output:"; echo "$OUT"; return 1; }; }
rc_is() { [ "$RC" = "$1" ] || { echo "rc=$RC (기대 $1)"; echo "$OUT"; return 1; }; }
need_tool() {
  if command -v "$1" >/dev/null 2>&1; then return 0; fi
  if [ "${REQUIRE_LINTERS:-0}" = 1 ]; then echo "  FAIL - $1 이 없다(REQUIRE_LINTERS=1)"; failures=$((failures + 1)); else echo "  WARNING: $1 이 없어 건너뛴다" >&2; fi
  return 1
}

# YAML → JSON 은 고정 버전 yq(TASK-64#6: 개발 VM 은 deploy/rocky/install.sh, CI 는 ci.yml 이 같은 버전을 설치)로 바꿔 jq 로 본다.
# 여러 문서를 JSON 배열 한 줄로, 빈 문서(null)는 뺀다
y2j() { yq ea -o=json -I=0 '[.] | map(select(. != null))'; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "k8s tests"

FAKE="$TMP/fake"  # ---- 2
mkdir -p "$FAKE/bin" "$FAKE/state"
export FAKE_STATE="$FAKE/state" FAKE_BIN="$FAKE/bin"
REAL_KUBECTL="$(command -v kubectl || true)"
export REAL_KUBECTL

cat >"$FAKE/bin/sudo" <<'SH'  # ---- 3
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >>"$FAKE_STATE/calls.log"
[ "${1:-}" = -n ] && shift
# 테스트는 진짜 VM 시스템 경로(k3s 데이터)를 절대 건드리지 않는다 — 실수로 가리키면 지우지 않고 크게 실패한다(TASK-36#4)
case " $* " in *" /var/lib/ranch""er"*) echo "FAKE-SUDO-REFUSED: 진짜 시스템 경로를 건드리려 했다: $*" >&2; exit 97 ;; esac
case "$*" in
  "cat /etc/rancher/k3s/k3s.yaml") echo "apiVersion: v1  # fake kubeconfig"; exit 0 ;;
  # k3s 가 kubeconfig 를 쓰기 전: FAKE_KUBECONFIG_LATE=N 이면 처음 N번은 아직 없다(state/kubeconfig-late)
  "test -e /etc/rancher/k3s/k3s.yaml")
    n="$(cat "$FAKE_STATE/kubeconfig-late" 2>/dev/null || echo 0)"; echo $((n + 1)) >"$FAKE_STATE/kubeconfig-late"
    [ "$n" -ge "${FAKE_KUBECONFIG_LATE:-0}" ]; exit ;;
esac
exec "$@"
SH

cat >"$FAKE/bin/systemctl" <<'SH'  # ---- 4
#!/usr/bin/env bash
printf 'systemctl %s\n' "$*" >>"$FAKE_STATE/calls.log"
st="$(cat "$FAKE_STATE/k3s" 2>/dev/null || true)"
case "$*" in
  "is-active --quiet k3s") [ "$st" = running ] ;;
  # Type=notify·TimeoutStartSec=0 인 k3s 는 바쁜 VM 에서 start 가 끝없이 막힌다: FAKE_SYSTEMCTL_BLOCK=1 이면 --no-block 없는 start 가 15초 막힌다
  "start k3s") [ "${FAKE_SYSTEMCTL_BLOCK:-0}" = 1 ] && sleep 15; [ -n "$st" ] && echo running >"$FAKE_STATE/k3s" ;;
  "start --no-block k3s") [ -n "$st" ] && echo running >"$FAKE_STATE/k3s" ;;
  *) exit 1 ;;
esac
SH

cat >"$FAKE/bin/k3s" <<'SH'  # ---- 5
#!/usr/bin/env bash
printf 'k3s %s\n' "$*" >>"$FAKE_STATE/calls.log"
case "$*" in
  --version) echo "k3s version ${FAKE_K3S_VERSION:-v1.36.4+k3s1} (fake)" ;;
  *" images ls "*) [ "${FAKE_CTR_HAS_IMAGE:-0}" = 1 ] && echo "localhost/board-backend:dev" ;;
  *" images import "*) cat >"$FAKE_STATE/imported" ;;
esac
exit 0
SH

cat >"$FAKE/bin/fake-k3s-install" <<'SH'  # ---- 6
#!/usr/bin/env bash
printf 'k3s-install %s\n' "$*" >>"$FAKE_STATE/calls.log"
ln -sfn "$FAKE_BIN/k3s" "$FAKE_STATE/k3s-bin"
[ -f "$FAKE_STATE/k3s" ] || echo stopped >"$FAKE_STATE/k3s"
SH

cat >"$FAKE/bin/k3s-killall.sh" <<'SH'
#!/usr/bin/env bash
printf 'k3s-killall\n' >>"$FAKE_STATE/calls.log"
[ "${FAKE_KILLALL_FAIL:-0}" = 1 ] && { echo "fake killall failed" >&2; exit 1; }
echo stopped >"$FAKE_STATE/k3s"; rm -f "$FAKE_STATE/shims"
SH

cat >"$FAKE/bin/k3s-uninstall.sh" <<'SH'
#!/usr/bin/env bash
printf 'k3s-uninstall\n' >>"$FAKE_STATE/calls.log"
rm -f "$FAKE_STATE/k3s" "$FAKE_STATE/k3s-bin" "$FAKE_STATE/shims"
SH

cat >"$FAKE/bin/pgrep" <<'SH'
#!/usr/bin/env bash
printf 'pgrep %s\n' "$*" >>"$FAKE_STATE/calls.log"
[ -f "$FAKE_STATE/shims" ]
SH

cat >"$FAKE/bin/podman" <<'SH'  # ---- 7
#!/usr/bin/env bash
printf 'podman %s\n' "$*" >>"$FAKE_STATE/calls.log"
case "${1:-}" in
  ps) [ "${FAKE_PODMAN_PS_FAIL:-0}" = 1 ] && { echo "Error: cannot connect to Podman socket" >&2; exit 125; }
      case " $* " in
        *"com.docker.compose.project=board-sonar"*) for id in ${FAKE_SONAR:-}; do echo "$id"; done ;;
        *"org.testcontainers=true"*) for id in ${FAKE_TC:-}; do echo "$id"; done ;;
      esac ;;
  build) printf 'podman-build-registries-conf %s\n' "${CONTAINERS_REGISTRIES_CONF:-}" >>"$FAKE_STATE/calls.log" ;;
  save) echo "FAKE-IMAGE-TAR" ;;
  image) [ "${FAKE_NO_IMAGE:-0}" != 1 ] ;;
esac
SH

cat >"$FAKE/bin/kubectl" <<'SH'  # ---- 8
#!/usr/bin/env bash
set -u
S="$FAKE_STATE"
printf 'kubectl %s\n' "$*" >>"$S/calls.log"
args=" $* "
# FAKE_KC_TRANSIENT_ON=<부분 문자열>: 그 호출은 처음 FAKE_KC_TRANSIENT_N(기본 1)번 FAKE_KC_TRANSIENT_MSG 로 실패(바쁜 VM 의 API 일시 오류)
if [ -n "${FAKE_KC_TRANSIENT_ON:-}" ] && [[ "$args" == *"$FAKE_KC_TRANSIENT_ON"* ]]; then
  n="$(cat "$S/kc-transient" 2>/dev/null || echo 0)"
  if [ "$n" -lt "${FAKE_KC_TRANSIENT_N:-1}" ]; then
    echo $((n + 1)) >"$S/kc-transient"; [ "${FAKE_KC_TRANSIENT_STDIN:-0}" = 1 ] && cat >/dev/null
    echo "${FAKE_KC_TRANSIENT_MSG:-Unable to connect to the server: net/http: TLS handshake timeout}" >&2; exit 1
  fi
fi
# FAKE_KC_FATAL_ON=<부분 문자열>: 그 호출은 늘 FAKE_KC_FATAL_MSG 로 실패(매니페스트 검증 오류 같은 진짜 오류)
if [ -n "${FAKE_KC_FATAL_ON:-}" ] && [[ "$args" == *"$FAKE_KC_FATAL_ON"* ]]; then echo "${FAKE_KC_FATAL_MSG:-error: fatal}" >&2; exit 1; fi
case "$args" in
  # k3s 내장 Traefik: FAKE_TRAEFIK_JOB_PENDING=N 이면 helm-install-traefik Job 이 처음 N번은 아직(state/traefik-job), FAKE_SVCLB_NONE=1 이면 svclb pod 없음
  *" get job helm-install-traefik "*)
    n="$(cat "$S/traefik-job" 2>/dev/null || echo 0)"; echo $((n + 1)) >"$S/traefik-job"
    [ "$n" -lt "${FAKE_TRAEFIK_JOB_PENDING:-0}" ] || echo 1; exit 0 ;;
  *" get pods -l svccontroller.k3s.cattle.io/svcname=traefik "*) [ "${FAKE_SVCLB_NONE:-0}" = 1 ] || echo "pod/svclb-traefik-abc12"; exit 0 ;;
  *" get --raw /readyz "*)  # FAKE_READYZ_FAILS=N: 처음 N번은 준비 안 됨, FAKE_READYZ_BODY: 그 뒤의 응답(기본 ok)
    n="$(cat "$S/readyz" 2>/dev/null || echo 0)"; echo $((n + 1)) >"$S/readyz"
    if [ "$n" -lt "${FAKE_READYZ_FAILS:-0}" ]; then echo "Unable to connect to the server: net/http: TLS handshake timeout" >&2; exit 1; fi
    echo "${FAKE_READYZ_BODY:-ok}"; exit 0 ;;
  *" get pvc "*"volumeName"*) for v in ${FAKE_PVS:-}; do echo "$v"; done ;;
  *" get pv "*"local.path"*) for a in "$@"; do case "$a" in pvc-*) echo "${FAKE_PV_ROOT:-${K3S_STORAGE_DIR:-/nonexistent-k3s-storage}}/${a}_board_data" ;; esac; done ;;
  *" get job "*"jsonpath="*) [ "${FAKE_NO_JOBS:-0}" = 1 ] || echo "${FAKE_JOB_STATUS-board/board-migrate Complete }" ;;
  *" logs job/"*) echo "FAKE-JOB-LOG: flyway 마이그레이션 실패" ;;
  *" get "*" -o name "*) for w in ${FAKE_WORKLOADS-deployment.apps/board-backend}; do echo "$w"; done ;;
  *" get "*"board.dev/profile"*) for p in ${FAKE_ACTIVE_PROFILES:-}; do echo "$p"; done ;;
  *" get pods "*) echo "board board-backend-1 1/1 Running" ;;
  *" create secret "*)
    for a in "$@"; do case "$a" in --from-env-file=*) cat "${a#--from-env-file=}" >"$S/secret.env" ;; esac; done
    [ "${FAKE_KUBECTL_FAIL_SECRET:-0}" = 1 ] && { echo "error: fake create secret failed" >&2; exit 1; }
    if [ "${FAKE_REAL_SECRET:-0}" = 1 ]; then
      KUBECONFIG=/nonexistent "$REAL_KUBECTL" -n board create secret generic board-env --from-env-file="$S/secret.env" --dry-run=client -o yaml
      exit $?
    fi
    echo "kind: Secret" ;;
  *" apply -f - "*) cat >>"$S/applied.yaml" ;;
esac
exit 0
SH

cat >"$FAKE/bin/uptime" <<'SH'
#!/usr/bin/env bash
echo " 10:00:00 up 1 day,  2 users,  load average: 13.20, 12.10, 11.50"
SH

cat >"$FAKE/bin/curl" <<'SH'  # ---- 9
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >>"$FAKE_STATE/calls.log"
printf '%s' "${FAKE_HEALTH_BODY-{\"status\":\"UP\"\}}"
SH
chmod +x "$FAKE/bin/"*

meminfo() { printf 'MemTotal:       %d kB\nMemFree:        1 kB\nMemAvailable:   %d kB\n' $(($1 * 1024)) $(($2 * 1024)) >"$FAKE_STATE/meminfo"; }  # ---- 10
fake_reset() {
  rm -rf "$FAKE_STATE" "$FAKE_STORAGE"; mkdir -p "$FAKE_STATE" "$FAKE_STORAGE"; : >"$FAKE_STATE/calls.log"
  meminfo 4649 3600
}
k3s_state() {  # ---- 11
  case "$1" in
    absent) rm -f "$FAKE_STATE/k3s" "$FAKE_STATE/k3s-bin" ;;
    *) echo "$1" >"$FAKE_STATE/k3s"; ln -sfn "$FAKE/bin/k3s" "$FAKE_STATE/k3s-bin" ;;
  esac
}
calls() { cat "$FAKE_STATE/calls.log"; }
FAKE_STORAGE="$TMP/k3s-storage"
K8S_ENV=(VM_PROXY=0 SMOKE_TIMEOUT=0 K8S_WAIT_TIMEOUT=1s K8S_API_POLL=0 K8S_API_RETRY_DELAY=0 SONAR_CONTAINER_CLI=podman
  K3S_BIN="$FAKE/state/k3s-bin" K3S_KILLALL="$FAKE/bin/k3s-killall.sh" K3S_UNINSTALL="$FAKE/bin/k3s-uninstall.sh"
  K3S_INSTALL="$FAKE/bin/fake-k3s-install" K8S_MEMINFO="$FAKE/state/meminfo" K8S_KUBECONFIG="$FAKE/state/kube/board-k3s.yaml" K3S_STORAGE_DIR="$FAKE_STORAGE")
k8s_run() {  # ---- 12
  env -u FORCE -u PROFILES -u SKIP_BUILD -u K8S_API_TIMEOUT -u K8S_TRAEFIK_TIMEOUT -u K8S_API_RETRIES -u K8S_BUDGETS_FILE -u K8S_PROFILES_DIR -u POSTGRES_PASSWORD -u DB_URL \
    -u POSTGRES_DB -u POSTGRES_USER -u MINIO_ROOT_USER -u MINIO_ROOT_PASSWORD -u JWT_SECRET -u OTP_HASH_KEY \
    "${K8S_ENV[@]}" PATH="$FAKE/bin:$PATH" "$@"
}
called() { grep -qF -- "$1" "$FAKE_STATE/calls.log" || { echo "호출 없음: $1"; calls; return 1; }; }  # ---- 13
not_called() { ! grep -qF -- "$1" "$FAKE_STATE/calls.log" || { echo "호출되면 안 됨: $1"; calls; return 1; }; }
called_before() {  # ---- 14
  local a b
  a="$(grep -nF -- "$1" "$FAKE_STATE/calls.log" | head -1 | cut -d: -f1)"
  b="$(grep -nF -- "$2" "$FAKE_STATE/calls.log" | head -1 | cut -d: -f1)"
  [ -n "$a" ] && [ -n "$b" ] && [ "$a" -lt "$b" ] || { echo "순서: '$1'($a) → '$2'($b)"; calls; return 1; }
}

BUD="$TMP/budgets.txt"  # ---- 15
cat >"$BUD" <<'TXT'
vm-min 4500 VM 5GB
k3s-server 768 k3s 서버
limit 2944 프로필 합계 상한
profile core 1600 Postgres·MinIO·backend
profile big 2000 테스트용 큰 프로필
TXT
PDIR="$TMP/profiles"
mkdir -p "$PDIR/core" "$PDIR/big"

# ================================================================ TASK-36#7 메모리 절차 강제(2): 사전 검사 실패면 이유·해결법을 출력하고 실패
t_up_low_mem() {
  fake_reset; meminfo 3700 3000
  run_capture k8s_run ./scripts/k8s.sh up
  rc_is 1 && has_text "VM 메모리 3700MiB < 4500MiB(vm-min)" && has_text "5120MiB" \
    && not_called "k3s-install" && not_called "podman build" && not_called "kubectl --kubeconfig $FAKE_STATE/kube/board-k3s.yaml --context default apply"
}
check "TASK-36#7 make k8s-up: VM 메모리(MemTotal)가 vm-min 미만이면 이유·해결법을 출력하고 실패, 아무것도 띄우지 않는다" t_up_low_mem
t_up_low_avail() {
  fake_reset; meminfo 4649 2000
  run_capture k8s_run ./scripts/k8s.sh up
  rc_is 1 && has_text "MemAvailable" && has_text "2000MiB" && has_text "필요 2624MiB(k3s 서버 1024 + core 1600)" && has_text "gradlew --stop" \
    && not_called "k3s-install" && not_called "podman build" || return 1
  fake_reset; k3s_state running; meminfo 4649 1000
  run_capture k8s_run FAKE_ACTIVE_PROFILES=core PROFILES=core ./scripts/k8s.sh profile
  rc_is 0 || { echo "이미 켜진 프로필은 사용 가능 메모리에 다시 세지 않는다"; return 1; }
}
check "TASK-36#7 VM 사용 가능 메모리(MemAvailable) < k3s 서버(꺼져 있을 때) + 새로 켤 프로필 예산이면 실패(이미 켜진 프로필은 세지 않는다)" t_up_low_avail
t_up_tc() {
  fake_reset
  run_capture k8s_run FAKE_TC="abc123 def456" ./scripts/k8s.sh up
  rc_is 1 && has_text "Testcontainers" && has_text "2개" && has_text "org.testcontainers=true" \
    && not_called "k3s-install" && not_called "podman build"
}
check "TASK-36#7 make k8s-up: Testcontainers 컨테이너(label org.testcontainers=true, VM Podman)가 떠 있으면 실패(이유·해결법)" t_up_tc
t_up_podman_fail() {
  fake_reset
  run_capture k8s_run FAKE_PODMAN_PS_FAIL=1 ./scripts/k8s.sh up
  rc_is 1 && has_text "podman ps" && not_called "k3s-install" && not_called "podman build"
}
check "TASK-36#7 podman ps 가 실패하면(Testcontainers 를 확인하지 못하면) 실패한다" t_up_podman_fail
t_up_sonar() {
  local sub
  for sub in up profile smoke; do
    fake_reset; [ "$sub" = up ] || k3s_state running
    run_capture k8s_run FAKE_SONAR="sq1 db1" FAKE_ACTIVE_PROFILES=core PROFILES=core ./scripts/k8s.sh "$sub"  # ---- 16
    if ! { rc_is 1 && has_text "make sonar-down" && not_called "k3s-install" && not_called " apply " && not_called "curl"; }; then
      echo "k8s $sub"; return 1
    fi
  done
}
check "TASK-67#2 TASK-67#B1 TASK-36#7 make k8s-up·k8s-profile·k8s-smoke: SonarQube 가 떠 있으면 make sonar-down 을 안내하고 실패" t_up_sonar
t_up_budget() {
  fake_reset
  run_capture k8s_run K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" PROFILES=core,big ./scripts/k8s.sh up
  rc_is 1 && has_text "3600" && has_text "2944" && has_text "FORCE=1" && has_text "core 1600" && has_text "big 2000" \
    && not_called "k3s-install" && not_called "podman build"
}
check "TASK-36#7 TASK-36#B1 make k8s-up: 프로필 예산 합계(3600MiB)가 상한(2944MiB)을 넘으면 실패(내역·FORCE=1 안내)" t_up_budget
t_up_budget_force() {
  fake_reset; meminfo 4649 4500
  run_capture k8s_run FORCE=1 SKIP_BUILD=1 K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" PROFILES=core,big ./scripts/k8s.sh up
  rc_is 0 && has_text "WARNING" && has_text "3600" && called "k3s-install"
}
check "TASK-36#7 TASK-36#B1 FORCE=1 이면 예산 초과도 경고(WARNING)를 크게 남기고 진행한다" t_up_budget_force
t_force_not_mem() {
  fake_reset; meminfo 3700 3000
  run_capture k8s_run FORCE=1 ./scripts/k8s.sh up
  rc_is 1 && has_text "vm-min" && not_called "k3s-install" || return 1
  fake_reset; meminfo 4649 1000
  run_capture k8s_run FORCE=1 ./scripts/k8s.sh up
  rc_is 1 && has_text "MemAvailable" && not_called "k3s-install" || return 1
  fake_reset
  run_capture k8s_run FORCE=1 FAKE_TC="abc" ./scripts/k8s.sh up
  rc_is 1 && has_text "Testcontainers" && not_called "k3s-install"
}
check "TASK-36#7 FORCE=1 은 예산 검사만 넘긴다(메모리 부족·Testcontainers 는 그대로 실패)" t_force_not_mem
t_all_reasons() {
  fake_reset; meminfo 3700 1000
  run_capture k8s_run FAKE_TC="abc" FAKE_SONAR="sq1" K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" PROFILES=core,big ./scripts/k8s.sh up
  rc_is 1 && has_text "vm-min" && has_text "MemAvailable" && has_text "Testcontainers" && has_text "make sonar-down" && has_text "3600"
}
check "TASK-36#7 여러 이유가 겹치면 모두 출력한다" t_all_reasons
t_unknown_profile() {
  fake_reset
  run_capture k8s_run PROFILES=core,nope ./scripts/k8s.sh up
  rc_is 1 && has_text "nope" && has_text "budgets.txt" && not_called "k3s-install"
}
check "TASK-36#7 예산 파일에 없는 프로필은 거부한다(예산을 모르는 것은 띄우지 않는다)" t_unknown_profile
t_profile_checks() {
  fake_reset; k3s_state running; meminfo 3700 3000
  run_capture k8s_run PROFILES=core ./scripts/k8s.sh profile
  rc_is 1 && has_text "vm-min" && not_called " apply " || return 1
  fake_reset; k3s_state running
  run_capture k8s_run FAKE_TC="abc" PROFILES=core ./scripts/k8s.sh profile
  rc_is 1 && has_text "Testcontainers" && not_called " apply " || return 1
  fake_reset; k3s_state running
  run_capture k8s_run K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" PROFILES=core,big ./scripts/k8s.sh profile
  rc_is 1 && has_text "FORCE=1" && not_called " apply "
}
check "TASK-36#7 make k8s-profile: 메모리 부족·Testcontainers·예산 초과 각각 실패" t_profile_checks
t_ok_budget_line() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 ./scripts/k8s.sh up
  rc_is 0 && has_text "메모리 예산" && has_text "core 1600" && has_text "상한 $(awk '$1 == "limit" { print $2 }' deploy/k8s/budgets.txt)" && lacks_text "WARNING"
}
check "TASK-36#7 통과하면 예산 내역(core 1600 / 상한)을 출력하고 진행" t_ok_budget_line
t_make_targets_use_script() {
  local t
  for t in k8s-up k8s-profile k8s-smoke k8s-stop k8s-down k8s-status; do
    grep -Eq "^$t:" Makefile || { echo "make $t 없음"; return 1; }
  done
  grep -q 'scripts/k8s.sh up' <<<"$(make -n k8s-up)" && grep -q 'scripts/k8s.sh profile' <<<"$(make -n k8s-profile PROFILES=core)" \
    && grep -q 'scripts/k8s.sh smoke' <<<"$(make -n k8s-smoke)" && grep -q 'scripts/k8s.sh stop' <<<"$(make -n k8s-stop)" \
    && grep -q 'scripts/k8s.sh down' <<<"$(make -n k8s-down)" && grep -q 'scripts/k8s.sh status' <<<"$(make -n k8s-status)"
}
check "TASK-36#7 make k8s-up·k8s-profile·k8s-smoke·k8s-stop·k8s-down·k8s-status 는 scripts/k8s.sh 를 거친다" t_make_targets_use_script
check "TASK-36#7 k3d 타깃·파일이 남지 않았다(k3d-* 타깃, scripts/k3d.sh·_k3d.sh, deploy/k8s/k3d)" sh -c '
  ! grep -Eq "^k3d-" Makefile && [ ! -e scripts/k3d.sh ] && [ ! -e scripts/_k3d.sh ] && [ ! -e deploy/k8s/k3d ]'

# ================================================================ TASK-36#8 스모크 스크립트도 같은 사전 검사 함수 — 우회하는 진입점이 없다
t_smoke_refuses() {
  fake_reset; k3s_state running
  run_capture k8s_run FAKE_TC="abc" FAKE_ACTIVE_PROFILES=core ./scripts/k8s.sh smoke
  rc_is 1 && has_text "Testcontainers" && not_called "curl" || return 1
  fake_reset; k3s_state running; meminfo 3700 3000
  run_capture k8s_run FAKE_ACTIVE_PROFILES=core ./scripts/k8s.sh smoke
  rc_is 1 && has_text "vm-min" && not_called "curl"
}
check "TASK-36#8 make k8s-smoke 도 같은 사전 검사로 실패한다(curl 전에)" t_smoke_refuses
t_smoke_budget_active() {
  fake_reset; k3s_state running
  run_capture k8s_run K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" FAKE_ACTIVE_PROFILES="core big" ./scripts/k8s.sh smoke  # ---- 17
  rc_is 1 && has_text "3600" && not_called "curl"
}
check "TASK-36#8 TASK-36#B1 k8s-smoke 는 켜진 프로필 합계가 예산을 넘으면 실패한다" t_smoke_budget_active
t_entrypoints_share_preflight() {
  local sub
  grep -q '^k8s_preflight()' scripts/_k8s.sh || { echo "_k8s.sh 에 k8s_preflight 없음"; return 1; }
  [ "$(grep -c '^k8s_preflight()' scripts/*.sh | awk -F: '{s+=$2} END {print s}')" = 1 ] || { echo "k8s_preflight 정의가 둘 이상"; return 1; }  # ---- 18
  for sub in up profile smoke; do
    fake_reset; k3s_state running
    run_capture k8s_run FAKE_TC="abc" FAKE_ACTIVE_PROFILES=core PROFILES=core ./scripts/k8s.sh "$sub"
    if ! { rc_is 1 && has_text "Testcontainers"; }; then echo "하위 명령 $sub 가 사전 검사를 건너뛴다"; return 1; fi
    [ "$(grep -cvE '^(podman ps|systemctl is-active|pgrep |sudo -n cat /etc/rancher/k3s/k3s.yaml|kubectl .* get )' "$FAKE_STATE/calls.log")" = 0 ] \
      || { echo "하위 명령 $sub 가 사전 검사 전에 다른 일을 했다"; calls; return 1; }
  done
}
check "TASK-36#8 TASK-93#3 TASK-96#3 up·profile·smoke 모두 같은 k8s_preflight 를 먼저 부르고, 실패하면 조회 외에 아무것도 하지 않는다" t_entrypoints_share_preflight
t_k8s_kubeconfig() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 ./scripts/k8s.sh up
  rc_is 0 && [ "$(grep '^kubectl ' "$FAKE_STATE/calls.log" | grep -vc -- "--kubeconfig $FAKE_STATE/kube/board-k3s.yaml --context default")" = 0 ] || { calls; return 1; }  # ---- 19
  [ "$(stat -c %a "$FAKE_STATE/kube/board-k3s.yaml" 2>/dev/null || stat -f %Lp "$FAKE_STATE/kube/board-k3s.yaml")" = 600 ] || { echo "kubeconfig 권한이 600 이 아니다"; return 1; }
  called "sudo -n cat /etc/rancher/k3s/k3s.yaml" && ! grep -Eq 'scp|rsync|ssh .*k3s\.yaml' <<<"$(grep -hv '^ *#' scripts/k8s.sh scripts/_k8s.sh)"
}
check "TASK-36#8 TASK-36#1 kubectl 은 모두 VM 안 kubeconfig(~/.kube/board-k3s.yaml, 0600)로 부르고 맥으로 내보내지 않는다" t_k8s_kubeconfig
t_mac_proxies() {
  fake_reset
  local fu="$TMP/fake-utmctl"; printf '#!/usr/bin/env bash\necho "utmctl $*" >>"$FAKE_STATE/calls.log"\necho stopped\n' >"$fu"; chmod +x "$fu"
  run_capture env "${K8S_ENV[@]}" VM_PROXY=1 VM_HOST_OS=Darwin UTMCTL="$fu" PATH="$FAKE/bin:$PATH" ./scripts/k8s.sh up
  rc_is 1 && has_text "make vm-start" && not_called "podman" && not_called "k3s-install" || return 1
  fake_reset
  run_capture env "${K8S_ENV[@]}" VM_PROXY=1 VM_HOST_OS=Darwin UTMCTL="$fu" PATH="$FAKE/bin:$PATH" ./scripts/k8s.sh stop-if-running "make e2e"
  rc_is 0 && not_called "k3s-killall" && lacks_text "ERROR" || return 1
  grep -q 'vm_proxy_if_mac "$(remote_cmd "$1")"' scripts/k8s.sh
}
check "TASK-36#8 맥에서는 VM 사전 검사(꺼져 있으면 켜지 않고 실패)를 거쳐 VM 안에서 돈다. stop-if-running 은 VM 이 꺼져 있으면 할 일이 없다" t_mac_proxies
t_remote_cmd_no_secret() {
  OUT="$(PROFILES=core,big FORCE=1 POSTGRES_PASSWORD=leak-me-9 bash -c 'source scripts/_vm.sh; eval "$(grep "^PASS_VARS=" scripts/k8s.sh)"; eval "$(sed -n "/^remote_cmd() {/,/^}/p" scripts/k8s.sh)"; remote_cmd up' 2>&1)"
  has_text "PROFILES='core,big'" && has_text "FORCE='1'" && has_text "make k8s-up" && lacks_text "leak-me-9"
}
check "TASK-36#8 TASK-96#3 맥 → VM 으로 넘기는 명령은 make k8s-<하위 명령> 과 비밀이 아닌 값만(비밀값은 ssh 명령줄에 없다)" t_remote_cmd_no_secret

# ================================================================ TASK-36#6 메모리 절차 강제(1): make test·test-integration 은 시작할 때 떠 있는 k3s 를 멈춘다
t_stop_if_running() {
  fake_reset; k3s_state running
  run_capture k8s_run ./scripts/k8s.sh stop-if-running "make test"
  rc_is 0 && called "sudo -n $FAKE/bin/k3s-killall.sh" && has_text "k3s" && has_text "멈췄다" && has_text "make test"
}
check "TASK-36#6 TASK-99#3 k3s 가 떠 있으면 k3s-killall 로 멈추고 그 사실을 출력한다" t_stop_if_running
t99_mac_stop() {  # 맥 분기: VM 에 보내는 문자열이 POSIX [ -x '…' ] 이고, STOPPED·FAILED 로 갈린다
  local d out stub; d="$(mktemp -d "$TMP/t99.XXXX")"
  stub='source scripts/_k8s.sh; f="$1"; ans="$2"; vm_on_mac() { true; }; vm_state() { echo started; }; vm_verify_identity() { true; }
    vm_ssh() { printf "%s\n" "$1" >"$f"; sh -n -c "$1" && echo "$ans"; }; k8s_stop_if_running "make test"'
  out="$(K3S_BIN=/usr/local/bin/k3s bash -c "$stub" _ "$d/cmd" STOPPED 2>&1)" || { echo "STOPPED 인데 실패: $out"; return 1; }
  case "$out" in *멈췄다*) ;; *) echo "멈췄다 없음: $out"; return 1 ;; esac
  grep -qF "if [ -x '/usr/local/bin/k3s' ] && { systemctl is-active --quiet k3s" "$d/cmd" || { echo "명령: $(cat "$d/cmd")"; return 1; }
  K3S_BIN=/usr/local/bin/k3s bash -c "$stub" _ "$d/cmd" FAILED >/dev/null 2>&1 && { echo "FAILED 인데 통과"; return 1; }
  return 0
}
check "TASK-36#6 TASK-99#3 맥: VM 의 k3s 를 POSIX 문자열로 확인해 STOPPED 면 알리고 FAILED 면 실패한다" t99_mac_stop
t_stop_if_running_shims() {
  fake_reset; k3s_state stopped; : >"$FAKE_STATE/shims"
  run_capture k8s_run ./scripts/k8s.sh stop-if-running "make test"
  rc_is 0 && called "k3s-killall" && has_text "멈췄다"
}
check "TASK-36#6 서비스는 멈췄어도 pod(containerd-shim)가 남아 있으면 k3s-killall 로 정리한다" t_stop_if_running_shims
t_stop_if_running_noop() {
  fake_reset; k3s_state stopped
  run_capture k8s_run ./scripts/k8s.sh stop-if-running "make test"
  rc_is 0 && not_called "k3s-killall" && lacks_text "멈췄다" || return 1
  fake_reset
  run_capture k8s_run ./scripts/k8s.sh stop-if-running "make test"
  rc_is 0 && not_called "k3s-killall" && not_called "systemctl"
}
check "TASK-36#6 남은 pod 를 찾는 pgrep 패턴은 그 패턴을 담은 셸 명령줄(맥 → VM ssh)에 맞지 않는다(늘 떠 있다고 잘못 보지 않게, 2026-11-29 실측)" bash -c '
  pat="$(sed -n "s/^K3S_SHIM_PATTERN=\"\(.*\)\".*/\1/p" scripts/_k8s.sh)"; [ -n "$pat" ] || exit 1
  ! printf "%s\n" "bash -c pgrep -f $pat" | grep -Eq "$pat" \
    && printf "%s\n" "/var/lib/rancher/k3s/data/abc/bin/containerd-shim-runc-v2 -namespace k8s.io" | grep -Eq "$pat"'
check "TASK-36#6 멈춰 있거나 설치돼 있지 않으면(CI) 아무것도 하지 않는다" t_stop_if_running_noop
t_stop_if_running_fail() {
  fake_reset; k3s_state running
  run_capture k8s_run FAKE_KILLALL_FAIL=1 ./scripts/k8s.sh stop-if-running "make test"
  rc_is 1 && has_text "ERROR" && has_text "make k8s-stop" && has_text "make test"
}
check "TASK-36#6 멈추지 못하면 분명한 메시지로 실패한다(k3s 를 띄운 채 테스트하지 않는다)" t_stop_if_running_fail
TR="$TMP/tr"  # ---- 20
mkdir -p "$TR/scripts/test" "$TR/backend" "$TR/frontend" "$TR/infra" "$TR/bin" "$TR/deploy/rocky"
cp scripts/test.sh scripts/test-integration.sh scripts/e2e.sh scripts/_proc.sh scripts/k8s.sh scripts/_k8s.sh scripts/_vm.sh scripts/_hosts.sh "$TR/scripts/"
cp deploy/rocky/k3s-install.sh "$TR/deploy/rocky/"
mkdir -p "$TR/deploy/k8s"; cp deploy/k8s/budgets.txt "$TR/deploy/k8s/"
for s in repo_test source_header_test deploy_test tools_test k8s_test vm_test platform_test cost_test sonar_test conventions_test test_layers_test; do
  printf '#!/usr/bin/env bash\necho "suite %s" >>"$FAKE_STATE/calls.log"\n' "$s" >"$TR/scripts/test/$s.sh"
done
printf '[ "${FAKE_RESTART_K3S:-0}" = 1 ] && echo running >"$FAKE_STATE/k3s"\nexit 0\n' >>"$TR/scripts/test/k8s_test.sh"  # ---- 21
printf '#!/usr/bin/env bash\necho "gradlew $*" >>"$FAKE_STATE/calls.log"\n' >"$TR/backend/gradlew"
printf '#!/usr/bin/env bash\necho "frontend-deps" >>"$FAKE_STATE/calls.log"\n' >"$TR/scripts/frontend-deps.sh"
# TASK-67#2 SonarQube 역방향 검사(scripts/sonar.sh refuse-if-running)는 가짜로 — 진짜 podman 을 부르지 않는다
printf '#!/usr/bin/env bash\necho "sonar $*" >>"$FAKE_STATE/calls.log"\n' >"$TR/scripts/sonar.sh"
printf '#!/usr/bin/env bash\necho "npm $*" >>"$FAKE_STATE/calls.log"\n' >"$TR/bin/npm"
printf '#!/usr/bin/env bash\necho "terraform $*" >>"$FAKE_STATE/calls.log"\n' >"$TR/bin/terraform"
printf '#!/usr/bin/env bash\necho "docker $*" >>"$FAKE_STATE/calls.log"\n' >"$TR/bin/docker"
chmod +x "$TR/scripts/"*.sh "$TR/scripts/test/"*.sh "$TR/backend/gradlew" "$TR/bin/"*
tr_run() { env "${K8S_ENV[@]}" TF_PLUGIN_CACHE_DIR="$TMP/tfcache" PATH="$TR/bin:$FAKE/bin:$PATH" "$@"; }
t_test_sh_stops_first() {
  fake_reset; k3s_state running
  run_capture tr_run "$TR/scripts/test.sh"
  rc_is 0 && has_text "멈췄다" && called_before "k3s-killall" "suite repo_test" && called "suite k8s_test" \
    && called_before "k3s-killall" "gradlew"
}
check "TASK-36#6 make test(scripts/test.sh)는 맨 먼저 떠 있는 k3s 를 멈추고 출력한다(그다음 테스트)" t_test_sh_stops_first
t_test_integration_stops_first() {
  fake_reset; k3s_state running
  run_capture tr_run "$TR/scripts/test-integration.sh"
  rc_is 0 && has_text "멈췄다" && called_before "k3s-killall" "gradlew"
}
check "TASK-36#6 make test-integration 도 맨 먼저 떠 있는 k3s 를 멈추고 출력한다" t_test_integration_stops_first
t_test_sh_restops_before_backend() {
  fake_reset; k3s_state running
  run_capture tr_run FAKE_RESTART_K3S=1 "$TR/scripts/test.sh"
  rc_is 0 || return 1
  [ "$(grep -c '^k3s-killall' "$FAKE_STATE/calls.log")" = 2 ] || { echo "k3s 정지가 두 번이어야 한다"; calls; return 1; }  # ---- 22
  local last_stop gradle suite
  last_stop="$(grep -n '^k3s-killall' "$FAKE_STATE/calls.log" | tail -1 | cut -d: -f1)"
  gradle="$(grep -n '^gradlew' "$FAKE_STATE/calls.log" | head -1 | cut -d: -f1)"
  suite="$(grep -n '^suite k8s_test' "$FAKE_STATE/calls.log" | head -1 | cut -d: -f1)"
  [ "$suite" -lt "$last_stop" ] && [ "$last_stop" -lt "$gradle" ] || { echo "순서: k8s 스위트($suite) → 정지($last_stop) → gradlew($gradle)"; calls; return 1; }
  has_text "make test (backend)"
}
check "TASK-36#6 make test 는 백엔드(Testcontainers) 직전에 다시 검사해, 도중에 뜬 k3s 도 멈춘다(TOCTOU)" t_test_sh_restops_before_backend
t_e2e_stops_first() {
  fake_reset; k3s_state running
  run_capture tr_run "$TR/scripts/e2e.sh"  # ---- 23
  has_text "멈췄다" && has_text "make e2e" && called_before "k3s-killall" "compose -p board-e2e" \
    && called_before "k3s-killall" "gradlew"
}
check "TASK-36#6 make e2e(scripts/e2e.sh)도 맨 먼저 떠 있는 k3s 를 멈춘다(compose·백엔드보다 먼저)" t_e2e_stops_first
t_make_targets_stop_before_gradle() {
  local t out g k found=""
  for t in $(sed -n '/^\.PHONY:/,/^$/p' Makefile | tr -d '\134' | sed 's/^\.PHONY://'); do
    out="$(make -n "$t" 2>/dev/null)" || continue
    g="$(grep -nE 'gradlew +(test|build|check)' <<<"$out" | head -1 | cut -d: -f1)"
    [ -n "$g" ] || continue
    found+=" $t"
    k="$(grep -nF 'scripts/k8s.sh stop-if-running' <<<"$out" | head -1 | cut -d: -f1)"
    [ -n "$k" ] && [ "$k" -lt "$g" ] || { echo "make $t: gradle 앞에 stop-if-running 이 없다"; echo "$out"; return 1; }  # ---- 24
    grep -qF "stop-if-running \"make $t\"" <<<"$out" || { echo "make $t: 누가 멈췄는지(make $t) 출력하지 않는다"; return 1; }
  done
  case "$found" in *" backend-test"*) ;; *) echo "감사 대상에 backend-test 가 없다(found:$found)"; return 1 ;; esac
  case "$found" in *" backend-build"*) ;; *) echo "감사 대상에 backend-build 가 없다(found:$found)"; return 1 ;; esac
  grep -q 'scripts/e2e.sh' <<<"$(make -n e2e)" && grep -qF 'k8s.sh" stop-if-running "make e2e"' scripts/e2e.sh
}
check "TASK-36#6 make backend-test·backend-build(gradle 테스트)·e2e 도 시작할 때 떠 있는 k3s 를 멈춘다(Makefile 감사)" t_make_targets_stop_before_gradle
check "TASK-36#6 make test-integration 타깃은 scripts/test-integration.sh 를 부른다" sh -c 'grep -Eq "^test-integration:" Makefile && make -n test-integration | grep -q "scripts/test-integration.sh"'
check "TASK-36#6 make test·test-integration 은 env 파일을 읽지 않는다" sh -c '! make -n test test-integration | grep -Eq "local-env"'

# ================================================================ TASK-36#4 프로필을 끄면 리소스·PVC 를 지워 메모리를 회수한다(make k8s-profile), stop 은 데이터 유지, down 은 삭제
t_profile_off_deletes() {
  fake_reset; k3s_state running
  run_capture k8s_run FORCE=1 K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" PROFILES=core ./scripts/k8s.sh profile
  rc_is 0 && called "delete -k $PDIR/big --ignore-not-found" \
    && called "delete pvc -A -l board.dev/profile=big --ignore-not-found" \
    && called "apply -k $PDIR/core" && lacks_text "WARNING" \
    && called_before "delete pvc -A -l board.dev/profile=big" "apply -k $PDIR/core" && not_called "delete pvc -A -l board.dev/profile=core" && has_text "big"
}
t_profile_off_reclaims_pv() {
  fake_reset; k3s_state running
  mkdir -p "$FAKE_STORAGE/pvc-aaa_board_data" "$FAKE_STORAGE/pvc-bbb_board_data"
  run_capture k8s_run FORCE=1 FAKE_PVS="pvc-aaa pvc-bbb" K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" PROFILES=core ./scripts/k8s.sh profile
  rc_is 0 && called_before "delete pvc -A -l board.dev/profile=big" "delete pv pvc-aaa pvc-bbb" \
    && called "sudo -n rm -rf -- $FAKE_STORAGE/pvc-aaa_board_data" \
    && called "sudo -n rm -rf -- $FAKE_STORAGE/pvc-bbb_board_data" || return 1
  [ ! -e "$FAKE_STORAGE/pvc-aaa_board_data" ] && [ ! -e "$FAKE_STORAGE/pvc-bbb_board_data" ] || { echo "임시 저장소의 PV 디렉터리가 남았다"; return 1; }
  fake_reset; k3s_state running
  run_capture k8s_run FORCE=1 FAKE_PVS="pvc-ccc" FAKE_PV_ROOT=/etc K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" PROFILES=core ./scripts/k8s.sh profile
  rc_is 1 && has_text "/etc/pvc-ccc_board_data" && not_called "rm -rf"
}
t_tests_never_touch_real_storage() {
  local real="/var/lib/ranch""er/k3s/storage" hits
  hits="$(grep -rnF -- "$real" scripts/test/ || true)"
  [ -z "$hits" ] || { echo "테스트가 진짜 k3s 저장소 경로를 쓴다:"; echo "$hits"; return 1; }
  case "$FAKE_STORAGE" in "$TMP"/*) ;; *) echo "K3S_STORAGE_DIR 가 임시 디렉터리가 아니다: $FAKE_STORAGE"; return 1 ;; esac
  grep -qx "K3S_STORAGE_DIR=$FAKE_STORAGE" < <(printf '%s\n' "${K8S_ENV[@]}") || { echo "k8s_run 이 K3S_STORAGE_DIR 를 임시 디렉터리로 두지 않는다"; return 1; }
  fake_reset; k3s_state running
  run_capture k8s_run FORCE=1 FAKE_PVS="pvc-zzz" FAKE_PV_ROOT="/var/lib/ranch""er/k3s/storage" K3S_STORAGE_DIR="/var/lib/ranch""er/k3s/storage" \
    K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" PROFILES=core ./scripts/k8s.sh profile
  rc_is 97 || rc_is 1 || return 1
  has_text "FAKE-SUDO-REFUSED"
}
check "TASK-36#4 테스트는 진짜 k3s 저장소(VM 의 /var/lib/ranch…/k3s/storage)를 가리키지 않는다 — K3S_STORAGE_DIR 는 임시 디렉터리, 가짜 sudo 는 진짜 경로면 지우지 않고 실패(VM 안 make test 에서 root 소유 실제 PV 를 지우려 했다, 2026-11-30)" t_tests_never_touch_real_storage
check "TASK-36#4 TASK-96#3 끈 프로필의 PV 데이터는 스크립트가 지운다(SELinux MCS 로 local-path 삭제 도우미 pod 가 거부된다 — 2026-11-29 실측), 저장소 밖 경로는 거부" t_profile_off_reclaims_pv
t96_rollout_each() {  # 켠 프로필의 워크로드마다 롤아웃을 기다리고, 워크로드가 없으면 빈 이름으로 부르지 않는다
  fake_reset; k3s_state running
  run_capture k8s_run FORCE=1 FAKE_WORKLOADS="deployment.apps/board-a statefulset.apps/board-b" K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" \
    PROFILES=core ./scripts/k8s.sh profile
  rc_is 0 && called "rollout status deployment.apps/board-a" && called "rollout status statefulset.apps/board-b" || return 1
  fake_reset; k3s_state running
  run_capture k8s_run FORCE=1 FAKE_WORKLOADS="" K8S_BUDGETS_FILE="$BUD" K8S_PROFILES_DIR="$PDIR" PROFILES=core ./scripts/k8s.sh profile
  rc_is 0 && not_called "rollout status"
}
check "TASK-96#3 프로필을 켜면 워크로드마다(둘이면 둘 다) 롤아웃을 기다리고, 워크로드가 없으면 rollout status 를 부르지 않는다" t96_rollout_each
check "TASK-36#4 make k8s-profile PROFILES=core: 고르지 않은 프로필(big)은 delete -k + PVC 삭제(먼저 — 메모리 회수), core 는 apply -k" t_profile_off_deletes
t_profile_requires_running() {
  fake_reset; k3s_state stopped
  run_capture k8s_run PROFILES=core ./scripts/k8s.sh profile
  rc_is 1 && has_text "make k8s-up" && not_called " apply "
}
check "TASK-36#4 k3s 가 떠 있지 않으면 k8s-profile 은 make k8s-up 을 안내하고 실패" t_profile_requires_running
t_profile_requires_list() {
  fake_reset; k3s_state running
  run_capture k8s_run ./scripts/k8s.sh profile
  rc_is 1 && has_text "PROFILES="
}
check "TASK-36#4 k8s-profile 은 PROFILES 가 비면 실패(전부 끄기는 make k8s-stop)" t_profile_requires_list
t_stop_down() {
  fake_reset; k3s_state running
  run_capture k8s_run ./scripts/k8s.sh stop
  rc_is 0 && called "k3s-killall" && not_called "k3s-uninstall" && has_text "데이터 유지" && [ -e "$FAKE_STATE/k3s-bin" ] || return 1
  fake_reset; k3s_state running; mkdir -p "$FAKE_STATE/kube"; : >"$FAKE_STATE/kube/board-k3s.yaml"
  run_capture k8s_run ./scripts/k8s.sh down
  rc_is 0 && called "sudo -n $FAKE/bin/k3s-uninstall.sh" && [ ! -e "$FAKE_STATE/kube/board-k3s.yaml" ] || return 1
  fake_reset
  run_capture k8s_run ./scripts/k8s.sh stop
  rc_is 0 && not_called "k3s-killall"
}
check "TASK-36#4 make k8s-stop 은 k3s-killall(데이터 유지), make k8s-down 은 k3s-uninstall(데이터까지) + kubeconfig 삭제" t_stop_down

# ================================================================ TASK-36#1 make k8s-up → VM 안 k3s + core, make k8s-smoke → /api/actuator/health UP
t_up_flow() {
  fake_reset
  run_capture k8s_run ./scripts/k8s.sh up
  rc_is 0 \
    && called_before "podman ps" "podman build" \
    && called "podman build -t localhost/board-backend:dev $ROOT/backend" \
    && called_before "podman build" "sudo -n $FAKE/bin/fake-k3s-install" \
    && called_before "k3s-install" "sudo -n systemctl start --no-block k3s" \
    && called_before "systemctl start --no-block k3s" "get --raw /readyz" \
    && called_before "get --raw /readyz" "podman save localhost/board-backend:dev" \
    && called "k3s ctr -n k8s.io images import -" \
    && called_before "images import" "apply -k $ROOT/deploy/k8s/base" \
    && called_before "apply -k $ROOT/deploy/k8s/base" "create secret generic board-env" \
    && called_before "create secret generic board-env" "apply -k $ROOT/deploy/k8s/profiles/core" \
    && called_before "apply -k $ROOT/deploy/k8s/profiles/core" "get job -A -l board.dev/profile=core -o jsonpath=" \
    && called "rollout status" && grep -q FAKE-IMAGE-TAR "$FAKE_STATE/imported" \
    && not_called "registry" && not_called "push"
}
check "TASK-36#1 TASK-93#3 make k8s-up: 사전 검사 → podman build → k3s 설치·시작 → podman save | k3s ctr import(레지스트리 없음) → base·Secret·core 적용 → Job·롤아웃 대기" t_up_flow
t_up_start_existing() {
  fake_reset; k3s_state stopped
  run_capture k8s_run SKIP_BUILD=1 ./scripts/k8s.sh up
  rc_is 0 && called "systemctl start --no-block k3s" && not_called "k3s-install" && not_called "podman build" && called "images import" || return 1
  fake_reset; k3s_state running
  run_capture k8s_run SKIP_BUILD=1 FAKE_CTR_HAS_IMAGE=1 ./scripts/k8s.sh up
  rc_is 0 && not_called "systemctl start" && not_called "images import" && not_called "rollout restart"
}
t_build_short_names() {
  fake_reset
  run_capture k8s_run ./scripts/k8s.sh up
  rc_is 0 && called "podman-build-registries-conf $ROOT/deploy/k8s/podman-registries.conf" \
    && grep -Eq '^unqualified-search-registries = \["docker.io"\]$' deploy/k8s/podman-registries.conf
}
check "TASK-36#1 podman build 는 짧은 이름(FROM eclipse-temurin)을 docker.io 하나로 푼다(터미널 없이 short-name 질문으로 실패하지 않게)" t_build_short_names
check "TASK-36#1 TASK-92#3 설치된 k3s 는 시작만 한다(SKIP_BUILD=1 이면 빌드 생략, k3s 에 이미지가 있으면 import 도 생략)" t_up_start_existing
t_up_reinstall_version() {
  fake_reset; k3s_state stopped
  run_capture k8s_run SKIP_BUILD=1 FAKE_K3S_VERSION=v1.35.0+k3s1 ./scripts/k8s.sh up
  rc_is 0 && called "k3s-install"
}
check "TASK-36#1 설치된 k3s 버전이 고정 버전과 다르면 k3s-install.sh 로 다시 설치한다" t_up_reinstall_version
t_up_rebuild_restarts() {
  fake_reset; k3s_state running
  run_capture k8s_run ./scripts/k8s.sh up
  rc_is 0 && called "images import" && called "rollout restart deployment/board-backend"
}
check "TASK-36#1 k3s 가 있던 상태에서 이미지를 다시 빌드하면 import 뒤 backend 를 rollout restart 한다" t_up_rebuild_restarts
t_up_no_image() {
  fake_reset; k3s_state running
  run_capture k8s_run SKIP_BUILD=1 FAKE_NO_IMAGE=1 ./scripts/k8s.sh up
  rc_is 1 && has_text "SKIP_BUILD 없이" && not_called " apply "
}
check "TASK-36#1 TASK-92#3 SKIP_BUILD=1 인데 podman·k3s 어디에도 이미지가 없으면 분명히 실패한다" t_up_no_image
t_up_rerun_jobs() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 ./scripts/k8s.sh up
  rc_is 0 && called_before "delete job -A -l board.dev/profile=core,board.dev/rerun=true" "apply -k $ROOT/deploy/k8s/profiles/core"
}
check "TASK-36#1 TASK-36#3 적용 전에 다시 돌릴 Job(마이그레이션 등)을 지운다(Job 은 바꿀 수 없다 — 매번 새 이미지로 다시 돈다)" t_up_rerun_jobs
t_secret_from_env() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 POSTGRES_PASSWORD=s3cret POSTGRES_DB=boarddb DB_URL=jdbc:postgresql://localhost:5432/board \
    MINIO_ROOT_USER=mu MINIO_ROOT_PASSWORD=mp12345678 ./scripts/k8s.sh up
  rc_is 0 || return 1
  local f="$FAKE_STATE/secret.env"
  if ! { grep -qx 'POSTGRES_PASSWORD=s3cret' "$f" && grep -qx 'DB_PASSWORD=s3cret' "$f" \
    && grep -qx 'DB_URL=jdbc:postgresql://board-postgres:5432/boarddb' "$f" \
    && grep -qx 'MINIO_ROOT_USER=mu' "$f" && grep -qx 'MINIO_ROOT_PASSWORD=mp12345678' "$f" \
    && grep -qx 'UPLOADS_ACCESS_KEY=mu' "$f" && ! grep -q 'localhost' "$f"; }; then
    echo "--- secret.env:"; cat "$f"; return 1
  fi
  if grep -rqs 's3cret' "$ROOT/deploy"; then echo "비밀값이 리포에 남았다"; return 1; fi
}
check "TASK-36#1 Secret 은 env 파일(환경변수) 값으로 스크립트가 만든다(클러스터 안 주소로, 리포에 남기지 않는다)" t_secret_from_env
t_secret_no_tempfile() {
  local td="$TMP/tmpdir-secret"; rm -rf "$td"; mkdir -p "$td"
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 TMPDIR="$td" POSTGRES_PASSWORD=leak-me-123 FAKE_KUBECTL_FAIL_SECRET=1 ./scripts/k8s.sh up  # ---- 25
  rc_is 1 && called "create secret generic board-env --from-env-file=/dev/stdin" && lacks_text "leak-me-123" || return 1
  [ -z "$(ls -A "$td")" ] || { echo "TMPDIR 에 파일이 남았다:"; ls -la "$td"; return 1; }
  grep -rqs 'leak-me-123' "$td" && { echo "평문 비밀값이 남았다"; return 1; }
  grep -q 'mktemp' scripts/k8s.sh && { echo "k8s.sh 가 mktemp 를 쓴다"; return 1; }
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 TMPDIR="$td" POSTGRES_PASSWORD=leak-me-123 ./scripts/k8s.sh up
  rc_is 0 && [ -z "$(ls -A "$td")" ] && lacks_text "leak-me-123"
}
check "TASK-36#1 Secret 은 임시 파일 없이 stdin 으로 넘긴다 — kubectl 이 실패해도 평문이 남지 않고, 값을 출력하지 않는다" t_secret_no_tempfile
SPECIAL_PW='p a"s'"'"'s $x `y` \n ;&|<> @:/#% end '
t_secret_special_values() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 POSTGRES_PASSWORD="$SPECIAL_PW" MINIO_ROOT_PASSWORD='pw@:/#%x' ./scripts/k8s.sh up
  rc_is 0 && lacks_text "$SPECIAL_PW" || return 1
  local f="$FAKE_STATE/secret.env"
  if ! { grep -qxF "POSTGRES_PASSWORD=$SPECIAL_PW" "$f" && grep -qxF "DB_PASSWORD=$SPECIAL_PW" "$f" \
    && grep -qxF 'MINIO_ROOT_PASSWORD=pw@:/#%x' "$f" && grep -qxF 'UPLOADS_SECRET_KEY=pw@:/#%x' "$f"; }; then
    echo "--- secret.env:"; cat "$f"; return 1
  fi
}
check "TASK-36#1 Secret 값의 공백·따옴표·특수문자(\$ \` \\ ; @:/#%)를 그대로 넣는다(값은 출력하지 않는다)" t_secret_special_values
if [ -n "$REAL_KUBECTL" ] && need_tool jq && need_tool yq; then
  t_secret_real_kubectl() {
    fake_reset
    run_capture k8s_run SKIP_BUILD=1 FAKE_REAL_SECRET=1 POSTGRES_PASSWORD="$SPECIAL_PW" MINIO_ROOT_PASSWORD='pw@:/#%x' ./scripts/k8s.sh up  # ---- 26
    rc_is 0 || return 1
    local got
    got="$(y2j <"$FAKE_STATE/applied.yaml" \
      | jq -r '.[] | select(.kind == "Secret") | .data.POSTGRES_PASSWORD' | base64 -d)"
    [ "$got" = "$SPECIAL_PW" ] || { echo "kubectl 이 값을 바꿨다: [$got]"; return 1; }
    got="$(y2j <"$FAKE_STATE/applied.yaml" \
      | jq -r '.[] | select(.kind == "Secret") | .data.MINIO_ROOT_PASSWORD' | base64 -d)"
    [ "$got" = 'pw@:/#%x' ] || { echo "kubectl 이 MinIO 값을 바꿨다: [$got]"; return 1; }
  }
  check "TASK-36#1 진짜 kubectl(--dry-run=client)로 만든 Secret 의 값이 env 파일 값과 바이트 단위로 같다" t_secret_real_kubectl
fi
t_secret_newline_rejected() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 POSTGRES_PASSWORD=$'line1\nINJECTED=1' ./scripts/k8s.sh up
  rc_is 1 && has_text "POSTGRES_PASSWORD" && has_text "줄바꿈" && lacks_text "INJECTED" && not_called "create secret" || return 1
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 JWT_SECRET=$'abc\rdef' ./scripts/k8s.sh up
  rc_is 1 && has_text "JWT_SECRET" && has_text "줄바꿈" && not_called "create secret"
}
check "TASK-36#1 Secret 값에 줄바꿈(\\n·\\r)이 있으면 키 이름과 함께 분명한 오류로 거부한다(값은 출력하지 않는다)" t_secret_newline_rejected
check "TASK-36#1 make k8s-up·k8s-profile 은 env 파일을 읽는다(local_env)" sh -c 'make -n k8s-up | grep -q "local-env.sh" && make -n k8s-profile PROFILES=core | grep -q "local-env.sh"'
check "TASK-36#1 문서: UPLOADS_BUCKET 은 Secret 이 아니라 ConfigMap(core kustomization)에 고정 — k8s.sh 머리말이 그렇게 말한다" sh -c '
  ! grep -E "^#.*Secret 값:.*UPLOADS_BUCKET" scripts/k8s.sh && grep -Eq "^#.*UPLOADS_BUCKET.*ConfigMap" scripts/k8s.sh \
    && grep -q "UPLOADS_BUCKET=board-uploads" deploy/k8s/profiles/core/kustomization.yaml'
t_readme_pg_password_reset() {
  local item
  item="$(awk '/initdb/ { f = 1 } f && /^- / && !/initdb/ { exit } f { print }' README.md)"  # ---- 27
  if ! { [ -n "$item" ] && grep -q 'POSTGRES_PASSWORD' <<<"$item" && grep -q 'make k8s-down' <<<"$item"; }; then
    echo "README 에 initdb·POSTGRES_PASSWORD·make k8s-down 안내가 없다"; return 1
  fi
}
check "TASK-36#1 README: PVC 가 생긴 뒤 POSTGRES_PASSWORD 를 바꾸면 DB 비밀번호는 안 바뀐다(initdb 1회) — make k8s-down 으로 초기화 안내" t_readme_pg_password_reset
t_smoke_ok() {
  fake_reset; k3s_state running
  run_capture k8s_run FAKE_ACTIVE_PROFILES=core ./scripts/k8s.sh smoke
  rc_is 0 && called "Host: board.local http://127.0.0.1:80/api/actuator/health" && not_called "board.localhost" && has_text "UP" && has_text "사용 가능"
}
check "TASK-36#1 TASK-36#10 make k8s-smoke: VM 안 127.0.0.1(ServiceLB) + Host: board.local(Traefik 인그레스)로 /api/actuator/health 가 UP, 메모리 출력" t_smoke_ok
t_smoke_down() {
  fake_reset; k3s_state running
  run_capture k8s_run FAKE_ACTIVE_PROFILES=core FAKE_HEALTH_BODY='{"status":"DOWN"}' ./scripts/k8s.sh smoke
  rc_is 1 && has_text "DOWN" || return 1
  fake_reset; k3s_state stopped
  run_capture k8s_run FAKE_ACTIVE_PROFILES=core ./scripts/k8s.sh smoke
  rc_is 1 && has_text "make k8s-up" && not_called "curl"
}
check "TASK-36#1 health 가 UP 이 아니거나 k3s 가 꺼져 있으면 k8s-smoke 는 실패" t_smoke_down
t_status() {
  fake_reset; k3s_state running
  run_capture k8s_run FAKE_ACTIVE_PROFILES=core ./scripts/k8s.sh status
  rc_is 0 && has_text "k3s: running (v1.36.4+k3s1)" && has_text "켜진 프로필: core" && has_text "board-backend" && has_text "사용 가능" || return 1
  fake_reset
  run_capture k8s_run ./scripts/k8s.sh status
  rc_is 0 && has_text "k3s: absent"
}
check "TASK-36#1 make k8s-status: 상태·버전·켜진 프로필·pod·VM 메모리" t_status
t_up_no_jobs() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 FAKE_NO_JOBS=1 ./scripts/k8s.sh up
  rc_is 0 && not_called "wait --for=condition=complete" && called "rollout status"  # ---- 28
}
check "TASK-36#1 Job 이 없는 프로필이면 Job 대기를 건너뛴다" t_up_no_jobs
t_job_failed_fast() {
  fake_reset
  local start end
  start=$(date +%s)
  run_capture k8s_run SKIP_BUILD=1 K8S_WAIT_TIMEOUT=300s FAKE_JOB_STATUS="board/board-migrate Failed" ./scripts/k8s.sh up  # ---- 29
  end=$(date +%s)
  rc_is 1 && has_text "board-migrate" && has_text "FAKE-JOB-LOG" && called "-n board logs job/board-migrate" \
    && not_called "rollout status" || return 1
  [ $((end - start)) -lt 10 ] || { echo "$((end - start))초 — Failed 면 바로 끝나야 한다"; return 1; }
}
check "TASK-36#1 TASK-36#3 Job 이 Failed 면 시간 초과를 기다리지 않고 바로 실패하고 Job 로그를 출력한다" t_job_failed_fast
t_job_timeout_logs() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 K8S_WAIT_TIMEOUT=1s FAKE_JOB_STATUS="board/board-migrate " ./scripts/k8s.sh up
  rc_is 1 && has_text "1s" && has_text "board-migrate" && has_text "FAKE-JOB-LOG" && not_called "rollout status"
}
check "TASK-36#1 TASK-36#3 Job 이 시간 안에 끝나지 않아도 실패하고 Job 로그를 출력한다" t_job_timeout_logs

# ================================================================ TASK-36#1 deploy/rocky/k3s-install.sh: 고정 버전·sha256, k3s-selinux, 부팅 때 켜지 않기, metrics-server 끔, 멱등
I36="$TMP/k3s-install"  # ---- 30
mkdir -p "$I36/bin"
cat >"$I36/bin/curl" <<'SH'
#!/usr/bin/env bash
out=""; url=""
while [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift 2 ;; -*) shift ;; *) url="$1"; shift ;; esac; done
printf 'curl %s\n' "$url" >>"$FAKE_STATE/calls.log"
case "$url" in
  *k3s-arm64) printf '#!/bin/sh\necho "k3s version v1.36.4+k3s1 (fake)"\n' >"$out" ;;
  *install.sh) printf 'echo "installer $* SKIP_ENABLE=${INSTALL_K3S_SKIP_ENABLE:-} SKIP_START=${INSTALL_K3S_SKIP_START:-} SKIP_DOWNLOAD=${INSTALL_K3S_SKIP_DOWNLOAD:-} SKIP_SELINUX_RPM=${INSTALL_K3S_SKIP_SELINUX_RPM:-}" >>"$FAKE_STATE/calls.log"\n: >"$K3S_SYSTEMD_DIR/k3s.service"\n' >"$out" ;;
  *) echo rpm >"$out" ;;
esac
SH
cat >"$I36/bin/sha256sum" <<'SH'
#!/usr/bin/env bash
l="$(cat)"; printf 'sha256sum %s\n' "$l" >>"$FAKE_STATE/calls.log"
[ -f "${l##* }" ] && [ "${FAKE_SHA_BAD:-0}" != 1 ]
SH
printf '#!/usr/bin/env bash\necho 0\n' >"$I36/bin/id"
printf '#!/usr/bin/env bash\necho aarch64\n' >"$I36/bin/uname"
printf '#!/usr/bin/env bash\necho "${FAKE_SELINUX:-Enforcing}"\n' >"$I36/bin/getenforce"
printf '#!/usr/bin/env bash\necho "rpm $*" >>"$FAKE_STATE/calls.log"\n[ -f "$FAKE_STATE/rpm-installed" ]\n' >"$I36/bin/rpm"
printf '#!/usr/bin/env bash\necho "dnf $*" >>"$FAKE_STATE/calls.log"\n: >"$FAKE_STATE/rpm-installed"\n' >"$I36/bin/dnf"
chmod +x "$I36/bin/"*
inst_run() {
  env K3S_BIN_DIR="$FAKE_STATE/root/bin" K3S_CONFIG_DIR="$FAKE_STATE/root/etc" K3S_CACHE_DIR="$FAKE_STATE/root/cache" \
    K3S_SYSTEMD_DIR="$FAKE_STATE/root/systemd" K3S_STAMP_DIR="$FAKE_STATE/root/stamp" PATH="$I36/bin:$PATH" "$@"
}
inst_prep() { fake_reset; mkdir -p "$FAKE_STATE/root/systemd"; }
t_install_fresh() {
  inst_prep
  run_capture inst_run bash deploy/rocky/k3s-install.sh
  rc_is 0 && called "curl https://github.com/k3s-io/k3s/releases/download/v1.36.4%2Bk3s1/k3s-arm64" \
    && called "curl https://raw.githubusercontent.com/k3s-io/k3s/v1.36.4%2Bk3s1/install.sh" \
    && called "dnf -y -q install $FAKE_STATE/root/cache/k3s-selinux-1.6-1.el9.noarch.rpm" \
    && called "installer server SKIP_ENABLE=true SKIP_START=true SKIP_DOWNLOAD=true SKIP_SELINUX_RPM=true" \
    && grep -qx 'selinux: true' "$FAKE_STATE/root/etc/config.yaml.d/00-board.yaml" \
    && grep -qx '  - metrics-server' "$FAKE_STATE/root/etc/config.yaml.d/00-board.yaml" \
    && [ -x "$FAKE_STATE/root/bin/k3s" ]
}
check "TASK-36#1 k3s-install.sh: k3s-selinux RPM·고정 버전 바이너리·태그 고정 install.sh 로 설치, 부팅 때 켜지 않고(SKIP_ENABLE·SKIP_START) metrics-server 끔" t_install_fresh
t_install_idempotent() {
  inst_prep
  inst_run bash deploy/rocky/k3s-install.sh >/dev/null 2>&1 || { echo "첫 실행 실패"; return 1; }
  : >"$FAKE_STATE/calls.log"
  run_capture inst_run bash deploy/rocky/k3s-install.sh
  rc_is 0 && has_text "이미 설치돼 있다" && not_called "curl" && not_called "dnf" && not_called "installer"
}
check "TASK-36#1 TASK-98#3 k3s-install.sh 는 다시 돌려도 된다(같은 버전이면 받지도 설치하지도 않는다)" t_install_idempotent
t_install_enable() {
  inst_prep
  run_capture inst_run bash deploy/rocky/k3s-install.sh --enable
  rc_is 0 && called "installer server SKIP_ENABLE= SKIP_START= SKIP_DOWNLOAD=true"
}
check "TASK-36#1 TASK-98#3 k3s-install.sh --enable(AWS 노드)은 부팅 때 켜고 시작한다" t_install_enable
t_install_refuses() {
  inst_prep
  run_capture inst_run FAKE_SELINUX=Permissive bash deploy/rocky/k3s-install.sh
  rc_is 1 && has_text "Enforcing" && not_called "curl" || return 1
  inst_prep
  run_capture inst_run FAKE_SHA_BAD=1 bash deploy/rocky/k3s-install.sh
  rc_is 1 && has_text "sha256 불일치" && not_called "installer" && [ ! -e "$FAKE_STATE/root/bin/k3s" ]
}
check "TASK-36#1 k3s-install.sh 는 SELinux 가 Enforcing 이 아니거나 sha256 이 다르면 실패한다(SELinux 를 끄지 않는다)" t_install_refuses
check "TASK-36#1 k3s-install.sh: k3s v1.36.4+k3s1·바이너리·설치 스크립트·k3s-selinux sha256(64자리) 고정, make k8s-up 이 같은 스크립트를 부른다" sh -c '
  f=deploy/rocky/k3s-install.sh
  grep -Eq "^K3S_VERSION=\"v1\.36\.4\+k3s1\"$" $f && grep -Eq "^K3S_SHA256=\"[0-9a-f]{64}\"" $f \
    && grep -Eq "^K3S_INSTALLER_SHA256=\"[0-9a-f]{64}\"$" $f && grep -Eq "^K3S_SELINUX_SHA256=\"[0-9a-f]{64}\"$" $f \
    && ! grep -v "^#" $f | grep -q "get.k3s.io" && grep -q "deploy/rocky/k3s-install.sh" scripts/k8s.sh'
check "TASK-36#1 AWS 노드도 같은 설치 스크립트를 쓴다(infra/platform prod k3s_install_cmd = k3s-install.sh --enable)" \
  grep -Eq '^k3s_install_cmd += "/opt/board-src/deploy/rocky/k3s-install.sh --enable"$' infra/platform/envs/prod.tfvars
check "TASK-36#1 kubeconform 스키마 버전이 k3s 와 같은 마이너(1.36)" sh -c 'grep -q "^K8S_SCHEMA_VERSION=\"1.36" scripts/k8s-validate.sh'



RENDER_OK=0  # ---- 31
if need_tool kubectl && need_tool jq && need_tool yq; then
  RENDER_OK=1
  kubectl kustomize deploy/k8s/base | y2j >"$TMP/base.json"
  for d in deploy/k8s/profiles/*/; do
    p="$(basename "$d")"
    kubectl kustomize "$d" | y2j >"$TMP/profile-$p.json"
  done
fi
containers_jq='.[] | select(.kind == "Deployment" or .kind == "StatefulSet" or .kind == "Job" or .kind == "DaemonSet" or .kind == "Pod")
  | (if .kind == "Pod" then .spec else .spec.template.spec end) as $s
  | .kind as $k | .metadata.name as $n
  | (($s.containers // []) + ($s.initContainers // []))[] | {kind: $k, name: $n, container: .name, resources: .resources}'  # ---- 32

# ================================================================ TASK-36#2 TASK-36#B1 모든 pod 에 requests/limits, 예산 파일 ≥ 매니페스트 메모리 한도 합계
# MiB 로: 256Mi → 256, 1Gi → 1024
mib() { awk -v v="$1" 'BEGIN { if (v ~ /Gi$/) { sub(/Gi$/, "", v); print v * 1024 } else if (v ~ /Mi$/) { sub(/Mi$/, "", v); print v + 0 } else { print "bad:" v } }'; }
if [ "$RENDER_OK" = 1 ]; then
  t_all_resources() {
    local f bad
    for f in "$TMP"/profile-*.json; do
      bad="$(jq -c "[$containers_jq | select(.resources.requests.memory == null or .resources.requests.cpu == null or .resources.limits.memory == null or .resources.limits.cpu == null)]" "$f")"
      [ "$bad" = "[]" ] || { echo "$(basename "$f"): requests/limits(cpu·memory) 없음: $bad"; return 1; }
      [ "$(jq "[$containers_jq] | length" "$f")" -gt 0 ] || { echo "$(basename "$f"): 컨테이너가 없다"; return 1; }
    done
  }
  check "TASK-36#2 모든 프로필의 모든 컨테이너(초기화 컨테이너 포함)에 requests·limits(cpu·memory)" t_all_resources
  t_budget_covers_manifests() {
    local f p sum budget
    for f in "$TMP"/profile-*.json; do
      p="$(basename "$f" .json)"; p="${p#profile-}"
      sum=0
      while IFS=' ' read -r _kind replicas mem; do
        sum=$((sum + replicas * $(mib "$mem")))  # ---- 33
      done < <(jq -r '.[] | select(.kind == "Deployment" or .kind == "StatefulSet" or .kind == "Job")
        | (.spec.replicas // 1) as $r | .kind as $k | .spec.template.spec.containers[] | "\($k) \($r) \(.resources.limits.memory)"' "$f")
      budget="$(awk -v p="$p" '$1 == "profile" && $2 == p { print $3 }' deploy/k8s/budgets.txt)"
      [ -n "$budget" ] || { echo "budgets.txt 에 profile $p 가 없다"; return 1; }
      [ "$sum" -le "$budget" ] || { echo "프로필 $p: 매니페스트 메모리 한도 합 ${sum}MiB > 예산 ${budget}MiB"; return 1; }
      echo "$p: ${sum}MiB ≤ ${budget}MiB"
    done
  }
  check "TASK-36#2 TASK-36#B1 프로필마다 매니페스트의 메모리 한도 합계 ≤ budgets.txt 예산(문서의 숫자가 실제와 같다)" t_budget_covers_manifests
  t_init_le_main() {
    local f
    for f in "$TMP"/profile-*.json; do
      jq -e '[.[] | select(.spec.template.spec.initContainers != null) | .spec.template.spec as $s
        | ([$s.initContainers[].resources.limits.memory | sub("Mi$"; "") | tonumber] | max)
          <= ([$s.containers[].resources.limits.memory | sub("Mi$"; "") | tonumber] | add)] | all' "$f" >/dev/null \
        || { echo "$(basename "$f"): 초기화 컨테이너 메모리 한도가 앱보다 크다"; return 1; }
    done
  }
  check "TASK-36#B1 초기화 컨테이너의 메모리 한도는 앱 컨테이너 합 이하(예산 계산이 맞게)" t_init_le_main
  t_recreate() {
    jq -e '[.[] | select(.kind == "Deployment") | .spec.strategy.type == "Recreate"] | all' "$TMP"/profile-core.json >/dev/null \
      || { echo "core Deployment 는 Recreate 여야 한다(롤링 업데이트는 잠깐 두 벌 → 예산 초과)"; return 1; }
  }
  t_pull_never() {
    jq -e '[.[] | select(.kind == "Deployment" or .kind == "Job") | .spec.template.spec | ((.containers // []) + (.initContainers // []))[]
      | select(.image | startswith("localhost/board-backend")) | .imagePullPolicy == "Never"] | (length > 0 and all)' "$TMP"/profile-core.json >/dev/null \
      || { echo "백엔드 이미지(localhost/board-backend)는 imagePullPolicy: Never 여야 한다(k3s ctr import, 레지스트리 없음)"; return 1; }
    ! grep -rq "k3d-registry\|:5001" deploy/k8s/profiles || { echo "옛 k3d 레지스트리 주소가 남았다"; return 1; }
  }
  check "TASK-36#1 백엔드 이미지는 localhost/board-backend:dev + imagePullPolicy: Never(레지스트리 컨테이너 없음)" t_pull_never
  t_ingress_board_local() {
    jq -e '[.[] | select(.kind == "Ingress")] | length == 1 and (.[0].spec.rules | length == 1) and .[0].spec.rules[0].host == "board.local"
      and ([.[0].spec.rules[0].http.paths[] | "\(.path) \(.backend.service.name)"] == ["/api board-backend"])' "$TMP"/profile-core.json >/dev/null \
      || { echo "Ingress 는 host board.local, /api → board-backend 하나여야 한다"; return 1; }
    jq -e '[.[] | select(.kind == "ConfigMap" and (.metadata.name | startswith("board-backend-config"))) | .data.PUBLIC_BASE_URL] == ["http://board.local"]' "$TMP"/profile-core.json >/dev/null \
      || { echo "PUBLIC_BASE_URL 이 http://board.local 이 아니다"; return 1; }
    ! grep -rq "board\.localhost" deploy/k8s scripts/k8s.sh scripts/_k8s.sh README.md || { echo "board.localhost 가 남았다"; return 1; }
    grep -q "TASK-37" deploy/k8s/profiles/core/backend.yaml || { echo "/ (프론트) 가 아직 없다는 것과 TASK-37 을 매니페스트에 적는다"; return 1; }
  }
  check "TASK-36#10 Ingress 는 board.local 의 /api → backend(같은 오리진, / 프론트는 TASK-37 에서 — 매니페스트에 적었다), PUBLIC_BASE_URL=http://board.local" t_ingress_board_local
  check "TASK-36#B1 core Deployment 는 Recreate(롤아웃 중 두 벌이 떠 예산을 넘지 않게)" t_recreate
  check "TASK-36#2 TASK-36#B1 예산 파일: vm-min·k3s-server·limit·core 가 있고 core 는 약 1.6GB, k3s 서버 + 합계 상한 ≤ VM 최소 메모리, k3d 키 없음" sh -c '
    f=deploy/k8s/budgets.txt
    vm=$(awk "\$1==\"vm-min\"{print \$2}" $f); ks=$(awk "\$1==\"k3s-server\"{print \$2}" $f); lim=$(awk "\$1==\"limit\"{print \$2}" $f); core=$(awk "\$1==\"profile\" && \$2==\"core\"{print \$3}" $f)
    [ -n "$vm" ] && [ -n "$ks" ] && [ -n "$lim" ] && [ -n "$core" ] && [ "$core" -ge 1400 ] && [ "$core" -le 1800 ] \
      && [ $((ks + lim)) -le "$vm" ] && [ "$core" -le "$lim" ] && ! grep -q "^docker-min" $f'
  check "TASK-36#2 TASK-36#B1 README 의 예산 표가 budgets.txt 와 같다(문서·스크립트가 같은 숫자)" sh -c '
    awk "\$1==\"profile\"{print \$2, \$3}" deploy/k8s/budgets.txt | while read -r p m; do grep -Eq "\| *$p *\| *$m *MiB" README.md || { echo "README 에 $p $m MiB 없음"; exit 1; }; done'
fi

# ================================================================ TASK-36#1 MinIO 버킷 준비 Job: 자격 증명은 URL(MC_HOST_*)에 넣지 않는다(특수문자 @:/#% 가 깨지지 않게)
if [ "$RENDER_OK" = 1 ]; then
  t_minio_init_creds() {
    local f="$TMP/profile-core.json"
    jq -e '.[] | select(.kind == "Job" and .metadata.name == "board-minio-init") | .spec.template.spec.containers[0]
      | ([.env[] | select(.valueFrom.secretKeyRef != null) | .name] | sort == ["MINIO_ROOT_PASSWORD", "MINIO_ROOT_USER"])
        and ([.env[].name] | index("MC_HOST_local") == null)
        and (.args | join(" ") | contains("mc alias set local http://board-minio:9000 \"$MINIO_ROOT_USER\" \"$MINIO_ROOT_PASSWORD\""))' "$f" >/dev/null \
      || { echo "board-minio-init: env 로 받은 MINIO_ROOT_USER·PASSWORD 를 mc alias set 에 따옴표로 넘겨야 한다(MC_HOST_local 금지)"; return 1; }
    ! grep -rq 'MC_HOST' deploy/k8s scripts/k8s.sh || { echo "MC_HOST 가 남았다"; return 1; }
  }
  check "TASK-36#1 MinIO 초기화 Job 은 자격 증명을 env 로 받아 mc alias set 에 넘긴다(URL 에 넣지 않아 @:/#% 도 된다)" t_minio_init_creds
fi

# ================================================================ TASK-36#3 Flyway 마이그레이션은 앱 기동과 분리한 Job
if [ "$RENDER_OK" = 1 ]; then
  t_migrate_job() {
    local f="$TMP/profile-core.json"
    jq -e '[.[] | select(.kind == "Job" and .metadata.name == "board-migrate")] | length == 1' "$f" >/dev/null || { echo "Job board-migrate 없음"; return 1; }
    jq -e '.[] | select(.kind == "Job" and .metadata.name == "board-migrate") | .metadata.labels["board.dev/rerun"] == "true"
      and (.spec.template.spec.containers[0].command | join(" ") | test("com.example.board.common.MigrationJob migrate$"))' "$f" >/dev/null \
      || { echo "Job 명령이 MigrationJob migrate 가 아니다"; return 1; }
  }
  check "TASK-36#3 core 에 마이그레이션 Job(board-migrate: 백엔드 이미지의 MigrationJob migrate, 매 적용마다 다시 돈다)" t_migrate_job
  t_backend_no_startup_migration() {
    local f="$TMP/profile-core.json"
    jq -e '.[] | select(.kind == "Deployment" and .metadata.name == "board-backend") | .spec.template.spec
      | ([.containers[0].env[] | select(.name == "SPRING_PROFILES_ACTIVE") | .value] == ["k8s"])
        and ([.initContainers[] | select(.command | join(" ") | test("MigrationJob await$"))] | length == 1)' "$f" >/dev/null \
      || { echo "board-backend: SPRING_PROFILES_ACTIVE=k8s 와 initContainer(MigrationJob await)가 필요하다"; return 1; }
  }
  check "TASK-36#3 backend 는 k8s 프로필(기동 시 마이그레이션 끔)로 뜨고, 초기화 컨테이너가 Job 의 마이그레이션 완료를 기다린다" t_backend_no_startup_migration
fi
check "TASK-36#3 application-k8s.properties 가 spring.flyway.enabled=false" grep -qx 'spring.flyway.enabled=false' backend/src/main/resources/application-k8s.properties
check "TASK-36#3 docker-compose·운영(AWS) 경로는 그대로(기본 프로필 = 기동 시 마이그레이션)" sh -c '
  ! grep -q "spring.flyway.enabled" backend/src/main/resources/application.properties \
  && ! grep -rq "SPRING_PROFILES_ACTIVE" docker-compose.yml deploy/docker-compose.prod.yml deploy/render-env.sh'

# ================================================================ TASK-36#5 kustomize build + kubeconform 오프라인 검증(증가 10초 미만)
if need_tool kubectl && need_tool kubeconform; then
  t_validate_all() {
    local start end
    start=$(date +%s)
    run_capture ./scripts/k8s-validate.sh
    end=$(date +%s)
    rc_is 0 && has_text "deploy/k8s/base" && has_text "deploy/k8s/profiles/core" && has_text "Invalid: 0" || return 1
    [ $((end - start)) -lt 10 ] || { echo "$((end - start))초 — 10초 미만이어야 한다"; return 1; }
  }
  check "TASK-36#5 scripts/k8s-validate.sh: base·모든 프로필을 kustomize 렌더 + kubeconform(-strict) 검증, 10초 미만" t_validate_all
  t_validate_offline() {
    grep -q 'schema-location' scripts/k8s-validate.sh && ! grep -E 'kubeconform .*https?://' scripts/k8s-validate.sh \
      && ls deploy/k8s/schemas/*.json >/dev/null 2>&1 \
      && run_capture env HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 ./scripts/k8s-validate.sh && rc_is 0  # ---- 34
  }
  check "TASK-36#5 kubeconform 은 오프라인(리포에 고정한 스키마, 프록시를 막아도 통과)" t_validate_offline
  t_validate_rejects() {
    local bad="$TMP/badk"; mkdir -p "$bad"
    printf 'apiVersion: kustomize.config.k8s.io/v1beta1\nkind: Kustomization\nresources: [d.yaml]\n' >"$bad/kustomization.yaml"
    printf 'apiVersion: apps/v1\nkind: Deployment\nmetadata:\n  name: x\nspec:\n  replicas: "two"\n  selector: {}\n  template:\n    spec:\n      containers:\n      - name: a\n        imagee: x\n' >"$bad/d.yaml"
    run_capture ./scripts/k8s-validate.sh "$bad"
    rc_is 1
  }
  check "TASK-36#5 잘못된 매니페스트(타입·모르는 필드)는 실패한다" t_validate_rejects
  t_validate_missing_schema() {
    local bad="$TMP/nosch"; mkdir -p "$bad"
    printf 'apiVersion: kustomize.config.k8s.io/v1beta1\nkind: Kustomization\nresources: [d.yaml]\n' >"$bad/kustomization.yaml"
    printf 'apiVersion: v1\nkind: ReplicationController\nmetadata:\n  name: x\n' >"$bad/d.yaml"
    run_capture ./scripts/k8s-validate.sh "$bad"
    rc_is 1 && has_text "--update-schemas"
  }
  check "TASK-36#5 리포에 스키마가 없는 종류는 실패하고 --update-schemas 를 안내한다(조용히 건너뛰지 않는다)" t_validate_missing_schema
fi
check "TASK-36#5 --update-schemas 는 움직이는 master 가 아니라 고정한 커밋(40자리 SHA)에서 받는다" sh -c '
  grep -Eq "^K8S_SCHEMA_REF=\"[0-9a-f]{40}\"$" scripts/k8s-validate.sh && grep -q "kubernetes-json-schema/\${K8S_SCHEMA_REF}/" scripts/k8s-validate.sh \
    && ! grep -q "kubernetes-json-schema/master" scripts/k8s-validate.sh'
check "TASK-36#5 scripts/test.sh 는 k8s 스위트를 돌린다" grep -q 'scripts/test/k8s_test.sh' scripts/test.sh
check "TASK-36#5 CI 는 kubeconform 을 설치한다(REQUIRE_LINTERS=1 로 필수)" sh -c 'grep -q "kubeconform" .github/workflows/ci.yml'

# ================================================================ TASK-36#1 바쁜 VM: k3s API 준비 대기·일시 오류 재시도(2026-11-30 실측 — TLS handshake timeout)
kc_count() { grep -c -- "$1" "$FAKE_STATE/calls.log" || true; }
t_api_readyz_wait() {
  fake_reset; k3s_state stopped
  run_capture k8s_run SKIP_BUILD=1 FAKE_READYZ_FAILS=3 ./scripts/k8s.sh up
  if ! { rc_is 0 && [ "$(kc_count 'get --raw /readyz')" = 4 ] && called_before "get --raw /readyz" "apply -k $ROOT/deploy/k8s/base"; }; then calls; return 1; fi
  fake_reset; k3s_state stopped
  run_capture k8s_run SKIP_BUILD=1 FAKE_READYZ_FAILS=2 FAKE_READYZ_BODY="[-]etcd failed: reason withheld" K8S_API_TIMEOUT=1s ./scripts/k8s.sh up
  if ! { rc_is 1 && has_text "/readyz" && has_text "K8S_API_TIMEOUT" && has_text "load average: 13.20" && has_text "다른 UTM VM" \
    && has_text "한가할 때" && not_called "apply -k"; }; then calls; return 1; fi
}
check "TASK-36#1 k3s 를 켠 뒤 /readyz 가 ok 일 때까지 기다리고(K8S_API_TIMEOUT), 끝내 안 되면 VM 부하(uptime)·해결을 알리고 apply 하지 않는다" t_api_readyz_wait
t_api_transient_retry() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 FAKE_KC_TRANSIENT_ON="apply -k $ROOT/deploy/k8s/base" FAKE_KC_TRANSIENT_N=2 \
    FAKE_KC_TRANSIENT_MSG='error validating "/repo/deploy/k8s/base": error validating data: failed to download openapi: Get "https://127.0.0.1:6443/openapi/v2?timeout=32s": net/http: TLS handshake timeout' \
    ./scripts/k8s.sh up
  if ! { rc_is 0 && [ "$(kc_count "apply -k $ROOT/deploy/k8s/base")" = 3 ] && has_text "다시 (2/"; }; then calls; return 1; fi
  local m
  for m in "Unable to connect to the server: net/http: TLS handshake timeout" \
           "The connection to the server 127.0.0.1:6443 was refused - did you specify the right host or port?" \
           "Get \"https://127.0.0.1:6443/apis\": dial tcp 127.0.0.1:6443: connect: connection refused" \
           "Unable to connect to the server: dial tcp 127.0.0.1:6443: i/o timeout"; do
    fake_reset
    run_capture k8s_run SKIP_BUILD=1 K8S_WAIT_TIMEOUT=30s FAKE_KC_TRANSIENT_ON="rollout status deployment.apps/board-backend" FAKE_KC_TRANSIENT_MSG="$m" ./scripts/k8s.sh up
    if ! { rc_is 0 && [ "$(kc_count "rollout status deployment.apps/board-backend")" = 2 ]; }; then echo "일시 오류로 다시 해야 한다: $m"; calls; return 1; fi
  done
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 POSTGRES_PASSWORD=s3cret FAKE_KC_TRANSIENT_ON=" apply -f - " FAKE_KC_TRANSIENT_STDIN=1 ./scripts/k8s.sh up
  if ! { rc_is 0 && [ "$(kc_count " apply -f -$")" = 2 ] && grep -q "kind: Secret" "$FAKE_STATE/applied.yaml" && lacks_text "s3cret"; }; then calls; return 1; fi
}
check "TASK-36#1 up 의 kubectl(apply·rollout·Secret)은 k3s API 일시 오류(TLS handshake timeout·6443 연결 거부·Unable to connect·i/o timeout)면 다시 해 통과한다" t_api_transient_retry
t_api_transient_profile_smoke() {
  fake_reset; k3s_state running
  run_capture k8s_run PROFILES=core FAKE_KC_TRANSIENT_ON="apply -k $ROOT/deploy/k8s/profiles/core" ./scripts/k8s.sh profile
  if ! { rc_is 0 && [ "$(kc_count "apply -k $ROOT/deploy/k8s/profiles/core")" = 2 ]; }; then calls; return 1; fi
  fake_reset; k3s_state running
  run_capture k8s_run FAKE_ACTIVE_PROFILES=core FAKE_KC_TRANSIENT_ON="-l board.dev/profile -o" ./scripts/k8s.sh smoke
  if ! { rc_is 0 && has_text "UP" && has_text "다시 (1/"; }; then calls; return 1; fi
}
check "TASK-36#1 profile·smoke 의 kubectl 도 일시 오류를 다시 한다" t_api_transient_profile_smoke
t_api_transient_gives_up() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 K8S_WAIT_TIMEOUT=30s K8S_API_RETRIES=2 FAKE_KC_TRANSIENT_ON="rollout status" FAKE_KC_TRANSIENT_N=99 ./scripts/k8s.sh up
  if ! { rc_is 1 && [ "$(kc_count "rollout status")" = 3 ] && has_text "TLS handshake timeout" && has_text "load average: 13.20" \
    && has_text "K8S_API_TIMEOUT" && has_text "다른 UTM VM"; }; then calls; return 1; fi
}
check "TASK-36#1 일시 오류가 계속되면 정해진 횟수만 다시 하고, VM 부하(uptime)·원인·해결(한가할 때 다시·다른 UTM VM 멈추기·K8S_API_TIMEOUT)을 알리고 실패" t_api_transient_gives_up
t_api_real_error_fails_fast() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 FAKE_KC_FATAL_ON="apply -k $ROOT/deploy/k8s/profiles/core" \
    FAKE_KC_FATAL_MSG='error: error validating "deploy/k8s/profiles/core": error validating data: ValidationError(Deployment.spec.replicas): invalid type' ./scripts/k8s.sh up
  if ! { rc_is 1 && [ "$(kc_count "apply -k $ROOT/deploy/k8s/profiles/core")" = 1 ] && has_text "ValidationError" && lacks_text "다시 (1/"; }; then calls; return 1; fi
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 FAKE_KC_FATAL_ON="apply -k $ROOT/deploy/k8s/base" \
    FAKE_KC_FATAL_MSG='Error from server (Forbidden): namespaces "board" is forbidden' ./scripts/k8s.sh up
  if ! { rc_is 1 && [ "$(kc_count "apply -k $ROOT/deploy/k8s/base")" = 1 ] && lacks_text "다시 (1/"; }; then calls; return 1; fi
}
check "TASK-36#1 진짜 오류(매니페스트 검증 오류·Error from server 4xx)는 다시 하지 않고 바로 실패한다" t_api_real_error_fails_fast
t_up_start_no_block() {
  local t0 t1
  fake_reset; k3s_state stopped
  t0=$(date +%s)
  run_capture k8s_run SKIP_BUILD=1 FAKE_SYSTEMCTL_BLOCK=1 FAKE_KUBECONFIG_LATE=2 K8S_API_TIMEOUT=8s ./scripts/k8s.sh up
  t1=$(date +%s)
  if ! { rc_is 0 && called "systemctl start --no-block k3s" && [ $((t1 - t0)) -lt 12 ] \
    && [ "$(kc_count "test -e /etc/rancher/k3s/k3s.yaml")" = 3 ] \
    && called_before "test -e /etc/rancher/k3s/k3s.yaml" "cat /etc/rancher/k3s/k3s.yaml"; }; then echo "걸린 시간 $((t1 - t0))초"; calls; return 1; fi
  fake_reset; k3s_state stopped
  t0=$(date +%s)
  run_capture k8s_run SKIP_BUILD=1 FAKE_SYSTEMCTL_BLOCK=1 FAKE_KUBECONFIG_LATE=999 K8S_API_TIMEOUT=2s ./scripts/k8s.sh up
  t1=$(date +%s)
  if ! { rc_is 1 && [ $((t1 - t0)) -lt 12 ] && has_text "k3s.yaml" && has_text "load average: 13.20" && has_text "K8S_API_TIMEOUT" \
    && not_called "apply -k"; }; then echo "걸린 시간 $((t1 - t0))초"; calls; return 1; fi
}
check "TASK-36#1 k3s 시작은 막히지 않고(systemctl start --no-block — Type=notify·TimeoutStartSec=0 이라 바쁜 VM 에서 끝없이 기다렸다), kubeconfig 생성·API 준비를 K8S_API_TIMEOUT 한 마감 안에서 기다린다" t_up_start_no_block
t_kcr_wait_shared_deadline() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 K8S_WAIT_TIMEOUT=10s K8S_API_RETRY_DELAY=1 FAKE_KC_TRANSIENT_ON="rollout status deployment.apps/board-backend" \
    FAKE_KC_TRANSIENT_N=2 ./scripts/k8s.sh up
  local ts
  ts="$(grep 'rollout status deployment.apps/board-backend' "$FAKE_STATE/calls.log" | sed -n 's/.*--timeout=\([0-9]*\)s.*/\1/p' | tr '\n' ' ')"
  if ! { rc_is 0 && [ "$(echo "$ts" | wc -w | tr -d ' ')" = 3 ]; }; then echo "timeouts: $ts"; calls; return 1; fi
  local a b c
  read -r a b c <<<"$ts"
  if ! { [ "$a" = 10 ] && [ "$b" -lt "$a" ] && [ "$c" -lt "$b" ] && [ "$c" -le 8 ]; }; then echo "다시 할 때 남은 시간만 넘겨야 한다: $ts"; return 1; fi
}
check "TASK-36#1 kcr 은 기다리는 명령(rollout status·wait)을 다시 할 때 처음 --timeout 마감까지 남은 시간만 넘긴다(다시 할 때마다 시간 초과가 처음부터 늘지 않게)" t_kcr_wait_shared_deadline
t_up_waits_traefik() {
  fake_reset
  run_capture k8s_run SKIP_BUILD=1 FAKE_TRAEFIK_JOB_PENDING=2 ./scripts/k8s.sh up
  if ! { rc_is 0 && [ "$(kc_count "get job helm-install-traefik")" = 3 ] \
    && called_before "apply -k $ROOT/deploy/k8s/profiles/core" "get job helm-install-traefik" \
    && called_before "get job helm-install-traefik" "-n kube-system rollout status deployment/traefik" \
    && called_before "-n kube-system rollout status deployment/traefik" "wait --for=condition=Ready pod -l svccontroller.k3s.cattle.io/svcname=traefik" \
    && has_text "Traefik" && has_text "완료:"; }; then calls; return 1; fi
}
check "TASK-36#1 TASK-36#10 make k8s-up 은 k3s 내장 Traefik(helm-install-traefik Job 완료 → traefik 롤아웃 → svclb-traefik pod Ready)을 기다린 뒤에야 완료를 알린다(바쁜 VM 에서 Traefik 이 늦게 떠 첫 스모크가 :80 연결 거부, 2026-11-30 실측)" t_up_waits_traefik
t_up_traefik_timeout() {
  local v
  for v in FAKE_TRAEFIK_JOB_PENDING=999 FAKE_SVCLB_NONE=1; do
    fake_reset
    run_capture k8s_run SKIP_BUILD=1 "$v" K8S_TRAEFIK_TIMEOUT=1s ./scripts/k8s.sh up
    if ! { rc_is 1 && has_text "Traefik" && has_text "K8S_TRAEFIK_TIMEOUT" && has_text "load average: 13.20" \
      && has_text "다른 UTM VM" && lacks_text "완료:"; }; then echo "($v)"; calls; return 1; fi
  done
}
check "TASK-36#1 TASK-36#10 Traefik 이 K8S_TRAEFIK_TIMEOUT 안에 준비되지 않으면 VM 부하(uptime)·해결을 알리고 실패한다(완료라고 하지 않는다)" t_up_traefik_timeout
check "TASK-36#10 맥 → VM 으로 K8S_TRAEFIK_TIMEOUT 도 넘긴다" grep -q 'PASS_VARS=.*K8S_TRAEFIK_TIMEOUT' scripts/k8s.sh
check "TASK-36#1 맥 → VM 으로 K8S_API_TIMEOUT 도 넘긴다" grep -q 'PASS_VARS=.*K8S_API_TIMEOUT' scripts/k8s.sh

# TASK-36 DoD: 실제 VM·리뷰·실행에서 얻은 증거가 카드 Implementation Notes 에 남았는지 본다(D6 은 README 절)
t36_card_notes() {
  local card; card="$(find backlog/tasks -maxdepth 1 -name 'task-36 -*.md' | head -n1)"
  [ -n "$card" ] || { echo "TASK-36 카드 없음"; return 1; }
  NEEDLE="$1" awk '/^## Implementation Notes/ { f = 1 } f && index($0, ENVIRON["NEEDLE"]) { ok = 1 } END { exit !ok }' "$card"  # 파이프 없이(TASK-81: SIGPIPE)
}
check "TASK-36#D1 커밋 훅 make test 녹색 기록이 노트에 있다" t36_card_notes "make test(VM) all tests passed"
check "TASK-36#D2 실 VM 전체 주기(up→smoke→profile→stop→down) 결과가 노트에 있다" t36_card_notes "[DoD #2]"
check "TASK-36#D3 맥에서 dev-db·dev-storage·e2e 실제 실행 결과가 노트에 있다" t36_card_notes "[DoD #3]"
check "TASK-36#D4 k3d·Docker 흔적 grep 결과와 남긴 사유가 노트에 있다" t36_card_notes "[DoD #4]"
check "TASK-36#D5 독립 리뷰 지적 반영 기록이 노트에 있다" t36_card_notes "독립 리뷰 서브에이전트 지적 반영"
check "TASK-36#D6 README 로컬 k8s 절이 make k8s-up·board.local 을 안내한다" sh -c 'grep -q "make k8s-up" README.md && grep -q "board.local" README.md && ! grep -q "make k3d-" README.md'


echo "k8s: $passes passed, $failures failed"
[ "$failures" -eq 0 ]

# ======== 노트 ========
# 1 check <이름> <명령...>
#   설명: 명령 출력은 실패할 때만 들여 써서 보인다. 통과한 검사는 한 줄만 남아 결과를 훑기 쉽다.
# 2 가짜 명령
#   설명: $FAKE/bin 을 PATH 맨 앞에 두어 진짜 sudo·systemctl·k3s·podman·kubectl·curl 대신 쓰고, 호출을 calls.log 에 남겨 순서와 인자를 검사한다. 진짜 VM·k3s 는 건드리지 않는다.
# 3 가짜 sudo
#   설명: 호출을 남기고 -n 을 떼어 그대로 실행한다. k3s kubeconfig 읽기(cat /etc/rancher/k3s/k3s.yaml)만 가짜 내용을 낸다.
#   그대로 실행하므로(rm -rf 포함) 인자에 진짜 k3s 데이터 경로(/var/lib/rancher)가 있으면 실행하지 않고 97 로 실패한다 — VM 안 make test 에서
#   reclaim_pvs 테스트가 root 소유 실제 PV 디렉터리를 지우려 했다(2026-11-30). 경로 글자는 테스트 파일에 진짜 경로가 없음을 검사하므로 나눠 적는다.
# 4 가짜 systemctl
#   설명: k3s 서비스 상태를 state/k3s 파일(running|stopped|없음)로 흉내 낸다. is-active·start 만 안다.
# 5 가짜 k3s
#   설명: --version → FAKE_K3S_VERSION(기본 고정 버전), ctr images ls → FAKE_CTR_HAS_IMAGE=1 이면 이미지 있음, ctr images import → stdin 을 state/imported 에 저장.
# 6 가짜 설치 스크립트
#   설명: K3S_INSTALL 대역. 설치되면 K3S_BIN(state/k3s-bin) 링크를 만들고 서비스는 멈춘 상태로 둔다. k3s-killall·k3s-uninstall 가짜는 상태를 stopped·없음으로 바꾼다(FAKE_KILLALL_FAIL=1 이면 실패), pgrep 가짜는 state/shims 가 있으면 남은 pod 가 있다고 답한다.
# 7 가짜 podman
#   설명: ps 는 라벨별로 FAKE_TC(Testcontainers)·FAKE_SONAR(board-sonar) id 를 내고 FAKE_PODMAN_PS_FAIL=1 이면 실패, save 는 가짜 tar, image exists 는 FAKE_NO_IMAGE=1 이면 실패.
# 8 가짜 kubectl
#   설명: 호출을 남긴다. get --raw /readyz → ok(FAKE_READYZ_FAILS 번은 일시 오류, FAKE_READYZ_BODY 로 다른 응답 — 횟수는 state/readyz),
#   FAKE_KC_TRANSIENT_ON 이 든 호출은 처음 FAKE_KC_TRANSIENT_N 번 일시 오류(state/kc-transient 로 센다), FAKE_KC_FATAL_ON 은 늘 진짜 오류,
#   get job helm-install-traefik → succeeded 1(FAKE_TRAEFIK_JOB_PENDING 번은 빈 값), get pods -l svccontroller…=traefik → svclb pod(FAKE_SVCLB_NONE=1 이면 없음), get job(jsonpath) → FAKE_JOB_STATUS("<ns>/<이름> <참인 조건...>", 기본 Complete), logs job/ → 가짜 로그, get -o name → backend 하나, get(-l board.dev/profile) → FAKE_ACTIVE_PROFILES, create secret --from-env-file → 내용 복사(FAKE_KUBECTL_FAIL_SECRET=1 이면 읽은 뒤 실패, FAKE_REAL_SECRET=1 이면 진짜 kubectl 의 --dry-run=client), apply -f - → stdin 저장.
# 9 가짜 curl
#   설명: 인자를 남기고 FAKE_HEALTH_BODY 를 출력해 smoke 의 UP/실패 분기를 만든다.
# 10 meminfo <MemTotal> <MemAvailable>
#   설명: K8S_MEMINFO 가 읽는 /proc/meminfo 대역을 MiB 로 쓴다. 기본은 5GB VM 실측 MemTotal 4649 · 사용 가능 3600.
# 11 k3s_state <상태>
#   설명: running·stopped 면 설치된 것(K3S_BIN 링크)으로, absent 면 설치 전으로 둔다.
# 12 k8s_run <인자...>
#   설명: 가짜 명령·경로와 VM_PROXY=0(맥에서도 VM 으로 보내지 않는다)으로 scripts/k8s.sh 를 돌린다. local-path 저장소(K3S_STORAGE_DIR)는
#   $TMP 아래 임시 디렉터리다(fake_reset 이 비운다) — reclaim_pvs 는 그 아래 pvc-* 만 지우고 밖은 거부한다. 개발자 환경의 FORCE·PROFILES·env 파일 값이 섞이지 않게 비운다.
# 13 called / not_called
#   설명: 호출 기록에 그 부분 문자열이 있는지·없는지 보고, 실패하면 전체 호출 기록을 함께 보인다.
# 14 called_before a b
#   설명: 호출 기록에서 a 가 처음 나온 줄이 b 보다 앞인지 본다. "멈춘 뒤 테스트" 같은 순서 요구를 검사한다.
# 15 예산 픽스처
#   설명: core + big 프로필과 임시 budgets.txt 로 예산 합계가 상한을 넘는 상황을 만든다. 실제 예산 파일은 건드리지 않는다.
# 16 SonarQube 충돌
#   설명: board-sonar 가 떠 있으면 메모리가 모자라 k3s 를 띄우지 않고 make sonar-down 을 안내한다(진짜 scripts/sonar.sh refuse-if-running 이 가짜 podman 을 본다). 반대 방향은 make sonar-up 의 사전 검사가 막는다.
#   관련: TASK-67
# 17 켜진 프로필 예산
#   설명: smoke 는 요청한 프로필이 아니라 클러스터에 실제로 켜진 프로필(board.dev/profile 라벨)의 합계로 예산을 검사한다.
# 18 공통 사전 검사
#   설명: 클러스터를 띄우거나 쓰는 하위 명령(up·profile·smoke)이 모두 scripts/_k8s.sh 의 k8s_preflight 하나를 부르는지 본다. 실패하면 조회 외에 아무것도 하지 않아야 한다.
# 19 kubeconfig 고정
#   설명: 사용자의 다른 kubeconfig 를 건드리지 않게 모든 kubectl 호출에 --kubeconfig(VM 안 ~/.kube/board-k3s.yaml)·--context default 가 붙어야 하고, 그 파일은 0600 이다.
# 20 임시 루트(TR)
#   설명: test.sh·test-integration.sh·e2e.sh 를 임시 루트에 복사하고 다른 단계는 기록만 하는 가짜로 바꿔 실행 순서만 본다.
# 21 FAKE_RESTART_K3S=1
#   설명: 가짜 k8s 단계가 k3s 를 다시 띄워, 시작 검사와 백엔드 테스트 사이의 TOCTOU 상황을 만든다.
# 22 백엔드 직전 재검사
#   설명: 시작할 때 멈춘 뒤 도중에 k3s 가 다시 떠도, 백엔드(Testcontainers) 직전에 한 번 더 멈춰 메모리 충돌을 막는다.
# 23 e2e 순서만 본다
#   설명: 백엔드 jar 가 없어 bootJar 뒤에 실패하지만, 그 전까지 k3s 정지가 compose·백엔드보다 먼저인지만 확인한다.
# 24 Makefile 감사
#   설명: Testcontainers 를 띄우는 gradle test·build 를 직접 부르는 make 타깃은 모두 그 앞에서 stop-if-running 을 불러야 한다.
# 25 Secret 임시 파일 금지
#   설명: 비밀값을 stdin(파이프)으로 kubectl 에 넘긴다. kubectl 이 실패해도 $TMPDIR 에 평문이 남지 않는지 빈 디렉터리로 확인한다.
# 26 진짜 kubectl 로 형식 확인
#   설명: --dry-run=client(클러스터 없이)로 env 파일 형식이 값 그대로 읽히는지 본다 — 앞뒤 공백·따옴표·특수문자. kubectl 이 있을 때만 돈다.
# 27 README initdb 안내
#   설명: initdb 를 말하는 README 목록 항목 하나 안에 POSTGRES_PASSWORD 와 make k8s-down 이 같이 있어야 한다. PVC 가 생긴 뒤에는 비밀번호를 바꿔도 DB 에 반영되지 않기 때문이다.
# 28 Job 없는 프로필
#   설명: kubectl wait 는 대상이 없으면 실패하므로 Job 이 있을 때만 기다린다. 이후 태스크의 프로필이 대기 단계에서 실패하지 않아야 한다.
# 29 Job 이 Failed
#   설명: 시간 초과(K8S_WAIT_TIMEOUT)를 기다리지 않고 바로 실패하고, kubectl logs job/<이름> 으로 원인을 보여 줘야 한다.
# 30 설치 스크립트 가짜
#   설명: curl 은 URL 에 따라 가짜 k3s 바이너리·가짜 공식 설치 스크립트(받은 INSTALL_K3S_* 값을 기록하고 유닛 파일을 만든다)·RPM 을 쓰고, sha256sum 은 파일이 있으면 통과(FAKE_SHA_BAD=1 이면 불일치), id·uname·getenforce·rpm·dnf 는 root·aarch64·Enforcing·RPM 설치를 흉내 낸다. 경로는 K3S_*_DIR 로 임시 디렉터리에 둔다.
# 31 매니페스트 렌더
#   설명: kubectl·jq·yq 가 모두 있을 때만 진짜 kubectl kustomize 로 base·프로필을 렌더하고 RENDER_OK=1 로 둔다. 도구가 없으면 경고(CI 는 REQUIRE_LINTERS=1 로 실패)하고 뒤의 렌더 기반 검사를 건너뛴다.
# 32 컨테이너 목록 추출
#   설명: 초기화 컨테이너까지 포함해 종류·이름·컨테이너·resources 를 한 줄씩 뽑는다. 한도 누락과 예산 계산이 이 목록을 쓴다.
# 33 예산 계산 방식
#   설명: 오래 도는 워크로드(Deployment·StatefulSet)의 컨테이너 한도 × replicas 와 Job 컨테이너 한도를 더한다(동시에 돌 수 있다).
#   초기화 컨테이너는 같은 pod 의 앱 컨테이너보다 크지 않게 둔다(pod 의 실효 한도 = max(초기화, 앱 합)).
# 34 오프라인 스키마 검증
#   설명: 프록시를 닿지 않는 주소로 돌려도 k8s-validate.sh 가 통과해야 한다. 스키마는 리포(deploy/k8s/schemas)에서만 읽고 네트워크를 쓰지 않는다.
