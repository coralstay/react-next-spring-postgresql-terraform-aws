#!/usr/bin/env bash
# ---
# title: k8s
# description: make k8s-* 진입점 — 맥이면 개발 VM 으로 넘기고, up·profile·smoke 는 k8s_preflight 를 먼저 지나 VM 안 k3s 설치·시작(API /readyz 가 ok 가 될 때까지 대기), podman 이미지 import, 프로필 적용(Secret·Job 대기·끈 프로필 PVC 삭제, k3s API 일시 오류는 다시)·헬스 스모크를 하고, stop·down·status·stop-if-running 은 k3s 를 멈추거나 지우거나 보여 준다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-26'
# updated_date: '2027-01-01'
# ---
# [설계 메모] 로컬 k3s 플랫폼 (TASK-36). make k8s-* 가 부른다. 클러스터를 띄우거나 쓰는 하위 명령은 모두 먼저 k8s_preflight(scripts/_k8s.sh)를
# 지난다 — 검사를 우회하는 진입점이 없다(TASK-36#8). k3s 는 개발 VM 안 systemd 서비스(deploy/rocky/k3s-install.sh, 부팅 때 켜지지 않는다)다.
# 맥에서 부르면 vm_proxy_if_mac 이 VM 사전 검사·저장소 동기화 뒤 VM 안에서 같은 make k8s-<하위 명령>을 돌린다(stop-if-running 만 예외 — _k8s.sh).
# 그 뒤 맥에서 up·status 는 맥 /etc/hosts 의 board.local 을 확인하고(scripts/_hosts.sh — 다르면 직접 칠 명령 안내), smoke 는 맥에서도 health 를 본다.
#   up               [PROFILES=core] 사전 검사 → 백엔드 이미지 podman build(SKIP_BUILD=1 이면 생략) → k3s 설치(없거나 버전이 다르면)·시작
#                    → API 준비 대기(/readyz = ok, 최대 K8S_API_TIMEOUT)
#                    → podman save | k3s ctr images import(레지스트리 컨테이너 없음, imagePullPolicy: Never) → base·Secret 적용
#                    → 프로필 적용(고르지 않은 프로필은 리소스·PVC 삭제) → Job 완료·롤아웃 대기
#                    → k3s 내장 Traefik 대기(helm-install-traefik Job → traefik 롤아웃 → svclb-traefik pod Ready, 최대 K8S_TRAEFIK_TIMEOUT)
#                    (Job 이 Failed 면 시간 초과를 기다리지 않고 kubectl logs 와 함께 바로 실패)
#   profile          PROFILES=core,... 떠 있는 k3s 에서 프로필만 바꾼다(끈 프로필은 delete -k + PVC 삭제 → 메모리·디스크 회수, TASK-36#4)
#   smoke            켜진 프로필로 사전 검사 → VM 안에서 http://127.0.0.1:<K8S_HTTP_PORT>/api/actuator/health (Host: board.local)가 UP.
#                    맥에서 부르면 이어서 맥에서 VM IP(Host: board.local)로, 맥 /etc/hosts 가 맞으면 http://board.local 로도 확인한다(TASK-36#10)
#   stop             k3s-killall(서비스·pod 정지, 데이터 유지, 메모리 회수). 다시: up
#   down             k3s-uninstall(데이터·PVC 까지 삭제) + VM 안 kubeconfig 삭제
#   status           k3s 상태·버전·켜진 프로필·pod·VM 메모리
#   stop-if-running <누가>  떠 있으면 멈추고 출력(make test·test-integration·backend-test·backend-build·e2e 시작 시, TASK-36#6)
# kubeconfig 는 VM 안 ~/.kube/board-k3s.yaml(0600)에만 둔다 — 맥으로 가져오지 않는다. kubectl 은 항상 --kubeconfig 로 부른다.
# 테스트용 환경변수: K3S_STORAGE_DIR·K3S_INSTALL·K3S_UNINSTALL·K3S_BIN·K3S_KILLALL·K8S_MEMINFO·K8S_KUBECONFIG(scripts/_k8s.sh), VM_PROXY=0.
# 환경변수: PROFILES, FORCE=1(예산 초과만 통과), SKIP_BUILD=1, K8S_WAIT_TIMEOUT(기본 300s), SMOKE_TIMEOUT(초, 기본 60),
#   K8S_API_TIMEOUT(k3s 시작 뒤 API /readyz 대기, 기본 300s), K8S_TRAEFIK_TIMEOUT(내장 Traefik 대기, 기본 300s), K8S_API_POLL(초, 기본 3), K8S_API_RETRIES·K8S_API_RETRY_DELAY(scripts/_k8s.sh kcr),
#   K8S_HTTP_PORT(기본 80 — k3s ServiceLB 가 Traefik 을 VM :80 에 연다), Secret 값: POSTGRES_DB·POSTGRES_USER·POSTGRES_PASSWORD·
#   MINIO_ROOT_USER·MINIO_ROOT_PASSWORD·JWT_SECRET·OTP_HASH_KEY(make 가 env 파일에서 읽어 넘긴다. 없으면 docker-compose 와 같은 로컬 기본값).
#   맥에서 부르면 VM 의 env 파일(/repo/.env — rsync 가 보내지도 지우지도 않는다)을 VM 안 make 가 읽는다. 맥의 .env 값은 VM 으로 가지 않는다.
#   UPLOADS_BUCKET 등 비밀이 아닌 설정은 env 파일에서 읽지 않고 ConfigMap board-backend-config(deploy/k8s/profiles/core/kustomization.yaml)에 고정이다.
set -euo pipefail

