#!/usr/bin/env bash
# ---
# title: _k8s
# description: 로컬 k3s(개발 VM 안) 플랫폼 공통 함수 — 클러스터를 쓰기 전 사전 검사(VM 메모리 vm-min·사용 가능 메모리, Testcontainers·SonarQube 동시 실행, 모르는 프로필, 예산 초과면 이유와 해결을 모두 알리고 실패, FORCE=1 은 예산만 통과), 테스트 전 떠 있는 k3s 자동 정지, kc 래퍼·k3s API 일시 오류 재시도(kcr — 끝내 안 되면 VM 부하와 해결을 알리고 실패)
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-26'
# updated_date: '2026-11-30'
# ---
# [설계 메모] 로컬 k3s 플랫폼 공통 함수 (TASK-36). source 해서 쓴다(scripts/k8s.sh). 옛 scripts/_k3d.sh 의 사전 검사·자동 정지를
# 개발 VM 안 k3s(systemd 서비스, deploy/rocky/k3s-install.sh) 기준으로 옮겼다.
# 5GB VM 에서 k3s 와 테스트(Testcontainers)·SonarQube 를 같이 띄우지 않고, 메모리·프로필 예산을 넘겨 조용히 뜨지 않게 사람의 기억이
# 아니라 이 함수들이 절차를 강제한다(doc-4 메모리 운영).
#   k8s_preflight <프로필...>   클러스터를 띄우거나 쓰는 모든 진입점(up·profile·smoke)이 먼저 부른다(TASK-36#7·#8):
#                               VM 메모리(MemTotal) ≥ vm-min, 사용 가능 메모리(MemAvailable) ≥ k3s 서버(꺼져 있을 때) + 새로 켤 프로필 예산,
#                               Testcontainers 컨테이너 없음, SonarQube 꺼짐(scripts/sonar.sh refuse-if-running), 예산 합계 ≤ limit(FORCE=1 만 통과)
#   k8s_stop_if_running <누가>  k3s 가 떠 있으면(서비스 또는 남은 pod) k3s-killall 로 멈추고 출력한다(make test·test-integration·
#                               backend-test·backend-build·e2e 시작 시, TASK-36#6). k3s 가 없으면(CI) 할 일이 없다.
#                               맥에서 직접 부르면(./scripts/k8s.sh stop-if-running) VM 이 켜져 있을 때만 신원 확인 뒤 ssh 로 VM 안에서 같은 일을 한다
#   k8s_write_kubeconfig      VM 안 k3s kubeconfig 를 ~/.kube/board-k3s.yaml(0600)로 복사
#   kc <인자...>                kubectl --kubeconfig ~/.kube/board-k3s.yaml --context default — 사용자의 다른 kubeconfig 를 건드리지 않는다
#   kcr [--stdin] <인자...>     kc 와 같되 k3s API 일시 오류(TLS handshake timeout·6443 연결 거부·Unable to connect·i/o timeout)면 간격을
#                               늘려 다시 한다(K8S_API_RETRIES·K8S_API_RETRY_DELAY). 다른 오류(매니페스트 검증·4xx)는 바로 실패. 끝내 안 되면
#                               k8s_api_die 가 VM 부하(uptime)와 해결(한가할 때 다시·다른 UTM VM 멈추기·K8S_API_TIMEOUT)을 알리고 실패
# 예산·상한은 deploy/k8s/budgets.txt 하나에서 읽는다(B1). 테스트는 K8S_BUDGETS_FILE·K8S_PROFILES_DIR·K8S_MEMINFO·K3S_BIN 등으로 바꾼다.
# 맥에서는 k8s_preflight 가 먼저 Rocky 개발 VM 사전 검사(scripts/_vm.sh vm_preflight — VM 이 꺼져 있으면 켜지 않고 실패)를 지난다
# (scripts/k8s.sh 는 맥이면 vm_proxy_if_mac 으로 VM 안에서 돈다 — 그때 VM 안에서는 vm_preflight 가 할 일이 없다).

# shellcheck source=scripts/_vm.sh
source "$(dirname "${BASH_SOURCE[0]}")/_vm.sh"

