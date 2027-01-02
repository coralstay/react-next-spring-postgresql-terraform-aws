#!/usr/bin/env bash
# ---
# title: _vm
# description: Rocky 개발 VM(UTM) 공통 함수 — 이름 조합, 사전 검사·신원 확인(다르면 거부), IP 조회, 맥 명령의 VM 위임(잠금·rsync·worktree), enclave-ssh-queue agent 키 확인(없으면 거부)·그 공개키로 VM 생성
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2027-01-01'
# ---
# [설계 메모] Rocky 개발 VM(UTM, board-rocky9.8-…) 공통 함수 (TASK-64, 이름·신원 확인 TASK-69, agent 키 TASK-70 Secretive → TASK-80 enclave-ssh-queue). source 해서 쓴다(scripts/vm.sh·test.sh·test-integration.sh·_k8s.sh).
# 맥에는 컨테이너 런타임이 없다(Docker 삭제, doc-4). 컨테이너·k8s·테스트는 UTM 의 Rocky Linux 9 VM 안(Podman)에서 돈다.
#   vm_check_agent_key      VM 접속 키 확인(TASK-70#B1): 공개키 파일(VM_SSH_PUBKEY)이 있고 그 지문이 agent(VM_SSH_AGENT 소켓의 ssh-add -l)에
#                           있는지. 아니면 이유·해결을 내고 실패한다 — VM 에 ssh 하는 모든 경로(신원 확인·vm-start·vm-create·authorize)가 먼저 부른다.
#   vm_preflight            사전 검사(B2): VM 이 켜져 있는지(꺼져 있으면 켜지 않고 make vm-start 안내 후 실패), ssh 가 되고 게스트
#                           hostname 이 우리 VM 인지(vm_verify_identity, TASK-69#B1 — 다르거나 못 읽으면 아무것도 돌리지 않고 실패),
#                           VM 메모리(/proc/meminfo) ≥ vm-min, 맥 여유 메모리(vm_stat) < mac-free-min 이면 경고. 맥이 아니면 할 일이 없다.
#   vm_proxy_if_mac <명령>  맥이면 사전 검사 → VM 안 잠금(/tmp/board-repo-test.lock) 확인 → 작업 트리를 VM /repo/<상대 경로> 에
#                           rsync(VirtioFS 공유면 생략) → ssh $VM_SSH_HOST 로 VM 안에서 <명령>을 돌리고(vm_remote_script: 같은 잠금,
#                           ssh 가 끊기면 남은 원격 명령을 멈춘다) 그 종료 코드로 끝낸다(exit).
#                           상대 경로는 make vm-create 때 기록한 저장소(share-dir) 기준. git worktree(.claude/worktrees/<x>)는 .git 파일에
#                           맥 절대 경로(gitdir:)가 적혀 있어서, VM 에 그 맥 경로 → /repo 심볼릭 링크를 만들고 공통 .git 도 맞춘다
#                           (vm_prepare_worktree). 공통 .git 이 공유 디렉터리 밖이면 거부한다.
#                           리눅스(VM 안·CI)나 VM_PROXY=0 이면 아무것도 하지 않고 돌아온다.
#   vm_create               make vm-create (TASK-64#1): 이미지(sha256)·raw 변환·cloud-init seed ISO·AppleScript 로 UTM VM 생성·시작
# 맥 권한 창은 vm_create 의 osascript(UTM 자동화 허용) 1회뿐이다(B1). utmctl 은 UTM 앱의 명령줄 도구라 권한 창이 없다.
# 메모리 기준값은 deploy/k8s/budgets.txt(vm-min·mac-free-min) 하나에서 읽는다.
# 테스트용 환경변수: VM_HOST_OS(기본 uname -s), UTMCTL, VM_CACHE_DIR, VM_SHARE_DIR, VM_DHCP_LEASES, VM_WAIT_TIMEOUT, VM_QEMU_IMG,
#   VM_IMAGE_URL·VM_IMAGE_SHA256(이미지 고정값 대신), VM_PROXY=0(맥에서도 VM 으로 보내지 않는다), VM_LOCK_FILE(VM 안 잠금 파일),
#   VM_CLOUD_INIT_TIMEOUT(초, cloud-init 완료 대기 제한), VM_ASSUME_TTY(1/0, make vm-authorize 가 옛 키 암호를 물을 터미널 여부 판단 대신),
#   VM_SSH_PUBKEY·VM_SSH_AGENT(다른 enclave-ssh-queue 키·agent 소켓), VM_SSH_OLD_KEY(옛 파일 키, make vm-authorize 이전용).

VM_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# ---------------------------------------------------------------- 이름 (TASK-69#1) — 모든 이름을 여기 한 곳에서 조합한다
# 다른 프로젝트 VM 과 옛 이름(DHCP 이름까지 같았다)이 겹쳐 남의 VM 에서 명령이 돌 수 있었다(2026-11-17) → 서비스명·버전을 이름에 넣는다.
#   VM_SERVICE·VM_OS_VERSION(고정 이미지 Rocky 9.8)·VM_KERNEL_VERSION(그 이미지의 커널)에서:
#   VM_NAME      UTM VM 이름                 board-rocky9.8-5.14.0-687.10.1-claude (끝은 VM_OWNER, TASK-80)
#   VM_HOSTNAME  게스트 hostname·DHCP 이름   board-rocky9-8-5-14-0-687-10-1 (점 → 하이픈, 63자 이내, VM_OWNER 없음) — 임대 조회·신원 확인 기준
#   VM_SSH_HOST  ssh 별칭 = ~/.ssh/config.d/<별칭>·known_hosts.<별칭>·<별칭>_ed25519(옛 파일 키)·~/.cache/<별칭>   board-rocky9.8
#   접속 키는 이름과 무관한 enclave-ssh-queue 키(TASK-70·TASK-80): VM_SSH_PUBKEY(공개키 파일)·VM_SSH_AGENT(agent 소켓)
VM_SERVICE="${VM_SERVICE:-board}"
VM_OS_VERSION="${VM_OS_VERSION:-9.8}"
VM_KERNEL_VERSION="${VM_KERNEL_VERSION:-5.14.0-687.10.1}"
# VM_OWNER(TASK-80, 2026-12-25 유저 결정): UTM VM 이름 끝의 이 VM 을 쓰는 에이전트(기본 claude, 빈 값이면 없음) — UTM 목록에서 누구의 VM 인지 보이게.
# hostname·ssh 별칭에는 붙이지 않는다: VM 안 hostname 은 접미사 없이 만들어졌고 신원 확인 기준이라, hostname 은 VM_BASE_NAME 에서 만든다.
VM_OWNER="${VM_OWNER-claude}"
VM_BASE_NAME="$VM_SERVICE-rocky$VM_OS_VERSION-$VM_KERNEL_VERSION"
VM_NAME="${VM_NAME:-$VM_BASE_NAME${VM_OWNER:+-$VM_OWNER}}"
VM_HOSTNAME="${VM_HOSTNAME:-${VM_BASE_NAME//./-}}"
VM_SSH_HOST="${VM_SSH_HOST:-$VM_SERVICE-rocky$VM_OS_VERSION}"
VM_SSH_CONFIG_FILE="$HOME/.ssh/config.d/$VM_SSH_HOST"
VM_KNOWN_HOSTS="$HOME/.ssh/known_hosts.$VM_SSH_HOST"
VM_USER="${VM_USER:-rocky}"
VM_GUEST_REPO="/repo"
VM_GUEST_SHARE_STAGE="/mnt/share"  # ---- 1
UTMCTL="${UTMCTL:-/Applications/UTM.app/Contents/MacOS/utmctl}"
VM_CACHE_DIR="${VM_CACHE_DIR:-$HOME/.cache/$VM_SSH_HOST}"
VM_DHCP_LEASES="${VM_DHCP_LEASES:-/var/db/dhcpd_leases}"
VM_WAIT_TIMEOUT="${VM_WAIT_TIMEOUT:-300}"
VM_SSH_PUBKEY_DEFAULT="$HOME/.ssh/enclave_ssh_queue_ai_claude_code.pub"
VM_SSH_PUBKEY="${VM_SSH_PUBKEY:-$VM_SSH_PUBKEY_DEFAULT}"  # ---- 2
VM_SSH_AGENT="${VM_SSH_AGENT:-$HOME/Library/Application Support/enclave-ssh-queue/agent.sock}"  # ---- 3
VM_SSH_OLD_KEY="${VM_SSH_OLD_KEY:-$HOME/.ssh/${VM_SSH_HOST}_ed25519}"
VM_APPLESCRIPT="$VM_ROOT/deploy/dev-vm/create-vm.applescript"
VM_INSTALL_SCRIPT="$VM_ROOT/deploy/rocky/install.sh"
VM_BUDGETS_FILE="${K8S_BUDGETS_FILE:-$VM_ROOT/deploy/k8s/budgets.txt}"
VM_LOCK_FILE="${VM_LOCK_FILE:-/tmp/board-repo-test.lock}"  # ---- 4
VM_CLOUD_INIT_TIMEOUT="${VM_CLOUD_INIT_TIMEOUT:-1200}"
VM_REINSTALL_CMD="sudo /usr/local/sbin/rocky-install.sh --profile dev --user $VM_USER --share-tag share --share-path $VM_GUEST_REPO"  # ---- 5