# shellcheck source=scripts/_k8s.sh
source "$(dirname "${BASH_SOURCE[0]}")/_k8s.sh"
# shellcheck source=scripts/_hosts.sh
source "$(dirname "${BASH_SOURCE[0]}")/_hosts.sh"

K8S_DIR="$K8S_ROOT/deploy/k8s"
K3S_INSTALL="${K3S_INSTALL:-$K8S_ROOT/deploy/rocky/k3s-install.sh}"
K3S_UNINSTALL="${K3S_UNINSTALL:-/usr/local/bin/k3s-uninstall.sh}"
K3S_VERSION="$(sed -n 's/^K3S_VERSION="\(.*\)"$/\1/p' "$K8S_ROOT/deploy/rocky/k3s-install.sh")"
K3S_STORAGE_DIR="${K3S_STORAGE_DIR:-/var/lib/rancher/k3s/storage}"
BACKEND_IMAGE="localhost/board-backend:dev"  # ---- 1
WAIT_TIMEOUT="${K8S_WAIT_TIMEOUT:-300s}"
API_TIMEOUT="${K8S_API_TIMEOUT:-300s}"
API_POLL="${K8S_API_POLL:-3}"
TRAEFIK_TIMEOUT="${K8S_TRAEFIK_TIMEOUT:-300s}"
HTTP_PORT="${K8S_HTTP_PORT:-80}"
PASS_VARS=(PROFILES FORCE SKIP_BUILD K8S_WAIT_TIMEOUT K8S_API_TIMEOUT K8S_TRAEFIK_TIMEOUT SMOKE_TIMEOUT K8S_HTTP_PORT)

remote_cmd() {  # ---- 2
  local v cmd="env"
  for v in "${PASS_VARS[@]}"; do
    [ -z "${!v:-}" ] || cmd+=" $v=$(vm_q "${!v}")"
  done
  printf '%s make k8s-%s' "$cmd" "$1"
}

health_up() { case "$1" in *'"status":"UP"'*) return 0 ;; esac; return 1; }

mac_smoke() {  # ---- 3
  local ip body deadline url hp=""
  ip="$(vm_ip)"; [ -n "$ip" ] || k8s_die "VM IP 를 찾지 못해 맥에서 확인하지 못했다(make vm-status)"
  [ "$HTTP_PORT" = 80 ] || hp=":$HTTP_PORT"
  url="http://$ip:$HTTP_PORT/api/actuator/health"
  deadline=$(( $(date +%s) + ${SMOKE_TIMEOUT:-60} ))
  while :; do
    body="$(curl -sS --max-time 5 -H "Host: $BOARD_HOST" "$url" 2>&1 || true)"
    health_up "$body" && break
    [ "$(date +%s)" -lt "$deadline" ] || k8s_die "맥에서 $url (Host: $BOARD_HOST)가 UP 이 아니다: ${body:-(응답 없음)} — VM 안 스모크는 됐으니 VM :$HTTP_PORT 가 맥에서 닿는지(방화벽·ServiceLB) 본다"
    sleep 2
  done
  k8s_log "맥에서 UP: $url (Host: $BOARD_HOST — 포트 포워딩 없이 VM IP 로)"
  if [ "$(hosts_board_ip)" = "$ip" ]; then
    body="$(curl -sS --max-time 5 "http://$BOARD_HOST$hp/api/actuator/health" 2>&1 || true)"
    health_up "$body" || k8s_die "맥에서 http://$BOARD_HOST$hp/api/actuator/health 가 UP 이 아니다: ${body:-(응답 없음)} — DNS 캐시: sudo dscacheutil -flushcache"
    k8s_log "맥에서 UP: http://$BOARD_HOST$hp/api/actuator/health (맥 브라우저로 같은 주소)"
  else
    hosts_check "$ip" || true
  fi
}