K8S_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
K8S_BUDGETS_FILE="${K8S_BUDGETS_FILE:-$K8S_ROOT/deploy/k8s/budgets.txt}"
K8S_PROFILES_DIR="${K8S_PROFILES_DIR:-$K8S_ROOT/deploy/k8s/profiles}"
K8S_KUBECONFIG="${K8S_KUBECONFIG:-$HOME/.kube/board-k3s.yaml}"
K8S_MEMINFO="${K8S_MEMINFO:-/proc/meminfo}"
K3S_BIN="${K3S_BIN:-/usr/local/bin/k3s}"
K3S_KILLALL="${K3S_KILLALL:-/usr/local/bin/k3s-killall.sh}"
K3S_SHIM_PATTERN="rancher/k3s/data/.*[c]ontainerd-shim"  # ---- 1

k8s_log() { echo "==> $*" >&2; }
k8s_die() { echo "ERROR: $*" >&2; exit 1; }
kc() { kubectl --kubeconfig "$K8S_KUBECONFIG" --context default "$@"; }

k8s_budget() { awk -v k="$1" '$1 == k { print $2; exit }' "$K8S_BUDGETS_FILE"; }  # ---- 2
k8s_profile_budget() { awk -v p="$1" '$1 == "profile" && $2 == p { print $3; exit }' "$K8S_BUDGETS_FILE"; }
k8s_known_profiles() { awk '$1 == "profile" { print $2 }' "$K8S_BUDGETS_FILE"; }
k8s_parse_profiles() { printf '%s\n' "$*" | tr ',' ' ' | tr -s ' ' '\n' | awk 'NF && !seen[$0]++' | tr '\n' ' ' | sed 's/ $//'; }  # ---- 3

k8s_state() {  # ---- 4
  [[ -x "$K3S_BIN" ]] || { echo absent; return 0; }
  if systemctl is-active --quiet k3s 2>/dev/null; then echo running; else echo stopped; fi
}

k8s_leftover_pods() { pgrep -f "$K3S_SHIM_PATTERN" >/dev/null 2>&1; }  # ---- 5

k8s_write_kubeconfig() {
  local d; d="$(dirname "$K8S_KUBECONFIG")"
  mkdir -p "$d"; chmod 700 "$d"
  # shellcheck disable=SC2024 # 의도: root 만 읽는 파일을 sudo 로 읽어 사용자 소유 파일에 쓴다
  if ! (umask 077; sudo -n cat /etc/rancher/k3s/k3s.yaml >"$K8S_KUBECONFIG.tmp"); then
    rm -f "$K8S_KUBECONFIG.tmp"; k8s_die "k3s kubeconfig(/etc/rancher/k3s/k3s.yaml)를 읽지 못했다"
  fi
  mv "$K8S_KUBECONFIG.tmp" "$K8S_KUBECONFIG"
}

k8s_active_profiles() {  # ---- 6
  [[ "$(k8s_state)" = running ]] || return 0
  [[ -f "$K8S_KUBECONFIG" ]] || k8s_write_kubeconfig
  kcr get deployment,statefulset,job -A -l board.dev/profile \
    -o 'jsonpath={range .items[*]}{.metadata.labels.board\.dev/profile}{"\n"}{end}' | awk 'NF && !seen[$0]++' | tr '\n' ' ' | sed 's/ $//'
}

k8s_meminfo_mib() { awk -v k="$1:" '$1 == k { printf "%d", $2 / 1024; exit }' "$K8S_MEMINFO" 2>/dev/null; }