VM_IMAGE_URL_DEFAULT="https://dl.rockylinux.org/pub/rocky/9.8/images/aarch64/Rocky-9-GenericCloud-Base-9.8-20260525.0.aarch64.qcow2"  # ---- 6
VM_IMAGE_SHA256_DEFAULT="24692a444f1f0b8bb95375c38c8b43f8099a115347623691be2c330b40c8a1fe"
VM_IMAGE_URL="${VM_IMAGE_URL:-$VM_IMAGE_URL_DEFAULT}"
VM_IMAGE_SHA256="${VM_IMAGE_SHA256:-$VM_IMAGE_SHA256_DEFAULT}"
VM_MEMORY_MIB="${VM_MEMORY_MIB:-5120}"
VM_CPUS="${VM_CPUS:-4}"
VM_DISK_SIZE="${VM_DISK_SIZE:-40G}"

vm_log() { echo "==> $*" >&2; }
vm_warn() { echo "WARNING: $*" >&2; }
vm_err() { echo "ERROR: $*" >&2; }
vm_die() { vm_err "$@"; exit 1; }

if [[ "${#VM_HOSTNAME}" -gt 63 ]] || ! [[ "$VM_HOSTNAME" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then  # ---- 7
  vm_die "게스트 hostname '$VM_HOSTNAME'(${#VM_HOSTNAME}자)을 쓸 수 없다 — 63자 이내 영소문자·숫자·하이픈이어야 한다. VM_SERVICE 를 줄인다"
fi

vm_host_os() { echo "${VM_HOST_OS:-$(uname -s)}"; }
vm_on_mac() { [[ "$(vm_host_os)" = Darwin ]] && [[ "${VM_PROXY:-1}" != 0 ]]; }  # ---- 8

vm_budget() { awk -v k="$1" '$1 == k { print $2; exit }' "$VM_BUDGETS_FILE" 2>/dev/null; }

vm_share_dir() {  # ---- 9
  if [[ -n "${VM_SHARE_DIR:-}" ]]; then echo "$VM_SHARE_DIR"; return; fi
  cat "$VM_CACHE_DIR/share-dir" 2>/dev/null || echo "$VM_ROOT"
}

vm_state() {  # ---- 10
  local s
  [[ -x "$UTMCTL" ]] || { echo absent; return 0; }
  if s="$("$UTMCTL" status --hide "$VM_NAME" 2>/dev/null)" && [[ -n "$s" ]]; then
    printf '%s\n' "$s" | tr -d '[:space:]'
  else
    echo absent
  fi
}

# 게스트 IPv4: utmctl ip-address(QEMU 게스트 에이전트), 안 되면 맥의 DHCP 임대 파일(Apple 백엔드 NAT)에서 게스트 hostname 이 같은 최신 항목.
# 임대의 name= 은 게스트가 DHCP 로 보낸 hostname 이다 — UTM VM 이름이 아니라 유일한 VM_HOSTNAME 으로 찾는다(TASK-69#2).
# 결과는 IPv4 형식일 때만 낸다 — 임대 파일의 값이 hosts 수정 안내(사람이 관리자 권한으로 붙여 넣는 명령)에 들어가므로(TASK-36#10)
vm_ip() {
  local ip
  ip="$("$UTMCTL" ip-address --hide "$VM_NAME" 2>/dev/null | grep -Eo '^[0-9]+(\.[0-9]+){3}$' | head -n1 || true)"
  if [[ -z "$ip" ]] && [[ -r "$VM_DHCP_LEASES" ]]; then
    ip="$(awk -v n="$VM_HOSTNAME" '
      /^\{/ { name = ""; ip = ""; lease = "" }
      /^[[:space:]]*name=/ { sub(/^[[:space:]]*name=/, ""); name = $0 }
      /^[[:space:]]*ip_address=/ { sub(/^[[:space:]]*ip_address=/, ""); ip = $0 }
      /^[[:space:]]*lease=/ { sub(/^[[:space:]]*lease=/, ""); lease = $0 }
      /^\}/ { if (name == n && ip != "" && (best == "" || lease > bestlease)) { best = ip; bestlease = lease } }
      END { print best }' "$VM_DHCP_LEASES")"
  fi
  [[ "$ip" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || ip=""
  printf '%s' "$ip"
}

# enclave-ssh-queue agent 응답 끊김(communication with agent failed)만 몇 초 뒤 다시 한다(TASK-36#8·TASK-70#B1). 인증 단계 실패(ssh 종료 코드 255)일 때만 —
# 원격 명령이 돌기 시작한 뒤에는 다시 돌리지 않는다. agent refused operation(맥 잠금 화면)과 다른 오류는 그대로 실패한다(fail-closed)
VM_SSH_RETRIES="${VM_SSH_RETRIES:-2}"
VM_SSH_RETRY_DELAY="${VM_SSH_RETRY_DELAY:-3}"
vm_retry_agent() {
  local errf rc n=0 head
  errf="$(mktemp "${TMPDIR:-/tmp}/vm-ssh-agent.XXXXXX")"
  # shellcheck disable=SC2064 # 의도: 지금의 경로로 트랩을 고정한다(함수가 끝난 뒤 지역 변수가 사라져도 지운다)
  trap "rm -f '$errf'; trap - RETURN" RETURN
  while :; do
    rc=0
    { "$@" 2>&1 1>&3 3>&- | tee "$errf" >&2; rc="${PIPESTATUS[0]}"; } 3>&1 || true
    head="$(grep -v '^\*\*' "$errf" | head -n 4)"
    if [[ "$rc" = 255 ]] && [[ "$n" -lt "$VM_SSH_RETRIES" ]] && grep -qF "communication with agent failed" <<<"$head" \
      && grep -qF "Permission denied (publickey" <<<"$head" && ! grep -qF "agent refused operation" "$errf"; then
      n=$((n + 1))
      vm_warn "enclave-ssh-queue agent 응답이 끊겨 인증하지 못했다(원격 명령은 돌지 않았다) — ${VM_SSH_RETRY_DELAY}초 뒤 다시 ($n/$VM_SSH_RETRIES)"
      sleep "$VM_SSH_RETRY_DELAY"; : >"$errf"; continue
    fi
    break
  done
  return "$rc"
}
vm_ssh() { vm_retry_agent ssh -o BatchMode=yes -o ConnectTimeout=5 -o ServerAliveInterval=15 -o ServerAliveCountMax=4 -o ForwardAgent=no "$VM_SSH_HOST" "$@"; }  # ---- 11

# VM 접속 키(enclave-ssh-queue agent 의 키)에 문제가 있으면 이유·해결을 출력하고 1, 없으면 아무것도 출력하지 않고 0 (TASK-70#2)
vm_agent_key_problem() {  # ---- 12
  local pub sock fp list rc=0 fix
  pub="$(vm_tilde "$VM_SSH_PUBKEY")"; sock="$(vm_tilde "$VM_SSH_AGENT")"
  fix="  해결: enclave-ssh-queue(EnclaveSSHQueue 앱)를 연다(agent 가 돌아야 한다) · 앱에 그 키(기본 ai-sign-claude-code)가 있고 공개키를 $pub 로 내보냈는지 본다 ·
        agent 소켓이 \"$sock\" 인지 본다(다르면 VM_SSH_AGENT=\"<소켓>\" — 경로에 빈칸이 있으면 따옴표, 다른 키는 VM_SSH_PUBKEY=\"<공개키>\")"
  if [[ ! -f "$VM_SSH_PUBKEY" ]]; then
    printf '공개키 %s 가 없다(VM_SSH_PUBKEY) — 개인키는 enclave-ssh-queue(Secure Enclave)에 있고, ssh 는 이 공개키로 agent 의 키를 고른다.\n%s\n' "$pub" "$fix"
    return 1
  fi
  fp="$(ssh-keygen -lf "$VM_SSH_PUBKEY" 2>/dev/null | awk '{ print $2 }')"
  if [[ -z "$fp" ]]; then
    printf '공개키 %s 를 읽지 못했다(ssh-keygen -lf) — 공개키 한 줄(ecdsa-sha2-nistp256 AAAA… 같은)이어야 한다.\n%s\n' "$pub" "$fix"
    return 1
  fi
  list="$(SSH_AUTH_SOCK="$VM_SSH_AGENT" ssh-add -l 2>&1)" || rc=$?
  if [[ "$rc" -ge 2 ]]; then
    printf 'agent 소켓 %s 에 닿지 못했다(ssh-add -l: %s) — enclave-ssh-queue agent 가 꺼져 있거나 소켓 경로가 다르다.\n%s\n' "$sock" "$(printf '%s' "$list" | head -n1)" "$fix"
    return 1
  fi
  if ! grep -qF -- "$fp" <<<"$list"; then
    printf 'agent(%s)에 공개키 %s 의 키(%s)가 없다 — ssh 가 서명할 키가 없다.\n%s\n' "$sock" "$pub" "$fp" "$fix"
    return 1
  fi
}

VM_AGENT_KEY_OK=0  # ---- 13
vm_check_agent_key() {
  [[ "$VM_AGENT_KEY_OK" = 1 ]] && return 0
  local msg
  if msg="$(vm_agent_key_problem)"; then VM_AGENT_KEY_OK=1; return 0; fi
  vm_err "VM 접속 키를 확인하지 못해 VM 명령을 돌리지 않는다(TASK-70#B1): $msg"
  return 1
}

# ssh 가 실제로 쓰는 설정(ssh -G)이 확인한 키·소켓과 같은지(TASK-70#2). agent 확인은 환경 변수를 보고 ssh 는 마지막으로 쓴 config.d 를
# 보므로 둘이 어긋나면 확인이 맞아도 ssh 는 다른 키·agent 를 쓴다
VM_SSH_CONFIG_OK=0
vm_check_ssh_config() {  # ---- 14
  [[ "$VM_SSH_CONFIG_OK" = 1 ]] && return 0
  local g agent files f ok=0
  g="$(ssh -G "$VM_SSH_HOST" 2>/dev/null || true)"
  agent="$(awk '$1 == "identityagent" { sub(/^identityagent /, ""); print; exit }' <<<"$g")"
  files="$(awk '$1 == "identityfile" { sub(/^identityfile /, ""); print }' <<<"$g")"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    [[ "${f/#\~/$HOME}" = "$VM_SSH_PUBKEY" ]] && ok=1
  done <<<"$files"
  if [[ "$ok" = 1 ]] && [[ "${agent/#\~/$HOME}" = "$VM_SSH_AGENT" ]]; then VM_SSH_CONFIG_OK=1; return 0; fi
  vm_err "ssh 가 쓰는 설정(ssh -G $VM_SSH_HOST, $(vm_tilde "$VM_SSH_CONFIG_FILE"))이 확인한 키와 다르다 — 이대로면 ssh 가 다른 키·agent 를 쓴다. VM 명령을 돌리지 않는다.
  identityagent \"${agent:-(없음)}\" (기대 \"$VM_SSH_AGENT\")
  identityfile $(printf '%s' "${files:-(없음)}" | tr '\n' ' ')(기대 $(vm_tilde "$VM_SSH_PUBKEY"))
  해결: make vm-start (ssh 설정을 다시 쓴다)"
  return 1
}

# ssh 가 실패했을 때의 원인별 안내(TASK-69#3). $1 = ssh 표준 오류(마지막 몇 줄). make vm-start 로 돌려보내지 않는다 —
# vm-start 자신도 이 안내를 쓰고, 키·부팅이 원인이면 vm-start 로 고쳐지지 않는다. 키는 vm_check_agent_key 와 같은 기준으로 본다(TASK-70#2)
vm_ssh_fail_hint() {
  local err="$1" key=0 msg
  [[ -n "$err" ]] && printf '  ssh 오류: %s\n' "$(printf '%s' "$err" | tr '\n' ' ')"
  if ! msg="$(vm_agent_key_problem)"; then
    printf '  %s\n' "$msg"; key=1
  else
    case "$err" in
      *"agent refused operation"* | *"communication with agent failed"*)
        printf '  맥 쪽에서 서명하지 못했다 — enclave-ssh-queue agent 가 키(%s) 서명을 거절했거나 응답이 끊겼다. VM 문제가 아니다.\n  해결: EnclaveSSHQueue 앱이 떠 있는지, 승인 창에서 거절하거나 시간이 지나지 않았는지 본 뒤 다시. 응답 끊김은 몇 초 뒤 다시 하면 대개 된다\n' \
          "$(vm_tilde "$VM_SSH_PUBKEY")"
        key=1 ;;
      *"Permission denied"*)
        printf '  agent 에 키(%s)가 있는데 VM 이 거부했다 — VM 의 ~/.ssh/authorized_keys 에 이 공개키가 없다(옛 파일 키로 만든 VM).\n  해결(한 번, 맥 터미널): make vm-authorize\n' \
          "$(vm_tilde "$VM_SSH_PUBKEY")"
        key=1 ;;
    esac
  fi
  case "$err" in
    *"Connection refused"* | *"timed out"* | *"No route to host"* | *"Host is down"* | *"Could not resolve"* | *"Connection reset"* | *"Connection closed"*)
      printf '  VM 이 아직 부팅 중이면 잠시 뒤 다시. 재부팅으로 IP 가 바뀌었다면 ./scripts/vm.sh ssh-config 가 %s 의 IP 를 다시 쓴다(지금 IP: make vm-status)\n' \
        "$(vm_tilde "$VM_SSH_CONFIG_FILE")" ;;
    *) [[ "$key" = 1 ]] || printf '  직접 확인: ssh -v %s hostname\n' "$VM_SSH_HOST" ;;
  esac
}