if vm_on_mac; then
  case "${1:-}" in
    up | profile | smoke | stop | down | status)
      ( vm_proxy_if_mac "$(remote_cmd "$1")" ) || exit $?
      case "$1" in
        smoke) mac_smoke ;;
        up | status) hosts_check "$(vm_ip)" || true ;;
      esac
      exit 0 ;;
  esac
fi

require_tools() {
  local t
  for t in "$@"; do command -v "$t" >/dev/null 2>&1 || k8s_die "$t 가 없다(개발 VM 이면 deploy/rocky/install.sh --profile dev 가 설치한다)"; done
}

selected_profiles() { k8s_parse_profiles "${PROFILES:-${1:-}}"; }

build_image() {
  if [ "${SKIP_BUILD:-0}" = 1 ]; then k8s_log "SKIP_BUILD=1 — 이미지 빌드 생략"; return 0; fi
  k8s_log "백엔드 이미지 빌드 ($BACKEND_IMAGE, podman, VM 아키텍처 arm64)"
  CONTAINERS_REGISTRIES_CONF="$K8S_DIR/podman-registries.conf" podman build -t "$BACKEND_IMAGE" "$K8S_ROOT/backend"  # ---- 4
}

installed_version() { "$K3S_BIN" --version 2>/dev/null | awk 'NR == 1 { print $3 }'; }

wait_ready() {  # ---- 5
  local deadline out
  deadline=$(( $(date +%s) + $(timeout_seconds "$API_TIMEOUT") ))
  k8s_log "k3s API 준비 대기(kubeconfig → /readyz = ok, 최대 $API_TIMEOUT)"
  until sudo -n test -e /etc/rancher/k3s/k3s.yaml; do
    [ "$(date +%s)" -lt "$deadline" ] \
      || k8s_api_die "k3s 가 $API_TIMEOUT 안에 /etc/rancher/k3s/k3s.yaml 을 만들지 않았다(VM 안에서 systemctl status k3s·journalctl -u k3s -n 50 을 본다)" "(kubeconfig 없음)"
    sleep "$API_POLL"
  done
  k8s_write_kubeconfig
  while :; do
    out="$(kc --request-timeout=10s get --raw /readyz 2>&1 || true)"
    [ "$out" = ok ] && break
    [ "$(date +%s)" -lt "$deadline" ] \
      || k8s_api_die "/readyz 가 $API_TIMEOUT 안에 ok 가 되지 않았다(VM 안에서 journalctl -u k3s -n 50 을 본다)" "$(printf '%s' "$out" | tail -n 2 | tr '\n' ' ')"
    sleep "$API_POLL"
  done
  kcr wait --for=condition=Ready node --all --timeout="$WAIT_TIMEOUT" >/dev/null
}

ensure_k3s() {
  if [ "$(k8s_state)" = absent ] || [ "$(installed_version)" != "$K3S_VERSION" ]; then
    k8s_log "k3s $K3S_VERSION 설치(deploy/rocky/k3s-install.sh — 부팅 때 켜지지 않는다)"
    sudo -n "$K3S_INSTALL"
  fi
  if [ "$(k8s_state)" != running ]; then
    k8s_log "k3s 시작(systemctl start --no-block k3s)"
    sudo -n systemctl start --no-block k3s
  fi
  wait_ready
}

import_image() {  # ---- 6
  if [ "${SKIP_BUILD:-0}" = 1 ] && grep -q . <<<"$(sudo -n "$K3S_BIN" ctr -n k8s.io images ls -q "name==$BACKEND_IMAGE" 2>/dev/null)"; then
    return 0
  fi
  podman image exists "$BACKEND_IMAGE" || k8s_die "podman 이미지 $BACKEND_IMAGE 가 없다 — SKIP_BUILD 없이 make k8s-up"
  k8s_log "이미지를 k3s(containerd)에 넣는다: podman save $BACKEND_IMAGE | k3s ctr images import"
  podman save "$BACKEND_IMAGE" | sudo -n "$K3S_BIN" ctr -n k8s.io images import - >/dev/null
}