k8s_preflight() {
  local profiles=("$@") reasons=() total avail min limit overhead tc_ids tc_count p b sum=0 detail="" unknown=() active need=0 need_detail=""
  vm_preflight || return 1
  [[ -f "$K8S_BUDGETS_FILE" ]] || k8s_die "예산 파일이 없다: $K8S_BUDGETS_FILE"
  min="$(k8s_budget vm-min)"; limit="$(k8s_budget limit)"; overhead="$(k8s_budget k3s-server)"
  [[ -n "$min" ]] && [[ -n "$limit" ]] && [[ -n "$overhead" ]] || k8s_die "예산 파일에 vm-min·limit·k3s-server 가 없다: $K8S_BUDGETS_FILE"

  total="$(k8s_meminfo_mib MemTotal)"; avail="$(k8s_meminfo_mib MemAvailable)"  # ---- 7
  if ! [[ "$total" =~ ^[0-9]+$ ]] || ! [[ "$avail" =~ ^[0-9]+$ ]]; then
    reasons+=("VM 메모리를 읽지 못했다($K8S_MEMINFO) — 메모리를 모른 채 띄우지 않는다.
     해결: 개발 VM 안에서 실행한다(맥이면 make k8s-* 가 VM 으로 보낸다)")
  else
    if [[ "$total" -lt "$min" ]]; then
      reasons+=("VM 메모리 ${total}MiB < ${min}MiB(vm-min) — VM 이 5GB 로 만들어지지 않았다(k3s 서버 + 프로필이 들어가지 않는다).
     해결: make vm-stop 뒤 UTM 에서 메모리를 5120MiB 로 고치거나 VM 을 다시 만든다(README 로컬 개발 환경)")
    fi
    active=" $(k8s_active_profiles) "
    [[ "$(k8s_state)" = running ]] || { need=$overhead; need_detail="k3s 서버 $overhead"; }
    for p in "${profiles[@]}"; do
      case "$active" in *" $p "*) continue ;; esac
      b="$(k8s_profile_budget "$p")"; [[ -n "$b" ]] || continue
      need=$((need + b)); need_detail+="${need_detail:+ + }$p $b"
    done
    if [[ "$avail" -lt "$need" ]]; then
      reasons+=("VM 사용 가능 메모리(MemAvailable) ${avail}MiB < 필요 ${need}MiB(${need_detail}) — 띄우면 OOM 으로 죽거나 VM 이 스왑 없이 멈춘다.
     해결: VM 안의 다른 것을 내린다 — 남은 gradle 데몬(cd backend && ./gradlew --stop), 컨테이너(podman ps), 그래도 모자라면 make vm-stop → make vm-start")
    fi
  fi

  if ! tc_ids="$(podman ps -q --filter label=org.testcontainers=true 2>/dev/null)"; then  # ---- 8
    reasons+=("컨테이너 목록(podman ps)을 확인하지 못했다 — Testcontainers 가 떠 있는지 모른 채 띄우지 않는다.
     해결: podman ps 오류를 고친다(Podman 사용자 소켓: systemctl --user status podman.socket)")
  else
    tc_count="$(printf '%s\n' "$tc_ids" | awk 'NF' | wc -l | tr -d ' ')"
    if [[ "$tc_count" -gt 0 ]]; then
      reasons+=("Testcontainers 컨테이너 ${tc_count}개가 실행 중이다(label org.testcontainers=true — make test·test-integration). 5GB VM 에서 테스트와 k3s 를 같이 띄우지 않는다.
     해결: 테스트가 끝나길 기다린다. 남은 컨테이너라면: podman rm -f \$(podman ps -q --filter label=org.testcontainers=true)")
    fi
  fi

  local sonar_out
  if ! sonar_out="$("$K8S_ROOT/scripts/sonar.sh" refuse-if-running "make k8s-*" 2>&1)"; then  # ---- 9
    reasons+=("${sonar_out#"ERROR: [sonar] "}")
  fi

  for p in "${profiles[@]}"; do  # ---- 10
    b="$(k8s_profile_budget "$p")"
    if [[ -z "$b" ]]; then unknown+=("$p"); continue; fi
    sum=$((sum + b)); detail+="${detail:+ + }$p $b"
  done
  if [[ "${#unknown[@]}" -gt 0 ]]; then
    reasons+=("예산이 없는 프로필: ${unknown[*]} (켤 수 있는 프로필: $(k8s_known_profiles | tr '\n' ' ' | sed 's/ $//')).
     해결: 이름을 고치거나, 새 프로필이면 $K8S_BUDGETS_FILE 에 예산을 적고 deploy/k8s/profiles/<이름>/ 을 만든다.")
  fi
  k8s_log "메모리 예산: ${detail:-(없음)} = ${sum} MiB / 상한 ${limit} MiB (k3s 서버 ${overhead} MiB 별도, VM ${total:-?} MiB · 사용 가능 ${avail:-?} MiB)"
  if [[ "$sum" -gt "$limit" ]]; then
    if [[ "${FORCE:-0}" = 1 ]]; then
      echo "WARNING: 프로필 예산 합계 ${sum} MiB 가 상한 ${limit} MiB 를 넘는데 FORCE=1 이라 진행한다 — OOM·스왑으로 느려질 수 있다." >&2
    else
      reasons+=("프로필 예산 합계 ${sum} MiB (${detail}) > 상한 ${limit} MiB.
     해결: 프로필을 줄인다(예: make k8s-profile PROFILES=core). 알고 넘기려면 FORCE=1 (예산 검사만 건너뛴다).")
    fi
  fi

  if [[ "${#reasons[@]}" -gt 0 ]]; then
    echo "ERROR: k8s 사전 검사 실패 — k3s 를 띄우거나 쓰지 않는다:" >&2
    local r; for r in "${reasons[@]}"; do echo "  - $r" >&2; done
    return 1
  fi
}

k8s_stop() { sudo -n "$K3S_KILLALL" >/dev/null; }  # ---- 11

k8s_stop_if_running() {
  local who="${1:-이 명령}" out cmd
  if vm_on_mac; then  # ---- 12
    [[ "$(vm_state)" = started ]] || return 0
    vm_verify_identity || k8s_die "우리 VM 인지 확인하지 못해 k3s 가 떠 있는지 볼 수 없다 — $who 를 하지 않는다(TASK-69#B1)"
    cmd="if [ -x $(vm_q "$K3S_BIN") ] && { systemctl is-active --quiet k3s || pgrep -f $(vm_q "$K3S_SHIM_PATTERN") >/dev/null; }; then sudo -n $(vm_q "$K3S_KILLALL") >/dev/null && echo STOPPED || echo FAILED; fi"  # POSIX sh — ssh 원격 문자열
    out="$(vm_ssh "$cmd")" \
      || k8s_die "VM 의 k3s 상태를 확인하지 못했다(ssh $VM_SSH_HOST) — $who 를 하지 않는다"
    case "$out" in
      *STOPPED*) ;;
      *FAILED*) k8s_die "VM 의 k3s 를 멈추지 못했다(k3s-killall) — k3s 를 띄운 채 $who 를 하지 않는다. 해결: make k8s-stop" ;;
      *) return 0 ;;
    esac
  else
    [[ -x "$K3S_BIN" ]] || return 0
    [[ "$(k8s_state)" = running ]] || k8s_leftover_pods || return 0
    k8s_stop || k8s_die "k3s 를 멈추지 못했다(sudo -n $K3S_KILLALL) — k3s 를 띄운 채 $who 를 하지 않는다.
  해결: make k8s-stop (또는 VM 안에서 sudo $K3S_KILLALL)"
  fi
  echo "==> k3s 가 떠 있어 멈췄다(k3s-killall — 데이터 유지) — $who 와 동시에 띄우지 않는다(메모리). 다시 쓰려면: make k8s-up" >&2
}

K8S_API_RETRIES="${K8S_API_RETRIES:-4}"
K8S_API_RETRY_DELAY="${K8S_API_RETRY_DELAY:-5}"
K8S_API_TRANSIENT='TLS handshake timeout|6443: connect: connection refused|6443 was refused|Unable to connect to the server|i/o timeout'  # ---- 13

k8s_api_die() {  # ---- 14
  local what="$1" last="${2:-}" load
  load="$(uptime 2>/dev/null || cat /proc/loadavg 2>/dev/null || echo '?')"
  k8s_die "k3s API 가 응답하지 않는다 — $what
  마지막 오류: ${last:-(없음)}
  VM 부하(uptime): $(printf '%s' "$load" | tr -s ' ' | sed 's/^ //')
  원인: VM(또는 맥)의 CPU 가 바빠 k3s API 서버가 제때 답하지 못한다(journalctl -u k3s 에 'housekeeping took too long' 이 보이면 이 경우다).
  해결: VM 이 한가할 때 다시(make k8s-up — 다시 돌려도 된다) · 켜 둔 다른 UTM VM 을 멈춘다 · 더 기다리려면 K8S_API_TIMEOUT=600s(재시도 횟수 K8S_API_RETRIES)"
}

k8s_secs() { case "$1" in *m) echo $(( ${1%m} * 60 )) ;; *s) echo "${1%s}" ;; *) echo "$1" ;; esac; }