# 신원 확인(TASK-69#3·B1): ssh 가 닿은 게스트의 hostname 이 VM_HOSTNAME 인지. 다르거나 읽지 못하면(fail-closed) 실패한다 —
# 같은 IP·DHCP 이름·키를 받은 다른 VM 에서 테스트·명령이 돌지 않게. VM 안 명령을 돌리는 경로(사전 검사·vm-start·vm-create·vm-ssh·vm-status)가
# 먼저 부른다. ssh 전에 agent 키부터 확인한다(TASK-70#B1)
vm_verify_identity() {
  local got errf err
  vm_check_agent_key || return 1
  vm_check_ssh_config || return 1
  errf="$(mktemp "${TMPDIR:-/tmp}/vm-ssh-err.XXXXXX")"
  got="$(vm_ssh hostname 2>"$errf")" || got=""
  err="$(tail -n 3 "$errf")"; rm -f "$errf"
  got="$(printf '%s' "$got" | tr -d '[:space:]')"; got="${got%%.*}"
  if [[ -z "$got" ]]; then
    vm_err "ssh $VM_SSH_HOST 로 게스트 hostname 을 읽지 못했다 — 우리 VM('$VM_NAME', hostname $VM_HOSTNAME)인지 확인할 수 없어 VM 안 명령을 돌리지 않는다.
$(vm_ssh_fail_hint "$err")"
    return 1
  fi
  if [[ "$got" != "$VM_HOSTNAME" ]]; then
    vm_err "ssh $VM_SSH_HOST 가 다른 VM 에 닿았다: 기대 hostname $VM_HOSTNAME, 실제 $got — VM 안 명령을 돌리지 않는다.
  같은 IP·DHCP 이름을 받은 다른 VM 이 켜져 있거나 IP 가 바뀌었다. 해결: UTM 에서 '$VM_NAME' 이 켜져 있는지 보고 make vm-start (IP 를 다시 읽는다)"
    return 1
  fi
}