apply_secret() {  # ---- 7
  local db="${POSTGRES_DB:-board}" user="${POSTGRES_USER:-board}" pass="${POSTGRES_PASSWORD:-board}"
  local mu="${MINIO_ROOT_USER:-minioadmin}" mp="${MINIO_ROOT_PASSWORD:-minioadmin}"
  local lines=(
    "POSTGRES_DB=$db"
    "POSTGRES_USER=$user"
    "POSTGRES_PASSWORD=$pass"
    "DB_URL=jdbc:postgresql://board-postgres:5432/$db"
    "DB_USERNAME=$user"
    "DB_PASSWORD=$pass"
    "MINIO_ROOT_USER=$mu"
    "MINIO_ROOT_PASSWORD=$mp"
    "UPLOADS_ACCESS_KEY=$mu"
    "UPLOADS_SECRET_KEY=$mp"
  )
  [ -z "${JWT_SECRET:-}" ] || lines+=("JWT_SECRET=$JWT_SECRET")  # ---- 8
  [ -z "${OTP_HASH_KEY:-}" ] || lines+=("OTP_HASH_KEY=$OTP_HASH_KEY")
  local l
  for l in "${lines[@]}"; do
    case "$l" in *$'\n'* | *$'\r'*) k8s_die "Secret 값에 줄바꿈이 있다: ${l%%=*} — env 파일의 값을 한 줄로 고친다(값은 출력하지 않는다)" ;; esac
  done
  local yaml
  yaml="$(printf '%s\n' "${lines[@]}" | kc -n board create secret generic board-env --from-env-file=/dev/stdin --dry-run=client -o yaml)"
  printf '%s\n' "$yaml" | kcr --stdin apply -f - >/dev/null
}

profile_namespace() { awk '$1 == "namespace:" { print $2; exit }' "$K8S_PROFILES_DIR/$1/kustomization.yaml" 2>/dev/null || true; }

timeout_seconds() {  # ---- 9
  case "$1" in
    *m) echo $(( ${1%m} * 60 )) ;;
    *s) echo "${1%s}" ;;
    *) echo "$1" ;;
  esac
}

show_job_logs() {  # ---- 10
  local j
  for j in "$@"; do
    echo "--- kubectl -n ${j%%/*} logs job/${j#*/} (마지막 50줄)" >&2
    kc -n "${j%%/*}" logs "job/${j#*/}" --all-containers --tail=50 >&2 || true
  done
}

wait_jobs() {  # ---- 11
  local p="$1" deadline out name conds failed pending
  deadline=$(( $(date +%s) + $(timeout_seconds "$WAIT_TIMEOUT") ))
  while :; do
    out="$(kcr get job -A -l "board.dev/profile=$p" \
      -o jsonpath='{range .items[*]}{.metadata.namespace}/{.metadata.name}{" "}{range .status.conditions[?(@.status=="True")]}{.type}{" "}{end}{"\n"}{end}')"
    failed=(); pending=()
    while read -r name conds; do
      [ -n "$name" ] || continue
      case " $conds " in
        *" Failed "*) failed+=("$name") ;;
        *" Complete "*) ;;
        *) pending+=("$name") ;;
      esac
    done <<<"$out"
    if [ "${#failed[@]}" -gt 0 ]; then
      show_job_logs "${failed[@]}"
      k8s_die "Job 실패: ${failed[*]} (프로필 $p) — 위 로그를 본다. 고친 뒤 다시: make k8s-up (Job 은 지우고 새로 돈다)"
    fi
    [ "${#pending[@]}" -gt 0 ] || return 0
    if [ "$(date +%s)" -ge "$deadline" ]; then
      show_job_logs "${pending[@]}"
      k8s_die "Job 이 $WAIT_TIMEOUT 안에 끝나지 않았다: ${pending[*]} (프로필 $p) — 위 로그를 본다. 더 기다리려면 K8S_WAIT_TIMEOUT=600s"
    fi
    sleep 2
  done
}