kcr() {
  local errf rc n=0 delay="$K8S_API_RETRY_DELAY" in="" use_in=0 last a i ti=-1 deadline=0 rem
  if [[ "${1:-}" = --stdin ]]; then shift; use_in=1; in="$(cat)"; fi
  local args=("$@")
  case " $* " in *" rollout status "* | *" wait "*)  # ---- 15
    for i in "${!args[@]}"; do
      a="${args[$i]}"
      case "$a" in --timeout=*) ti=$i; deadline=$(( $(date +%s) + $(k8s_secs "${a#--timeout=}") )) ;; esac
    done ;;
  esac
  errf="$(mktemp "${TMPDIR:-/tmp}/k8s-kc-err.XXXXXX")"
  while :; do
    if [[ "$ti" -ge 0 ]] && [[ "$n" -gt 0 ]]; then
      rem=$(( deadline - $(date +%s) ))
      if [[ "$rem" -lt 1 ]]; then rm -f "$errf"; k8s_api_die "kubectl ${*:1:3} 의 ${args[$ti]#--timeout=} 마감이 일시 오류를 다시 하는 사이 지났다" "$last"; fi
      args[ti]="--timeout=${rem}s"
    fi
    set -- "${args[@]}"
    rc=0
    if [[ "$use_in" = 1 ]]; then
      printf '%s\n' "$in" | kc "$@" 2>"$errf" || rc=$?
    else
      kc "$@" 2>"$errf" || rc=$?
    fi
    cat "$errf" >&2
    { [[ "$rc" != 0 ]] && grep -Eq "$K8S_API_TRANSIENT" "$errf"; } || break
    last="$(tail -n 2 "$errf" | tr '\n' ' ')"
    if [[ "$n" -ge "$K8S_API_RETRIES" ]]; then
      rm -f "$errf"
      k8s_api_die "kubectl ${*:1:3} 이 일시 오류로 $((n + 1))번 실패했다" "$last"
    fi
    n=$((n + 1))
    k8s_log "k3s API 일시 오류(kubectl ${*:1:3}) — ${delay}초 뒤 다시 ($n/$K8S_API_RETRIES)"
    sleep "$delay"; delay=$((delay * 2))
  done
  rm -f "$errf"
  return "$rc"
}