vm_tilde() { case "$1" in "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;; *) printf '%s' "$1" ;; esac; }  # ---- 15

vm_mac_free_mib() {  # ---- 16
  vm_stat 2>/dev/null | awk '
    /page size of/ { for (i = 1; i <= NF; i++) if ($i == "of") ps = $(i + 1) }
    /^Pages (free|inactive|speculative):/ { gsub(/\./, "", $NF); n += $NF }
    END { if (ps) printf "%d", n * ps / 1048576 }'
}

vm_not_running_msg() {
  local state="$1"
  if [[ "$state" = absent ]]; then
    echo "VM '$VM_NAME' 이 없다(UTM). 해결: make vm-create (README 로컬 개발 환경)"
  else
    echo "VM '$VM_NAME' 이 켜져 있지 않다(상태: $state). 사전 검사는 VM 을 스스로 켜지 않는다 — 메모리(8GB 맥에서 5GB)를 쓰는 일이라 직접 켠다.
  해결: make vm-start"
  fi
}

vm_preflight() {
  vm_on_mac || return 0
  local state kb vm_mib min mac_mib mac_min
  state="$(vm_state)"
  if [[ "$state" != started ]]; then
    vm_err "$(vm_not_running_msg "$state")"
    return 1
  fi
  vm_verify_identity || return 1
  if ! kb="$(vm_ssh awk "'/^MemTotal:/ { print \$2 }'" /proc/meminfo 2>/dev/null)" || ! [[ "$kb" =~ ^[0-9]+$ ]]; then
    vm_err "VM '$VM_NAME' 은 켜져 있는데 ssh $VM_SSH_HOST 가 안 된다(부팅 중이거나 IP 가 바뀌었다).
  해결: 잠시 뒤 다시, 또는 make vm-start (IP 를 다시 읽어 $(vm_tilde "$VM_SSH_CONFIG_FILE") 를 고친다)"
    return 1
  fi
  vm_mib=$((kb / 1024))
  min="$(vm_budget vm-min)"; mac_min="$(vm_budget mac-free-min)"
  mac_mib="$(vm_mac_free_mib)"
  vm_log "VM 메모리 ${vm_mib} MiB (최소 ${min:-?}) · 맥 여유 메모리 ${mac_mib:-?} MiB (경고 기준 ${mac_min:-?})"
  if [[ -n "$mac_mib" ]] && [[ -n "$mac_min" ]] && [[ "$mac_mib" -lt "$mac_min" ]]; then
    vm_warn "맥 여유 메모리 ${mac_mib} MiB < ${mac_min} MiB — 맥 쪽 앱(브라우저·IDE)을 줄이지 않으면 스왑으로 느려진다."
  fi
  if [[ -n "$min" ]] && [[ "$vm_mib" -lt "$min" ]]; then
    vm_err "VM 메모리 ${vm_mib} MiB < ${min} MiB(vm-min) — VM 이 5GB(${VM_MEMORY_MIB}MiB)로 만들어지지 않았다.
  해결: UTM 에서 $VM_NAME 을 끄고(make vm-stop) 메모리를 ${VM_MEMORY_MIB}MiB 로 고치거나, 다시 만든다(README 다시 만들기)"
    return 1
  fi
}

vm_q() { printf "'%s'" "${1//\'/\'\\\'\'}"; }  # ---- 17

# 저장소를 VM 에 맞춘다(TASK-64#5): /repo 가 VirtioFS 공유(UTM 창에서 직접 붙인 경우)면 그대로 쓰고, 아니면 rsync(ssh)로 작업 트리
# (커밋 안 된 변경·.git 포함)를 VM 로컬 디렉터리에 맞춘다(--delete: 지운 파일도). 플랫폼이 다른 산출물(node_modules·빌드·.terraform)은
# 보내지 않고 VM 쪽 것을 그대로 둔다(--delete 는 제외 대상을 지우지 않는다). 비밀 파일(.env·deploy/*.local.txt)은 보내지 않는다.
VM_SYNC_EXCLUDES=(
  --exclude=node_modules/ --exclude=/frontend/.next/ --exclude=/frontend/out/ --exclude=/frontend/coverage/
  --exclude=/frontend/test-results/ --exclude=/frontend/playwright-report/ --exclude=/frontend/e2e/artifacts/
  --exclude=/backend/build/ --exclude=/backend/.gradle/ --exclude=/backend/bin/ --exclude=/backend/out/
  --exclude=.terraform/ --exclude=/.claude/worktrees/ --exclude=/.env --exclude=/.env.* --exclude=/deploy/*.local.txt
  --exclude=.DS_Store
)
VM_OVERLAY_DIRS=(frontend/node_modules backend/build backend/.gradle)  # ---- 18

vm_repo_is_virtiofs() {  # ---- 19
  vm_ssh "[ \"\$(findmnt -n -o FSTYPE -M $(vm_q "$VM_GUEST_REPO"))\" = virtiofs ]" 2>/dev/null
}

vm_check_share_unbound() {  # ---- 20
  local cmd
  if vm_ssh "mountpoint -q $(vm_q "$VM_GUEST_SHARE_STAGE")" 2>/dev/null; then
    vm_warn "VM $VM_GUEST_SHARE_STAGE 에 VirtioFS 공유가 붙어 있는데 $VM_GUEST_REPO 로 bind 되지 않았다(VM 을 만든 뒤 공유를 붙였거나,
  공유 안에서 저장소를 고를 수 없다 — 저장소 폴더 하나만 공유한다) — 이번에는 rsync 로 맞춘다.
  해결(한 번, 다시 돌려도 된다): ssh $VM_SSH_HOST $VM_REINSTALL_CMD"
  fi
  cmd="[ ! -e $(vm_q "$VM_GUEST_REPO") ] || [ -w $(vm_q "$VM_GUEST_REPO") ]"  # POSIX sh — ssh 원격 문자열
  vm_ssh "$cmd" 2>/dev/null \
    || vm_die "VM $VM_GUEST_REPO 를 $VM_USER 가 쓸 수 없다(공유가 빠진 뒤 root 소유 마운트 지점만 남았다?) — rsync 로 맞출 수 없다.
  해결(한 번, 다시 돌려도 된다): ssh $VM_SSH_HOST $VM_REINSTALL_CMD"
}

vm_check_overlays() {  # ---- 21
  local missing d dirs=""
  for d in "${VM_OVERLAY_DIRS[@]}"; do dirs+=" $(vm_q "$d")"; done
  missing="$(vm_ssh "cd $(vm_q "$VM_GUEST_REPO") && for d in$dirs; do [ -d \"\${d%%/*}\" ] || continue; mountpoint -q \"\$d\" || echo \"\$d\"; done" 2>/dev/null || true)"  # POSIX sh
  [[ -z "$missing" ]] && return 0
  vm_warn "VM $VM_GUEST_REPO 는 VirtioFS 공유인데 VM 로컬 bind 덮기가 없다: $(printf '%s' "$missing" | tr '\n' ' ')
  — 맥의 node_modules(darwin 네이티브 모듈)·backend 빌드 산출물을 VM 이 그대로 쓰게 된다(공유를 VM 을 만든 뒤에 붙였을 때).
  해결(한 번, 다시 돌려도 된다): ssh $VM_SSH_HOST $VM_REINSTALL_CMD"
}

vm_sync_repo() {
  local src="$1" dest="$2"
  vm_log "저장소 동기화: $src/ → $VM_SSH_HOST:$dest/ (rsync, 작업 트리 그대로)"
  vm_retry_agent rsync -a --delete "${VM_SYNC_EXCLUDES[@]}" -e "ssh -o BatchMode=yes -o ForwardAgent=no" \
    --rsync-path="mkdir -p $(vm_q "$dest") && flock -n $(vm_q "$VM_LOCK_FILE") rsync" \
    "$src/" "$VM_SSH_HOST:$dest/" \
    || vm_die "rsync 로 저장소를 VM($VM_SSH_HOST:$dest)에 맞추지 못했다 — ssh $VM_SSH_HOST 가 되는지, VM 디스크 여유, 다른 실행이 잠금($VM_LOCK_FILE)을 잡고 있지 않은지 본다"  # ---- 22
}

vm_lock_busy_msg() {
  echo "VM 안에서 다른 테스트 실행이 아직 돌고 있다(잠금 $VM_LOCK_FILE) — 동시에 돌리면 뒤 실행의 동기화가 앞 실행의 gradle 아래에서 /repo 를 바꾼다.
  해결: 끝날 때까지 기다린 뒤 다시. 남은 프로세스 보기: ssh $VM_SSH_HOST 'ps -eo pid,etime,args --forest' (필요하면 kill)"
}

vm_check_lock() {  # ---- 23
  local rc=0
  vm_ssh "flock -n -E 75 $(vm_q "$VM_LOCK_FILE") true" 2>/dev/null || rc=$?
  case "$rc" in
    0) ;;
    75) vm_die "$(vm_lock_busy_msg)" ;;
    *) vm_die "VM 잠금($VM_LOCK_FILE)을 확인하지 못했다(ssh $VM_SSH_HOST, 종료 코드 $rc)" ;;
  esac
}

vm_prepare_worktree() {  # ---- 24
  local here="$1" share="$2" mode="${3:-rsync}" gd_raw gd cd_raw common cmd
  [[ -f "$here/.git" ]] || return 0
  gd_raw="$(sed -n 's/^gitdir: //p' "$here/.git" | head -n1)"
  [[ -n "$gd_raw" ]] || vm_die "$here/.git 파일에 gitdir: 줄이 없다(git worktree 가 아니다?)"
  case "$gd_raw" in /*) ;; *) gd_raw="$here/$gd_raw" ;; esac
  gd="$(cd "$gd_raw" 2>/dev/null && pwd -P)" || vm_die "git worktree 의 git 디렉터리($gd_raw)가 없다 — 맥에서 git worktree repair 로 고친다"
  if [[ -f "$gd/commondir" ]]; then
    cd_raw="$(head -n1 "$gd/commondir")"
    case "$cd_raw" in /*) ;; *) cd_raw="$gd/$cd_raw" ;; esac
    common="$(cd "$cd_raw" 2>/dev/null && pwd -P)" || vm_die "git worktree 의 공통 .git($cd_raw)이 없다"
  else
    common="$gd"
  fi
  case "$common/" in
    "$share"/*) ;;
    *) vm_die "이 git worktree 의 공통 .git($common)이 VM 공유 디렉터리($share) 밖에 있다 — VM 안 git 이 읽지 못한다.
  해결: 공유 디렉터리 안 저장소($share)의 worktree 에서 실행하거나, 저장소 본체에서 실행한다" ;;
  esac
  vm_log "git worktree: VM 에 $share → $VM_GUEST_REPO 링크(.git 파일의 맥 절대 경로를 VM 안에서도 읽게)"
  cmd="{ [ -L $(vm_q "$share") ] || [ ! -e $(vm_q "$share") ]; } && mkdir -p $(vm_q "$(dirname "$share")") && ln -sfn $(vm_q "$VM_GUEST_REPO") $(vm_q "$share")"  # POSIX sh
  vm_ssh sudo -n sh -c "$(vm_q "$cmd")" \
    || vm_die "VM 에 $share → $VM_GUEST_REPO 링크를 만들지 못했다(VM 안 같은 경로에 실제 디렉터리가 있거나 VM 안 무비밀번호 관리자 권한이 없다)"
  [[ "$mode" = virtiofs ]] && return 0
  vm_sync_repo "$common" "$VM_GUEST_REPO${common#"$share"}"
}

vm_remote_script() {  # ---- 25
  local dir="$1" cmd="$2"
  cat <<EOF
exec 9>>$(vm_q "$VM_LOCK_FILE") || exit 1
flock -n 9 || { echo $(vm_q "ERROR: $(vm_lock_busy_msg)") >&2; exit 75; }
cd $(vm_q "$dir") || exit 1
pp=\$PPID
setsid bash -lc $(vm_q "$cmd") 9>&- &
c=\$!
trap 'kill -TERM -- -\$c 2>/dev/null; exit 130' INT TERM HUP
while kill -0 "\$c" 2>/dev/null; do
  if [[ "\$(ps -o ppid= -p \$\$ | tr -d ' ')" != "\$pp" ]]; then
    kill -TERM -- -"\$c" 2>/dev/null; sleep 10; kill -KILL -- -"\$c" 2>/dev/null; exit 129
  fi
  sleep 2
done
wait "\$c"
EOF
}

vm_proxy_if_mac() {
  vm_on_mac || return 0
  vm_preflight || exit 1
  local share here rel dir rc=0 tty=()
  share="$(cd "$(vm_share_dir)" 2>/dev/null && pwd -P || true)"
  here="$(cd "$VM_ROOT" && pwd -P)"
  case "$here/" in
    "$share"/*) [[ -n "$share" ]] || vm_die "VM 공유 디렉터리($(vm_share_dir))가 없다 — README 다시 만들기"; rel="${here#"$share"}" ;;
    *) vm_die "이 저장소($here)가 VM 공유 디렉터리(${share:-$(vm_share_dir)}) 밖에 있다 — VM 안에서 볼 수 없다.
  해결: 공유 디렉터리 안의 저장소에서 실행하거나, VM 을 이 저장소로 다시 만든다(README 다시 만들기)" ;;
  esac
  dir="$VM_GUEST_REPO$rel"
  vm_check_lock
  if vm_repo_is_virtiofs; then
    vm_log "VM $VM_GUEST_REPO 는 VirtioFS 공유 — 동기화 없이 바로 쓴다"
    vm_check_overlays
    vm_prepare_worktree "$here" "$share" virtiofs
  else
    vm_check_share_unbound
    vm_prepare_worktree "$here" "$share"
    vm_sync_repo "$here" "$dir"
  fi
  [[ -t 0 ]] && [[ -t 1 ]] && tty=(-t)
  vm_log "맥에는 컨테이너 런타임이 없다 — VM '$VM_NAME' 안에서 돈다: ssh $VM_SSH_HOST 'cd $dir && $*'"
  vm_retry_agent ssh "${tty[@]}" -o BatchMode=yes -o ServerAliveInterval=30 -o ServerAliveCountMax=4 -o ForwardAgent=no "$VM_SSH_HOST" "$(vm_remote_script "$dir" "$*")" || rc=$?
  exit "$rc"
}

# ---------------------------------------------------------------- ssh 설정 (TASK-64#3)
# ~/.ssh/config 에는 맨 위에 Include 한 줄만 더한다(처음 한 번, 먼저 백업). Host <별칭> 은 ~/.ssh/config.d/<별칭> 에 다시 쓴다.
# 키는 enclave-ssh-queue agent 의 키다(TASK-70#1): IdentityFile 은 공개키(agent 에서 그 키만 고른다, IdentitiesOnly), IdentityAgent 는 그 소켓.
# HostKeyAlias: 호스트 키를 IP 가 아니라 별칭에 묶는다 — DHCP 로 IP 가 바뀌거나 다른 VM 이
# 그 IP 를 받아도 고정된 키와 비교한다(새 VM 을 만들 때 vm-create 가 known_hosts 를 비운다)
vm_write_ssh_config() {
  local ip="$1" dir="$HOME/.ssh" inc_line="Include config.d/$VM_SSH_HOST" cfg="$HOME/.ssh/config" tmp
  mkdir -p "$dir/config.d"; chmod 700 "$dir" "$dir/config.d"
  tmp="$dir/config.d/.$VM_SSH_HOST.tmp"
  cat >"$tmp" <<EOF
# make vm-create·vm-start 가 쓴다(TASK-64#3) — 손으로 고치지 않는다(다시 쓰인다). ~/.ssh/config 의 Include 로 읽힌다.
# VM '$VM_NAME' (게스트 hostname $VM_HOSTNAME, Rocky $VM_OS_VERSION, 커널 $VM_KERNEL_VERSION)
Host $VM_SSH_HOST
  HostName $ip
  User $VM_USER
  IdentityFile "$(vm_tilde "$VM_SSH_PUBKEY")"
  IdentitiesOnly yes
  IdentityAgent "$(vm_tilde "$VM_SSH_AGENT")"
  UserKnownHostsFile "$(vm_tilde "$VM_KNOWN_HOSTS")"
  HostKeyAlias $VM_SSH_HOST
  StrictHostKeyChecking accept-new
  ServerAliveInterval 30
EOF
  chmod 600 "$tmp"; mv "$tmp" "$VM_SSH_CONFIG_FILE"
  if [[ ! -e "$cfg" ]]; then
    printf '%s\n' "$inc_line" >"$cfg"; chmod 600 "$cfg"
    vm_log "$cfg 를 만들었다(Include 한 줄)"
  elif ! grep -qxF "$inc_line" "$cfg"; then
    local bak; bak="$cfg.bak-$VM_SSH_HOST-$(date +%Y%m%d%H%M%S)"
    cp -p "$cfg" "$bak"
    { printf '%s\n' "$inc_line"; cat "$bak"; } >"$cfg"
    vm_log "$cfg 맨 위에 '$inc_line' 한 줄을 더했다(백업: $bak)"
  fi
  vm_log "ssh 설정: Host $VM_SSH_HOST → $ip ($(vm_tilde "$VM_SSH_CONFIG_FILE"))"
}

vm_wait_ip() {
  local deadline ip
  deadline=$(( $(date +%s) + VM_WAIT_TIMEOUT ))
  while :; do
    ip="$(vm_ip)"
    [[ -z "$ip" ]] || { printf '%s' "$ip"; return 0; }
    [[ "$(date +%s)" -lt "$deadline" ]] || return 1
    sleep 2
  done
}

vm_start_checked() {  # ---- 26
  local deadline
  "$UTMCTL" start --hide "$VM_NAME" || true
  deadline=$(( $(date +%s) + ${VM_START_TIMEOUT:-60} ))
  until [[ "$(vm_state)" = started ]]; do
    [[ "$(date +%s)" -lt "$deadline" ]] || vm_die "VM '$VM_NAME' 이 켜지지 않았다(상태: $(vm_state)). 위 utmctl 오류와 UTM 창의 메시지를 본다"
    sleep 2
  done
}

VM_SSH_ERR=""  # ---- 27
vm_wait_ssh() {
  local deadline errf rc=1
  deadline=$(( $(date +%s) + VM_WAIT_TIMEOUT ))
  errf="$(mktemp "${TMPDIR:-/tmp}/vm-ssh-err.XXXXXX")"
  while :; do
    vm_ssh true 2>"$errf" && { rc=0; break; }
    [[ "$(date +%s)" -lt "$deadline" ]] || break
    sleep 3
  done
  VM_SSH_ERR="$(tail -n 3 "$errf")"; rm -f "$errf"
  return "$rc"
}

# 켜진 VM 의 IP 를 읽어 ssh 설정을 쓰고 ssh 가 될 때까지 기다린 뒤 우리 VM 인지 확인한다(TASK-69#3). vm-start·vm-create 가
# vm_start_checked 다음에 부른다 — vm_start_checked 는 UTM 상태만 보고 그때는 ssh 가 아직 안 되므로 신원 확인은 여기서 한다
vm_connect() {
  local ip
  vm_check_agent_key || exit 1
  ip="$(vm_wait_ip)" || vm_die "VM '$VM_NAME' 의 IP 를 ${VM_WAIT_TIMEOUT}초 안에 찾지 못했다(utmctl ip-address·$VM_DHCP_LEASES). UTM 창에서 부팅 화면을 본다"
  vm_write_ssh_config "$ip"
  vm_wait_ssh || vm_die "ssh $VM_SSH_HOST($ip) 가 ${VM_WAIT_TIMEOUT}초 안에 되지 않았다.
$(vm_ssh_fail_hint "$VM_SSH_ERR")"
  vm_verify_identity || exit 1
}

# ---------------------------------------------------------------- make vm-authorize 게스트 스크립트 (TASK-70#4·B3)
# authorize 가 ssh 로 보내 게스트의 bash 가 돌린다. 키는 줄 전체로 비교한다 — 첫 두 필드(종류·본문)가 같은 줄만 같은 키다(CR 은 뗀다)
vm_key_field() { awk -v n="$1" 'NR == 1 { print $n }' <<<"$2"; }

# shellcheck disable=SC2016 # 작은따옴표 안의 $ 는 게스트 셸에서 풀린다
vm_guest_prelude() {  # ---- 28
  printf 'h="$(hostname)"; h="${h%%%%.*}"\n'
  printf '[ "$h" = %s ] || { echo "다른 VM 이다(hostname $h, 기대 %s) — authorized_keys 를 바꾸지 않는다" >&2; exit 3; }\n' "$(vm_q "$VM_HOSTNAME")" "$VM_HOSTNAME"
  cat <<'EOF'
f=~/.ssh/authorized_keys
has_key() { awk -v t="$1" -v b="$2" '{ sub(/\r$/, "") } $1 == t && $2 == b { found = 1 } END { exit !found }' "$3"; }
EOF
}

# 옛 키 세션에서 새 공개키를 없을 때만 더한다(멱등). $1 = 공개키 한 줄
vm_authorize_add_script() {
  printf ': vm-authorize-add\n'; vm_guest_prelude
  printf 't=%s; b=%s; line=%s\n' "$(vm_q "$(vm_key_field 1 "$1")")" "$(vm_q "$(vm_key_field 2 "$1")")" "$(vm_q "$1")"
  cat <<'EOF'
umask 077; mkdir -p ~/.ssh && touch "$f" || exit 1
if has_key "$t" "$b" "$f"; then echo "PRESENT(이미 있다)"; exit 0; fi
if [ -s "$f" ] && [ -n "$(tail -c 1 "$f")" ]; then printf '\n' >>"$f" || exit 1; fi  # POSIX sh — VM 으로 보내는 스크립트
printf '%s\n' "$line" >>"$f" && echo "ADDED(더했다)"
EOF
}

# 새 키 세션에서 옛 키 줄을 지운다. 지운 결과에도 새 키 줄이 있을 때만 바꾼다(잠겨 나가지 않게). $1 = 새 공개키 한 줄, $2 = 옛 공개키 한 줄
vm_authorize_drop_script() {
  printf ': vm-authorize-drop\n'; vm_guest_prelude
  printf 'nt=%s; nb=%s; ot=%s; ob=%s\n' "$(vm_q "$(vm_key_field 1 "$1")")" "$(vm_q "$(vm_key_field 2 "$1")")" \
    "$(vm_q "$(vm_key_field 1 "$2")")" "$(vm_q "$(vm_key_field 2 "$2")")"
  cat <<'EOF'
[[ -f "$f" ]] || { echo "authorized_keys 가 없다 — 바꾸지 않는다" >&2; exit 1; }
tmp="$f.vm-authorize.$$"
awk -v t="$ot" -v b="$ob" '{ l = $0; sub(/\r$/, "", l); split(l, a) } a[1] == t && a[2] == b { next } { print }' "$f" >"$tmp" || { rm -f "$tmp"; exit 1; }
has_key "$nt" "$nb" "$tmp" || { rm -f "$tmp"; echo "지운 결과에 새 키 줄이 없다 — authorized_keys 를 바꾸지 않는다" >&2; exit 1; }
chmod 600 "$tmp" && mv "$tmp" "$f" && echo "DROPPED(옛 키 줄을 지웠다)"
EOF
}

# ---------------------------------------------------------------- make vm-create (TASK-64#1)
vm_sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

vm_qemu_img() {
  if [[ -n "${VM_QEMU_IMG:-}" ]]; then
    [[ -x "$VM_QEMU_IMG" ]] && { echo "$VM_QEMU_IMG"; return 0; }
    return 1
  fi
  command -v qemu-img
}

vm_fetch_image() {
  local name file sums
  name="$(basename "$VM_IMAGE_URL")"; file="$VM_CACHE_DIR/$name"
  mkdir -p "$VM_CACHE_DIR"
  if sums="$(curl -fsSL --retry 3 "$VM_IMAGE_URL.CHECKSUM" 2>/dev/null || curl -fsSL --retry 3 "$(vm_vault_url).CHECKSUM" 2>/dev/null)"; then  # ---- 29
    grep -qF "= $VM_IMAGE_SHA256" <<<"$sums" \
      || vm_die "Rocky CHECKSUM($VM_IMAGE_URL.CHECKSUM)에 고정 sha256($VM_IMAGE_SHA256)이 없다 — 이미지 고정값을 확인한다"
  else
    [[ -f "$file" ]] || vm_die "Rocky CHECKSUM 을 받지 못했다(네트워크): $VM_IMAGE_URL.CHECKSUM"
    vm_warn "Rocky CHECKSUM 을 받지 못해 캐시 이미지를 고정 sha256 으로만 확인한다"
  fi
  if [[ ! -f "$file" ]]; then
    vm_log "이미지 받기: $VM_IMAGE_URL → $file"
    curl -fL --retry 3 -o "$file.part" "$VM_IMAGE_URL" || curl -fL --retry 3 -o "$file.part" "$(vm_vault_url)" \
      || { rm -f "$file.part"; vm_die "이미지를 받지 못했다: $VM_IMAGE_URL"; }
    mv "$file.part" "$file"
  fi
  local got; got="$(vm_sha256 "$file")"
  if [[ "$got" != "$VM_IMAGE_SHA256" ]]; then
    rm -f "$file"
    vm_die "이미지 sha256 이 고정값과 다르다(받은 $got, 고정 $VM_IMAGE_SHA256) — 지웠다. 다시 make vm-create"
  fi
  vm_log "이미지 sha256 확인: $VM_IMAGE_SHA256"
  printf '%s' "$file"
}
vm_vault_url() { printf '%s' "${VM_IMAGE_URL/\/pub\/rocky\//\/vault\/rocky\/}"; }  # ---- 30

vm_render_seed() {
  local dir="$1" pub b64 uid
  pub="$(head -n1 "$VM_SSH_PUBKEY")"; uid="$(id -u)"
  b64="$(base64 <"$VM_INSTALL_SCRIPT" | tr -d '\n')"
  mkdir -p "$dir"
  cat >"$dir/meta-data" <<EOF
instance-id: $VM_NAME-$(date +%Y%m%d%H%M%S)
local-hostname: $VM_HOSTNAME
EOF
  cat >"$dir/user-data" <<EOF  # ---- 31
#cloud-config
# make vm-create 가 만든다(TASK-64#2). 설치는 deploy/rocky/install.sh(AWS Rocky EC2 와 공유)를 seed 에 그대로 넣어 돌린다.
hostname: $VM_HOSTNAME
fqdn: $VM_HOSTNAME
ssh_pwauth: false
users:
  - name: $VM_USER
    uid: $uid
    groups: [wheel]
    shell: /bin/bash
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    lock_passwd: true
    ssh_authorized_keys:
      - $pub
write_files:
  - path: /usr/local/sbin/rocky-install.sh
    permissions: "0755"
    encoding: b64
    content: $b64
runcmd:
  - /usr/local/sbin/rocky-install.sh --profile dev --user $VM_USER --share-tag share --share-path $VM_GUEST_REPO
EOF
}

vm_is_tty() {  # ---- 32
  case "${VM_ASSUME_TTY:-}" in 1) return 0 ;; 0) return 1 ;; esac
  [[ -t 0 ]] && [[ -t 1 ]]
}

vm_create() {
  [[ "$(vm_host_os)" = Darwin ]] || vm_die "make vm-create 는 macOS(UTM)에서만 돈다"
  [[ -x "$UTMCTL" ]] || vm_die "UTM 이 없다($UTMCTL). UTM 을 설치한다(https://mac.getutm.app)"
  local state; state="$(vm_state)"
  if [[ "$state" != absent ]]; then
    vm_die "VM '$VM_NAME' 이 이미 있다(상태: $state) — 만들지 않는다.
  켜기: make vm-start · 상태: make vm-status
  다시 만들기: UTM 에서 '$VM_NAME' 을 삭제한 뒤(VM 안 데이터가 모두 지워진다) make vm-create (README 로컬 개발 환경의 다시 만들기)"
  fi
  local qemu share
  qemu="$(vm_qemu_img)" || vm_die "qemu-img 가 없다(qcow2 → raw 변환, Apple 가상화는 raw 디스크만 쓴다). 설치: brew install qemu"
  for t in hdiutil osascript ssh-keygen curl; do command -v "$t" >/dev/null 2>&1 || vm_die "$t 가 없다"; done
  share="$(cd "$(vm_share_dir)" && pwd -P)"

  vm_check_agent_key || exit 1  # ---- 33

  local image build raw seed
  image="$(vm_fetch_image)" || exit 1
  build="$VM_CACHE_DIR/build"; rm -rf "$build"; mkdir -p "$build"
  raw="$build/$VM_NAME.img"; seed="$build/seed.iso"
  vm_log "qcow2 → raw 변환 + 디스크 $VM_DISK_SIZE ($raw, 희소 파일)"
  "$qemu" convert -f qcow2 -O raw "$image" "$raw"
  "$qemu" resize -f raw "$raw" "$VM_DISK_SIZE" >/dev/null
  vm_render_seed "$build/seed"
  hdiutil makehybrid -iso -joliet -default-volume-name cidata -o "$seed" "$build/seed" >/dev/null

  cat >&2 <<EOF
==> 다음 단계에서 macOS 가 "'터미널'(또는 쓰는 앱)이 'UTM' 을 제어하도록 허용하겠습니까?" 자동화 권한 창을 한 번 띄운다.
    [허용] 을 누른다. 이 프로젝트에서 맥 권한 창이 뜨는 곳은 여기 한 번뿐이다(관리자 비밀번호는 묻지 않는다).
    거절했다면: 시스템 설정 → 개인정보 보호 및 보안 → 자동화 에서 UTM 을 켜고 다시 make vm-create
EOF
  vm_log "UTM 에 VM '$VM_NAME' 만들기(Apple 가상화, ${VM_MEMORY_MIB}MiB, CPU $VM_CPUS, 디스크 $VM_DISK_SIZE, NAT)"
  osascript "$VM_APPLESCRIPT" "$VM_NAME" "$VM_MEMORY_MIB" "$VM_CPUS" "$raw" "$seed" >/dev/null \
    || vm_die "UTM 에 VM 을 만들지 못했다(osascript). 자동화 권한을 거절했다면 위 안내대로 허용하고 다시 make vm-create"
  printf '%s\n' "$share" >"$VM_CACHE_DIR/share-dir"
  rm -f "$raw" "$VM_KNOWN_HOSTS"

  vm_log "VM 시작 — 처음 부팅은 cloud-init 이 패키지를 설치해서 10분쯤 걸린다"
  vm_start_checked
  vm_connect
  vm_log "cloud-init 완료 대기(설치 로그: VM 안 /var/log/cloud-init-output.log)"
  local ci_rc=0
  vm_ssh sudo -n timeout "$VM_CLOUD_INIT_TIMEOUT" cloud-init status --wait >/dev/null || ci_rc=$?  # ---- 34
  if [[ "$ci_rc" = 124 ]]; then
    vm_ssh sudo -n cloud-init status --long >&2 || true
    vm_die "cloud-init 이 $((VM_CLOUD_INIT_TIMEOUT / 60))분 안에 끝나지 않았다(시간 초과) — VM 안 /var/log/cloud-init-output.log 에서 멈춘 단계를 본다.
  아직 설치 중이면 ssh $VM_SSH_HOST 'sudo cloud-init status --wait' 로 이어서 기다릴 수 있다. 실패면 고친 뒤 다시 만든다(README 다시 만들기)"
  elif [[ "$ci_rc" != 0 ]]; then
    vm_ssh sudo -n cloud-init status --long >&2 || true
    vm_die "cloud-init 이 실패했다 — 위 상태와 VM 안 /var/log/cloud-init-output.log 를 본다. 고친 뒤 다시 만든다(README 다시 만들기)"
  fi
  vm_log "완료: ssh $VM_SSH_HOST · make vm-status · make test(맥에서 실행해도 VM 안에서 돈다)"
}

# ======== 노트 ========
# 1 VM_GUEST_SHARE_STAGE
#   설명: VirtioFS 태그(share)를 여기에 마운트하고, 그 안의 저장소 디렉터리를 /repo 로 bind 한다(deploy/rocky/install.sh dev_share_setup).
#   공유 루트 배치가 백엔드마다 달라 바로 /repo 에 붙이지 않는다.
# 2 VM_SSH_PUBKEY
#   설명: VM 접속 키는 enclave-ssh-queue 의 키 ai-sign-claude-code(Secure Enclave, 서명 승인은 enclave-ssh-queue 정책)다(TASK-80, 그 전 TASK-70 은 Secretive). 개인키는 맥 밖·파일로 나오지 않고 공개키만 파일로 있다.
#   ssh 설정의 IdentityFile·seed 의 ssh_authorized_keys·agent 확인의 지문이 모두 이 파일에서 온다. 다른 키(예: ai-sign-antigravity)는 이 변수로 바꾼다.
#   관련: TASK-70
# 3 VM_SSH_AGENT
#   설명: 결정(TASK-70, 소켓은 TASK-80 에서 enclave-ssh-queue 로): 기본값은 agent 소켓 경로이고(경로에 빈칸이 있어 설정에는 따옴표로 쓴다) SSH_AUTH_SOCK 을 따르지 않는다. 생성 ssh 설정에 IdentityAgent 로 박히므로
#   SSH_AUTH_SOCK 이 없거나 다른 곳(커밋 훅·다른 터미널·IDE)에서도 같은 agent 에 묻는다. IdentityAgent 가 없을 때 훅 환경의 ssh 는 agent 를
#   못 찾고 .pub 를 개인키로 읽으려다 "bad permissions" 로 실패했다(2026-11-29). 다른 agent 는 VM_SSH_AGENT=<소켓> 으로 덮는다.
# 4 VM 안 실행 잠금
#   설명: 두 실행이 동시에 돌면 뒤 실행의 rsync --delete 가 앞 실행의 gradle 아래에서 /repo 를 바꾼다. 그래서 rsync 와 원격 명령이 같은 파일을 잡는다.
# 5 VM_REINSTALL_CMD
#   설명: 공유를 나중에 붙였을 때 VM 로컬 bind 를 설정하는 명령이다. cloud-init runcmd 와 같은 인자이고 설치 스크립트는 VM 안 /usr/local/sbin 에 남아 있다.
# 6 고정 이미지
#   설명: Rocky Linux 9 aarch64 GenericCloud(cloud-init 내장). 버전 디렉터리(9.8)로 고정하고, 다음 마이너가 나와 vault 로 옮겨지면 거기서 받는다.
#   sha256 은 Rocky 의 CHECKSUM 파일 값이다 — 받은 뒤 이 값과 비교하고, CHECKSUM 에도 이 값이 있는지 본다.
# 7 hostname 형식 검사
#   설명: DNS 이름 한 마디(63자 이내, 영소문자·숫자·하이픈)여야 cloud-init·DHCP 가 그대로 쓴다. 서비스·버전을 길게 바꿔 넘으면 source 때 바로 실패한다.
# 8 vm_on_mac
#   설명: 맥이고 VM_PROXY 가 0 이 아닐 때만 참이다. 다른 컨테이너 런타임이 있는 맥은 VM_PROXY=0 으로 VM 을 쓰지 않는다.
# 9 vm_share_dir
#   설명: 맥 쪽 공유 디렉터리다. VM_SHARE_DIR 이 우선이고, 없으면 make vm-create 때 캐시에 기록한 값, 그것도 없으면 이 저장소다.
#   VM 안 상대 경로는 이 디렉터리 기준으로 계산한다.
# 10 vm_state
#   설명: started | stopped | starting | paused | ... | absent 중 하나를 낸다. VM 이 없거나 utmctl(UTM)이 없으면 absent 다.
# 11 vm_ssh keepalive · agent 응답 끊김 재시도
#   설명: ServerAlive 15초 × 4 로 연결이 끊기면 1분 안에 알아챈다. 오래 걸리는 cloud-init 대기 등이 끝없이 매달리지 않게 한다. BatchMode 라 암호를 묻지 않는다.
#   vm_retry_agent: agent(당시 Secretive)는 가끔 짧게 읽혀 "sign_and_send_pubkey: signing failed ... communication with agent failed" 로 서명에 실패한다
#   (2026-11-30 make k8s-stop 실측 — 몇 초 뒤 다시 하면 된다). enclave-ssh-queue 로 바꾼 뒤(TASK-80)에도 같은 문구면 같게 다시 한다. vm_ssh·신원 확인(vm_verify_identity 는 vm_ssh)·프록시의 ssh·rsync 가 같이 쓴다.
#   다시 하는 조건은 넷 다일 때뿐이다: 종료 코드 255(ssh 자신의 실패), 표준 오류 앞 4줄(ssh 의 post-quantum 경고 ** 줄은 빼고)에 그 문구와
#   "Permission denied (publickey" 가 함께 — 인증 단계에서 끝났다, agent refused operation 이 없음. 터미널 없이 돌면 원격 명령의 표준 오류도
#   같은 파일에 쌓이므로, 원격 명령이 그 문구를 낸 뒤 연결이 255 로 끊긴 경우를 다시 돌리지 않게 앞 몇 줄·인증 거부 문구까지 본다(TASK-36 리뷰).
#   임시 파일은 RETURN 트랩으로 지운다. 다시 돌려도 원격 명령이 두 번 돌지 않는 이유: agent 는 인증
#   (공개키 서명)에만 쓰이고 ForwardAgent=no 라 세션이 열린 뒤에는 agent 에 묻지 않는다 — 그 문구가 나왔다면 인증 단계에서 실패해 세션이
#   열리지 않았고 원격 명령은 시작되지 않았다. 원격 명령이 같은 문구를 출력해도 종료 코드가 255 가 아니면 다시 하지 않는다.
#   agent refused operation(맥 잠금 화면 — 다시 해도 같다)·그 밖의 오류는 다시 하지 않고 그대로 실패한다(fail-closed, 안내는 vm_ssh_fail_hint).
#   표준 오류는 tee 로 그대로 흘려 보낸다(호출자의 2> 리다이렉트·프록시의 긴 출력이 그대로). 최대 VM_SSH_RETRIES(기본 2)번,
#   VM_SSH_RETRY_DELAY(기본 3)초 간격. ssh 는 세션 채널이 열린 뒤에야 stdin 을 읽으므로 인증 실패 뒤 다시 해도 입력을 잃지 않는다.
#   관련: TASK-36#8, TASK-70#B1
# 12 vm_agent_key_problem
#   설명: 공개키 파일 → 지문(ssh-keygen -lf) → agent(SSH_AUTH_SOCK=VM_SSH_AGENT 의 ssh-add -l)에 그 지문이 있는지 차례로 본다.
#   ssh-add 종료 코드 2 이상은 소켓에 닿지 못한 것(agent 꺼짐·경로 다름), 1 은 키가 없는 것이다. 문제마다 이유와 같은 해결 안내를 낸다.
#   관련: TASK-70#2, TASK-70#B1
# 13 agent 확인 캐시
#   설명: 한 번 확인되면 같은 셸 안의 다음 확인(vm_connect 다음 vm_verify_identity 등)은 ssh-add 를 다시 부르지 않는다.
#   확인 실패는 캐시하지 않는다. vm_ssh_fail_hint 는 캐시 없이 다시 본다(ssh 가 실패한 그 순간의 원인).
# 14 ssh 설정 일치 확인
#   설명: ssh -G 로 ssh 가 이 별칭에 실제로 쓸 identityagent·identityfile 을 읽어 VM_SSH_AGENT·VM_SSH_PUBKEY 와 비교한다. ssh -G 는 접속하지 않는다.
#   identityagent 는 ~ 를 풀어 보이고 identityfile 은 적힌 그대로(~ 포함) 보이므로 둘 다 ~ 를 HOME 으로 풀어 비교한다. 다르면(옛 TASK-69 설정,
#   VM_SSH_PUBKEY·VM_SSH_AGENT 를 바꾸고 설정은 그대로 등) make vm-start 를 안내하고 실패한다. 설정을 쓰는 vm-start·vm-create·authorize 는
#   먼저 다시 쓰고 나서 이 확인(vm_verify_identity)을 지난다.
#   관련: TASK-70#2, TASK-70#B1
# 15 vm_tilde
#   설명: $HOME 아래 경로를 ~/ 로 줄인다. ssh 설정에 쓰는 경로와 안내 문구가 사용자마다 다른 절대 경로를 담지 않게 한다.
# 16 vm_mac_free_mib
#   설명: vm_stat 의 free + inactive + speculative 페이지를 페이지 크기로 곱해 MiB 로 낸다. inactive 도 곧 돌려받을 수 있어 여유로 센다.
# 17 vm_q
#   설명: 작은따옴표로 감싸 셸 한 단어로 인용한다. 안의 ' 는 '\'' 로 바꿔 ssh 원격 명령에 경로를 안전하게 싣는다.
# 18 VM_OVERLAY_DIRS
#   설명: VM 로컬 bind 로 덮는 디렉터리다. deploy/rocky/install.sh 와 같은 목록이어야 하고, rsync 도 이것들을 동기화에서 뺀다.
# 19 vm_repo_is_virtiofs
#   설명: /repo 는 /mnt/share 안 저장소 디렉터리의 bind 라 findmnt 에 SOURCE share[/<폴더>], FSTYPE virtiofs 로 보인다.
#   stat -f 는 virtiofs 를 fuseblk 로 보고해서 쓰지 않는다(2026-10-29 실측).
# 20 vm_check_share_unbound
#   설명: rsync 방식으로 갈 때 VM 쪽 상태를 본다. 공유가 /mnt/share 에만 붙어 있으면(VM 을 만든 뒤에 붙였거나, 하위 디렉터리가 여럿이라
#   설치 스크립트가 bind 하지 못했다) rsync 로 계속하되 재실행 명령을 안내한다. /repo 를 쓸 수 없으면(공유가 빠진 뒤 root 소유 마운트 지점만
#   남았다) rsync 가 권한 오류로 실패하기 전에 이유와 해결을 알리고 멈춘다.
# 21 vm_check_overlays
#   설명: VM 을 만든 뒤 VirtioFS 공유를 붙이면 install.sh 의 bind 덮기가 없어 맥의 node_modules(darwin)·빌드 산출물과 섞인다.
#   빠진 덮기를 경고하고 재실행 명령을 알려 주되 실행은 계속한다.
# 22 rsync 의 VM 쪽 잠금
#   설명: --rsync-path 로 VM 쪽 rsync 도 같은 잠금을 -n 으로 잡는다. 다른 실행이 잡고 있으면 기다리지 않고 실패해, 실행 중인 테스트 아래에서 파일을 바꾸지 않는다.
# 23 vm_check_lock
#   설명: rsync 전에 잠금이 비어 있는지 먼저 본다. 잡혀 있으면(75) 아무것도 바꾸지 않고 실패하고, 0·75 가 아닌 코드(파일을 못 연다 등)도 실패로 본다.
# 24 vm_prepare_worktree
#   설명: worktree 의 .git 은 "gitdir: <맥 절대 경로>/.git/worktrees/<이름>" 파일이고, 그 디렉터리의 gitdir 도 맥 경로를 가리킨다.
#   파일을 고치는 대신 VM 에 같은 맥 경로를 /repo 로 가는 심볼릭 링크로 만든다(VirtioFS 공유에서도 맥 파일을 건드리지 않고 된다).
#   rsync 방식이면 공통 .git 도 VM 의 같은 상대 위치에 맞춘다(저장소 본체 동기화는 .claude/worktrees 를 빼서 서로 지우지 않는다).
#   $3=virtiofs 면 링크만 만든다.
# 25 vm_remote_script
#   설명: sshd 가 사용자 셸 bash -c 로 돌릴 스크립트를 만든다. 가상 터미널(ssh -tt)을 쓰지 않아 stdout/stderr·줄바꿈이 그대로다.
#    - 잠금: fd 9 로 $VM_LOCK_FILE 을 -n 으로 잡는다. 잡혀 있으면 75 로 바로 실패. 명령에는 fd 9 를 넘기지 않는다(오래 사는 자식이 잠금을 쥐지 않게)
#    - 감시: 명령은 setsid 로 새 프로세스 그룹. 부모(sshd)가 바뀌면 = ssh 가 끊겼으면(호출자 취소·시간 초과) 그룹 전체에 TERM(10초 뒤 KILL).
#      Ctrl-C(ssh -t)·TERM·HUP 도 그룹에 전한다. 끝나면 명령의 종료 코드로 끝난다
# 26 vm_start_checked
#   설명: utmctl start 는 UTM 이 디스크·ISO 를 열지 못해도 0 으로 끝날 때가 있다. 상태가 started 가 될 때까지만 짧게 기다리고, 아니면 UTM 오류를 보라고 실패한다.
# 27 VM_SSH_ERR
#   설명: vm_wait_ssh 가 마지막 ssh 표준 오류를 여기 남긴다. 호출자가 vm_ssh_fail_hint 로 키 암호·부팅 같은 원인별 안내를 고를 때 쓴다.
# 28 게스트 스크립트 앞부분
#   설명: 게스트 hostname 이 우리 VM 이 아니면 3 으로 끝나 authorized_keys 를 건드리지 않는다. has_key 는 줄 끝 CR 을 떼고 첫 두 필드(종류·본문)가
#   같은 줄이 있는지 본다 — 본문 글자가 다른 줄의 주석에 들어 있어도 같은 키로 보지 않는다. 더하기는 파일 끝에 줄바꿈이 없으면 먼저 하나 넣는다
#   (없으면 마지막 줄에 붙어 두 키가 모두 깨지고, 다시 돌려도 PRESENT 로 보였다 — TASK-70 리뷰). 지우기는 옛 키 줄만 빼고 나머지는 그대로 둔다.
#   관련: TASK-70#4, TASK-70#B3
# 29 CHECKSUM 대조
#   설명: Rocky 의 CHECKSUM 에 고정값이 있는지 본다 — 고정값을 잘못 적었으면 여기서 드러난다. pub 이 없으면 vault 를 보고, 오프라인이면 캐시의 고정값 비교만 한다.
# 30 vm_vault_url
#   설명: pub/rocky/9.8 → vault/rocky/9.8 로 바꾼다. 다음 마이너가 나오면 옛 버전 이미지는 vault 로 옮겨진다.
# 31 cloud-init user-data
#   설명: 사용자 uid 를 맥 사용자와 같게 둔다. VirtioFS 공유의 파일 주인이 맥 uid 로 보여서, 같아야 VM 안에서 저장소에 쓸 수 있다.
# 32 vm_is_tty
#   설명: 옛 키 암호를 물을 터미널(stdin·stdout)이 있는지 본다. make vm-authorize 가 옛 파일 키로 들어가야 할 때만 쓴다 — 커밋 훅처럼
#   터미널이 없으면 들어가지 않고 맥 터미널에서 돌릴 명령을 안내한다. 테스트는 VM_ASSUME_TTY(1/0)로 정한다.
# 33 파일 개인키를 만들지 않는다
#   설명: TASK-69 는 여기서 암호 있는 파일 키를 만들고 맥 키체인에 암호를 저장했다. 그때 맥의 agent 는 Secretive 라 파일 키를 받지 않아
#   BatchMode ssh 가 수시로 실패했다(2026-11-29 진단). 이제 키는 agent 의 것(TASK-80 부터 enclave-ssh-queue)을 쓰고 VM 접속용 파일 개인키는 만들지 않는다(TASK-70#B2).
#   seed 에는 그 공개키를 넣는다. 이미지 받기·VM 만들기 전에 agent 키부터 확인한다.
#   관련: TASK-70#3, TASK-69#B2
# 34 cloud-init 완료 대기
#   설명: cloud-init status 는 VM 안 root 만 읽을 수 있어(/run/cloud-init) VM 안 사용자의 NOPASSWD 권한으로 부른다(맥 권한이 아니다).
#   VM 안 timeout 으로 제한한다(기본 20분) — 설치가 멈춰도 끝없이 기다리지 않는다. 연결이 끊기면 vm_ssh keepalive 가 알아챈다.