reclaim_pvs() {  # ---- 12
  local pv path paths=()
  for pv in "$@"; do
    path="$(kcr get pv "$pv" -o jsonpath='{.spec.local.path}{.spec.hostPath.path}' 2>/dev/null || true)"
    [ -n "$path" ] || continue
    case "$path" in
      "$K3S_STORAGE_DIR"/pvc-*) case "$path" in */../* | */..) k8s_die "PV $pv 의 경로가 이상하다: $path" ;; esac; paths+=("$path") ;;
      *) k8s_die "PV $pv 의 경로($path)가 local-path 저장소($K3S_STORAGE_DIR) 밖이다 — 지우지 않는다" ;;
    esac
  done
  kcr delete pv "$@" --ignore-not-found --wait=false >/dev/null
  for path in "${paths[@]}"; do sudo -n rm -rf -- "$path"; done
  [ "${#paths[@]}" = 0 ] || k8s_log "PV 데이터 ${#paths[@]}개를 지웠다(local-path 저장소, 디스크 회수)"
}

apply_profiles() {  # ---- 13
  local selected=" $* " p ns pvs pv_names=()
  for p in $(k8s_known_profiles); do
    [ -d "$K8S_PROFILES_DIR/$p" ] || k8s_die "프로필 디렉터리가 없다: $K8S_PROFILES_DIR/$p"
  done
  for p in $(k8s_known_profiles); do
    case "$selected" in *" $p "*) continue ;; esac
    k8s_log "프로필 $p 끄기 — 리소스·PVC 삭제(메모리·디스크 회수, 데이터도 지워진다)"
    pvs="$(kcr get pvc -A -l "board.dev/profile=$p" -o jsonpath='{range .items[*]}{.spec.volumeName}{"\n"}{end}' | awk 'NF')"
    kcr delete -k "$K8S_PROFILES_DIR/$p" --ignore-not-found --wait=true
    kcr delete pvc -A -l "board.dev/profile=$p" --ignore-not-found --wait=true  # ---- 14
    [ -z "$pvs" ] || { mapfile -t pv_names <<<"$pvs"; reclaim_pvs "${pv_names[@]}"; }
  done
  kcr apply -k "$K8S_DIR/base" >/dev/null
  case "$selected" in *" core "*) apply_secret ;; esac
  for p in "$@"; do
    k8s_log "프로필 $p 켜기"
    kcr delete job -A -l "board.dev/profile=$p,board.dev/rerun=true" --ignore-not-found --wait=true  # ---- 15
    kcr apply -k "$K8S_PROFILES_DIR/$p"
  done
  for p in "$@"; do
    ns="$(profile_namespace "$p")"
    k8s_log "프로필 $p: Job 완료·롤아웃 대기(최대 $WAIT_TIMEOUT)"
    wait_jobs "$p"
    local w ws_out ws=()
    ws_out="$(kcr -n "${ns:-default}" get deployment,statefulset -l "board.dev/profile=$p" -o name)"
    [ -z "$ws_out" ] || mapfile -t ws <<<"$ws_out"
    for w in "${ws[@]}"; do
      kcr -n "${ns:-default}" rollout status "$w" --timeout="$WAIT_TIMEOUT"
    done
  done
}

mem_line() { awk '/^MemTotal:/ { t = $2 } /^MemAvailable:/ { a = $2 } END { printf "VM 메모리 %d MiB · 사용 가능 %d MiB", t / 1024, a / 1024 }' "$K8S_MEMINFO" 2>/dev/null || true; }

cmd_up() {
  require_tools kubectl podman sudo
  local profiles before prof_list=()
  profiles="$(selected_profiles core)"
  read -ra prof_list <<<"$profiles"
  k8s_preflight "${prof_list[@]}"
  build_image
  before="$(k8s_state)"
  ensure_k3s
  import_image
  apply_profiles "${prof_list[@]}"
  if [ "$before" != absent ] && [ "${SKIP_BUILD:-0}" != 1 ]; then  # ---- 16
    case " $profiles " in *" core "*)
      kcr -n board rollout restart deployment/board-backend >/dev/null
      kcr -n board rollout status deployment/board-backend --timeout="$WAIT_TIMEOUT" ;;
    esac
  fi
  wait_traefik
  k8s_log "완료: 프로필 [$profiles] ($(mem_line)). 확인: make k8s-smoke"
}