# ======== 노트 ========
# 1 남은 pod 의 shim
#   설명: systemctl stop k3s 는 서버만 멈추고 pod(containerd-shim)는 남긴다 — 메모리가 돌아오지 않는다. k3s 의 shim 은 k3s data 디렉터리의
#   바이너리라 이 패턴으로 찾는다(Podman 의 conmon 과 겹치지 않는다).
#   [c] 는 정규식으로는 c 그대로지만 패턴 글자 자체와는 맞지 않는다 — 패턴을 담은 ssh 원격 셸(맥에서 부를 때)을 남은 pod 로 잘못 보지 않는다(2026-11-29 실측).
# 2 예산 파일의 값
#   설명: budgets.txt 의 `<키> <값>` 줄. k8s_budget vm-min | limit | k3s-server 처럼 쓴다. 프로필은 `profile <이름> <MiB>` 줄이고,
#   예산 파일에 있는 프로필이 곧 켤 수 있는 프로필이다.
# 3 프로필 인자 정리
#   설명: 쉼표·공백을 섞어 받아 중복을 빼고 순서를 지킨다. "core,gitops core" → "core gitops".
# 4 k3s 상태
#   설명: running | stopped | absent. 바이너리가 없으면 absent(설치 전·make k8s-down 뒤·CI), 서비스가 active 면 running.
# 5 k8s_leftover_pods
#   설명: 서비스는 멈췄는데 pod 가 남은 상태(누가 systemctl stop k3s 만 했다)도 메모리를 쓰므로 멈출 대상으로 본다.
# 6 지금 켜진 프로필
#   설명: 클러스터 리소스의 board.dev/profile 라벨(kustomize labels 가 붙인다)을 모은다. k3s 가 꺼져 있으면 빈 값. 떠 있는데 kubeconfig 가 없으면
#   (누가 k3s 를 직접 켰다) 먼저 복사한다 — 켜진 프로필을 빈 값으로 보고 예산 검사를 건너뛰지 않게. API 일시 오류는 kcr 이 다시 하고,
#   오류를 숨기지 않는다(전에는 2>/dev/null 이라 실패하면 아무 말 없이 끝났다).
#   kubeconfig 복사: k3s 는 /etc/rancher/k3s/k3s.yaml(root 만 읽는다, k3s-install.sh 의 0600)에 쓴다. VM 사용자의 ~/.kube/board-k3s.yaml 로
#   0600 복사해 kubectl 을 sudo 없이 쓴다. 기본 ~/.kube/config 는 건드리지 않고, VM 밖(맥)으로 내보내지 않는다.
# 7 사전 검사 1) VM 메모리
#   설명: MemTotal < vm-min 이면 VM 이 5GB 로 만들어지지 않은 것. MemAvailable 은 지금 더 띄울 수 있는 양이다 — k3s 가 꺼져 있으면 서버
#   몫(k3s-server)과, 아직 켜지지 않은 프로필의 예산만 더해 비교한다(이미 켜진 프로필은 이미 MemAvailable 에서 빠져 있다).
# 8 사전 검사 2) Testcontainers
#   설명: make test·test-integration 의 백엔드 테스트 컨테이너(label org.testcontainers=true, VM 사용자 Podman)가 떠 있으면 같이 띄우지 않는다.
#   podman ps 가 실패하면 확인하지 못한 것이라 막는다.
# 9 사전 검사 3) SonarQube 단독 모드
#   설명: SonarQube(VM 안 board-sonar)가 떠 있으면(또는 확인하지 못하면) 같이 띄우지 않는다(5GB VM).
#   관련: TASK-67 B1, scripts/sonar.sh
# 10 사전 검사 4) 프로필 예산 합계 ≤ 상한
#   설명: 예산이 없는 프로필은 막는다. 합계가 limit 를 넘으면 FORCE=1 일 때만 경고하고 진행한다(B1). 다른 검사는 FORCE=1 로 넘기지 못한다.
# 11 k8s_stop
#   설명: k3s-killall.sh(설치 스크립트가 만든다)는 서비스를 멈추고 pod·네트워크·마운트를 정리한다. /var/lib/rancher/k3s(데이터·PV)는 남는다.
#   VM 사용자는 무비밀번호 sudo 다(cloud-init). -n 이라 암호를 묻지 않고 실패한다.
# 12 맥에서 부를 때
#   설명: make test·test-integration·e2e·backend-test·backend-build 는 맥이면 통째로 VM 으로 넘어가 VM 안에서 이 검사를 부른다(e2e 도
#   TASK-36#9 부터). 이 분기는 맥에서 ./scripts/k8s.sh stop-if-running 을 직접 부를 때만 쓴다. VM 이 꺼져 있으면 멈출 k3s 도 없다. 켜져 있으면 신원 확인(TASK-69) 뒤 ssh 한 번으로 VM 안에서
#   확인·정지한다(저장소 동기화 없이).
# 13 k3s API 일시 오류
#   설명: 바쁜 VM(부하 13 / vCPU 4, 맥도 바쁨 — 2026-11-30 실측)에서 k3s 를 막 켜면 /readyz 가 된 뒤에도 API 서버가 한동안 늦게 답한다:
#   kubectl apply 의 "failed to download openapi: ... TLS handshake timeout", rollout 대기의 "Unable to connect to the server: net/http: TLS
#   handshake timeout". 이 문구(와 6443 연결 거부·i/o timeout)만 일시 오류로 보고 다시 한다. 매니페스트 검증 오류(error validating data)·
#   Error from server(4xx)·rollout 의 시간 초과는 이 목록에 없어 바로 실패한다.
#   관련: TASK-36#1
# 14 k8s_api_die·kcr
#   설명: kcr 은 표준 오류를 파일에 받아 매번 그대로 보여 주고, 일시 오류면 K8S_API_RETRY_DELAY(기본 5초)부터 두 배씩 늘려 K8S_API_RETRIES
#   (기본 4)번 더 한다(모두 약 75초). 같은 요청을 다시 보내도 되는 호출만 쓴다 — apply·get·delete --ignore-not-found·rollout status·wait
#   (rollout restart 는 두 번 돌면 재시작이 한 번 더 될 뿐이다). --stdin 은 입력(Secret YAML)을 셸 변수에 한 번 읽어 매번 다시 넘긴다 —
#   디스크에 쓰지 않는다. 끝내 안 되면 시간을 더 늘리지 않고 VM 부하(uptime)·원인·해결을 알리고 실패한다(CPU 가 모자라면 기다려도 같다).
#   관련: TASK-36#1
# 15 기다리는 명령의 마감
#   설명: rollout status·wait 는 --timeout 동안 기다린다. 일시 오류로 다시 할 때 처음 값을 그대로 넘기면 다시 할 때마다 마감이 처음부터라 전체가
#   K8S_API_RETRIES 배 가까이 늘어난다. 처음 부를 때 마감 시각을 정해 두고, 다시 할 때는 남은 시간만 넘긴다(wait_traefik 과 같은 방식).
#   남은 시간이 없으면 다시 하지 않고 k8s_api_die 로 실패한다.
#   관련: TASK-36#1