wait_traefik() {  # ---- 17
  local deadline job pods rem sel="svccontroller.k3s.cattle.io/svcname=traefik"
  local why="Traefik(k3s 내장 인그레스)이 $TRAEFIK_TIMEOUT 안에 준비되지 않았다 — 더 기다리려면 K8S_TRAEFIK_TIMEOUT=600s"
  deadline=$(( $(date +%s) + $(timeout_seconds "$TRAEFIK_TIMEOUT") ))
  k8s_log "Traefik 대기(helm-install-traefik Job → traefik 롤아웃 → svclb-traefik pod Ready, 최대 $TRAEFIK_TIMEOUT)"
  while :; do
    job="$(kcr -n kube-system get job helm-install-traefik -o 'jsonpath={.status.succeeded}' 2>/dev/null || true)"
    pods=""
    [ "$job" = 1 ] && pods="$(kcr -n kube-system get pods -l "$sel" -o name 2>/dev/null || true)"
    [ -n "$pods" ] && break
    [ "$(date +%s)" -lt "$deadline" ] \
      || k8s_api_die "$why" "helm-install-traefik succeeded=${job:-0}, svclb-traefik pod ${pods:-없음} (kubectl -n kube-system get pods)"
    sleep "$API_POLL"
  done
  rem=$(( deadline - $(date +%s) )); [ "$rem" -ge 1 ] || rem=1
  kcr -n kube-system rollout status deployment/traefik --timeout="${rem}s" >/dev/null || k8s_api_die "$why" "traefik 롤아웃이 끝나지 않았다"
  rem=$(( deadline - $(date +%s) )); [ "$rem" -ge 1 ] || rem=1
  kcr -n kube-system wait --for=condition=Ready pod -l "$sel" --timeout="${rem}s" >/dev/null || k8s_api_die "$why" "svclb-traefik pod 가 Ready 가 아니다(VM :$HTTP_PORT 이 열리지 않는다)"
}

cmd_profile() {
  require_tools kubectl
  local profiles prof_list=()
  profiles="$(selected_profiles)"
  read -ra prof_list <<<"$profiles"
  [ -n "$profiles" ] || k8s_die "PROFILES= 가 비었다. 예: make k8s-profile PROFILES=core (전부 끄려면 make k8s-stop)"
  [ "$(k8s_state)" = running ] || k8s_die "k3s 가 떠 있지 않다. 먼저 make k8s-up"
  k8s_preflight "${prof_list[@]}"
  apply_profiles "${prof_list[@]}"
  k8s_log "완료: 프로필 [$profiles] ($(mem_line))"
}

cmd_smoke() {
  require_tools kubectl curl
  [ "$(k8s_state)" = running ] || k8s_die "k3s 가 떠 있지 않다. 먼저 make k8s-up"
  local profiles prof_list=()
  profiles="$(k8s_active_profiles)"
  read -ra prof_list <<<"$profiles"
  k8s_preflight "${prof_list[@]}"
  local url="http://127.0.0.1:$HTTP_PORT/api/actuator/health" body="" deadline
  deadline=$(( $(date +%s) + ${SMOKE_TIMEOUT:-60} ))
  k8s_log "스모크: $url (Host: $BOARD_HOST — k3s ServiceLB → Traefik 인그레스 → board-backend)"
  while :; do
    body="$(curl -sS --max-time 5 -H "Host: $BOARD_HOST" "$url" 2>&1 || true)"
    case "$body" in *'"status":"UP"'*) k8s_log "UP: $body ($(mem_line))"; return 0 ;; esac
    [ "$(date +%s)" -lt "$deadline" ] || break
    sleep 2
  done
  k8s_die "health 가 UP 이 아니다: ${body:-(응답 없음)}"
}

cmd_stop() {
  if [ "$(k8s_state)" = absent ]; then k8s_log "k3s 가 설치돼 있지 않다 — 할 일 없음"; return 0; fi
  k8s_stop || k8s_die "k3s 를 멈추지 못했다(sudo -n $K3S_KILLALL)"
  k8s_log "멈췄다(k3s-killall — 데이터 유지, 메모리 회수: $(mem_line)). 다시: make k8s-up"
}

cmd_down() {
  if [ "$(k8s_state)" = absent ]; then k8s_log "k3s 가 설치돼 있지 않다 — 할 일 없음"; rm -f "$K8S_KUBECONFIG"; return 0; fi
  sudo -n "$K3S_UNINSTALL" >/dev/null || k8s_die "k3s 를 지우지 못했다(sudo -n $K3S_UNINSTALL)"
  rm -f "$K8S_KUBECONFIG"
  k8s_log "지웠다(k3s-uninstall — 데이터·PVC 까지, $(mem_line)). 다시: make k8s-up(받은 파일은 캐시에서 다시 설치)"
}

cmd_status() {
  local st; st="$(k8s_state)"
  echo "k3s: $st$( [ "$st" = absent ] || printf ' (%s)' "$(installed_version)")"
  mem_line; echo
  [ "$st" = running ] || return 0
  echo "켜진 프로필: $(k8s_active_profiles)"
  kc get pods -A -o wide
}

case "${1:-}" in
  up) cmd_up ;;
  profile) cmd_profile ;;
  smoke) cmd_smoke ;;
  stop) cmd_stop ;;
  down) cmd_down ;;
  status) cmd_status ;;
  stop-if-running) k8s_stop_if_running "${2:-}" ;;
  *) echo "사용: $0 up|profile|smoke|stop|down|status|stop-if-running <누가>" >&2; exit 2 ;;
esac

# ======== 노트 ========
# 1 이미지 이름
#   설명: podman 이 붙이는 localhost/ 접두사 그대로다. podman save → k3s ctr images import 로 containerd(k8s.io 네임스페이스)에 같은 이름으로
#   들어가고, 매니페스트는 imagePullPolicy: Never 라 레지스트리를 찾지 않는다(레지스트리 컨테이너 없음 — 메모리·포트 절약).
# 2 맥 → VM 으로 넘길 명령
#   설명: VM 안에서 같은 make k8s-<하위 명령>을 돌린다(VM 의 env 파일을 읽게). 비밀이 아닌 PASS_VARS 만 명령줄로 넘긴다 — 비밀값을
#   ssh 명령줄(ps)에 싣지 않는다.
# 3 mac_smoke
#   설명: 맥 브라우저가 가는 길(맥 → VM IP:80 → ServiceLB → Traefik)을 맥에서 직접 확인한다. 이름 풀이와 상관없이 먼저 VM IP + Host 헤더로 보고,
#   맥 /etc/hosts 의 board.local 이 VM IP 와 같을 때만 이름으로도 본다(아니면 고칠 명령을 안내하고 실패하지 않는다 — hosts 는 사람 몫).
# 4 짧은 이름 이미지
#   설명: backend/Dockerfile 의 FROM eclipse-temurin 은 짧은 이름이다. VM 의 기본 registries.conf 는 검색 레지스트리가 여럿이라 ssh(터미널 없음)에서
#   podman 이 고르지 못하고 실패했다(2026-11-29 실측) — deploy/k8s/podman-registries.conf 로 docker.io 하나만 검색하게 한다.
# 5 wait_ready
#   설명: k3s 유닛은 Type=notify·TimeoutStartSec=0 이라 systemctl start 가 준비될 때까지(바쁜 VM 에서는 끝없이) 막힌다 — 그래서 시작은
#   --no-block 으로 맡기고, 한 마감(K8S_API_TIMEOUT) 안에서 k3s 가 /etc/rancher/k3s/k3s.yaml 을 쓸 때까지 → kubeconfig 복사 → /readyz 를 기다린다.
#   서비스를 시작해도 API 서버는 수 초 뒤에 응답한다. /readyz 의 응답이 ok 일 때까지 K8S_API_POLL(기본 3)초 간격으로, 매번 10초 요청 제한
#   (--request-timeout)으로 묻고, K8S_API_TIMEOUT(기본 300s) 안에 안 되면 VM 부하와 해결을 알리고 실패한다(k8s_api_die). 그 뒤 노드 Ready.
#   바쁜 VM 에서는 systemctl start 직후 바로 apply 하면 TLS handshake timeout 으로 실패했다(2026-11-30 실측) — 그래서 이 뒤의 up·profile·smoke 의
#   kubectl 은 kcr(scripts/_k8s.sh)로 일시 오류를 다시 한다.
# 6 import_image
#   설명: SKIP_BUILD=1 이고 k3s 에 이미 이미지가 있으면 넣지 않는다. 빌드했으면 항상 넣는다(같은 태그를 새 이미지로 바꾼다).
#   make k8s-down 뒤에는 containerd 가 비므로 SKIP_BUILD=1 이어도 podman 의 이미지를 다시 넣는다.
# 7 Secret board-env
#   설명: env 파일(환경변수) 값으로 만들고 리포에도 디스크에도 남기지 않는다 — 임시 파일 없이 파이프(stdin)로
#   kubectl 에 넘긴다(중간에 실패해도 $TMPDIR 에 평문이 남지 않는다). printf 는 셸 내장이라 값이 프로세스 인자(ps)에 보이지 않는다.
#   kubectl 의 env 파일 형식은 한 줄에 KEY=값이고 값은 그대로(따옴표·공백·특수문자 포함) 쓴다 — 줄바꿈만 넣을 수 없으므로 거부한다.
#   값은 출력하지 않는다(오류에도 키 이름만).
# 8 선택 비밀값
#   설명: JWT_SECRET·OTP_HASH_KEY 가 비어 있으면 Secret 에 넣지 않는다. 앱이 로컬 개발 기본값을 쓴다(PUBLIC_BASE_URL 이 http 라 운영 모드가 아니다).
# 9 timeout_seconds
#   설명: K8S_WAIT_TIMEOUT 의 "300s"·"5m"·"300" 형식을 초로 바꿔 대기 마감 시각을 계산한다.
# 10 show_job_logs <ns>/<이름>...
#   설명: 실패하거나 시간 초과된 Job 의 마지막 50줄 로그를 표준 오류로 보여 준다. 원인을 보려고 kubectl 을 따로 칠 필요가 없다.
# 11 wait_jobs
#   설명: 프로필의 Job 이 모두 Complete 가 될 때까지 기다린다. 하나라도 Failed(backoffLimit 소진)면 시간 초과를 기다리지 않고 바로 로그와 함께
#   실패한다(kubectl wait 는 complete 와 failed 를 같이 기다리지 못한다). Job 이 없는 프로필은 바로 통과한다.
# 12 reclaim_pvs <PV...>
#   설명: local-path 의 삭제 도우미 pod 는 SELinux MCS 범주가 달라 DB pod 가 쓴 PV 디렉터리를 지우지 못하고 계속 실패한다(2026-11-29 실측:
#   Released PV 가 남고 디스크가 돌아오지 않는다). PVC 를 지운 뒤 PV 객체를 지우고, 그 디렉터리를 VM 의 root 로 지운다 — 경로가
#   local-path 저장소(K3S_STORAGE_DIR) 아래 pvc-* 일 때만(아니면 아무것도 지우지 않고 실패).
# 13 apply_profiles
#   설명: 고른 프로필은 적용하고 예산 파일의 나머지 프로필은 지운다. 지우기를 먼저 해서 메모리를 먼저 돌려받는다. core 를 고르면 Secret 도 만든다.
# 14 끈 프로필의 PVC
#   설명: StatefulSet 을 지워도 PVC 는 남는다. 끈 프로필은 PVC 도 지운다(유저 결정 2026-10-24) — local-path 의 PV 는 Delete 정책이라 VM 디스크도
#   돌아온다. PVC 는 kustomize labels(volumeClaimTemplates 포함)로 board.dev/profile 라벨이 붙어 있다.
# 15 재실행 Job 지우기
#   설명: Job 의 pod 템플릿은 바꿀 수 없다. board.dev/rerun=true 인 Job(마이그레이션 등)은 지우고 새로 만들어 매번 새 이미지로 다시 돈다.
# 16 백엔드 재시작
#   설명: k3s 가 이미 있었고 이미지를 새로 빌드했으면 board-backend 를 rollout restart 한다. 태그가 :dev 그대로라 새 pod 가 새로 넣은 이미지를 쓰게 한다.
# 17 wait_traefik
#   설명: k3s 는 Traefik 을 내장 helm 차트로 깐다(kube-system 의 helm-install-traefik Job). 바쁜 VM 에서는 그 Job 이 여러 번 다시 돌아
#   k8s-up 이 끝난 뒤에야 Traefik 이 떴고, 바로 이은 make k8s-smoke 가 :80 연결 거부로 실패했다(2026-11-30 실측, 부하 19.9). 그래서 완료라고
#   하기 전에 Job 완료(succeeded=1) → traefik Deployment 롤아웃 → ServiceLB 의 svclb-traefik pod(VM :80 을 연다) Ready 를 K8S_TRAEFIK_TIMEOUT
#   (기본 300s) 한 마감 안에서 차례로 기다린다. 안 되면 k8s_api_die 로 VM 부하와 해결을 알리고 실패한다.
#   관련: TASK-36#1, TASK-36#10
