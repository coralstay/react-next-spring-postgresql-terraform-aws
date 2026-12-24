#!/usr/bin/env bash
# ---
# title: vm
# description: make vm-* 진입점 — Rocky 개발 VM 생성(이미 있으면 거부)·시작·정지·상태·ssh·ssh 설정·사전 검사·VM 안 명령 실행. 시작·상태·ssh 는 게스트 hostname 이 다르면 실패하고, 상태는 게스트 버전이 이름과 다르면 경고. authorize 는 기존 VM 에 enclave-ssh-queue 공개키를 넣고 BatchMode 를 확인한 뒤에만 옛 키 줄을 지운다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2026-12-24'
# ---
# [설계 메모] Rocky 개발 VM(UTM, $VM_NAME = board-rocky9.8-…) (TASK-64). make vm-* 가 부른다. 공통 함수·이름 규칙(TASK-69)은 scripts/_vm.sh.
#   create      이미지 받기(sha256)·raw 변환·seed ISO·AppleScript 로 UTM VM 생성 → 시작 → ssh 설정 → cloud-init 완료 대기.
#               이미 있으면 거부한다. 맥 권한 창(UTM 자동화 허용)이 뜨는 유일한 단계 — 실행 전에 안내한다(B1)
#   start       켜고(이미 켜져 있으면 그대로) IP 를 읽어 ~/.ssh/config.d/$VM_SSH_HOST 를 다시 쓰고 ssh 가 될 때까지 기다린 뒤
#               게스트 hostname 이 우리 VM 인지 확인한다(TASK-69#3 — 다르면 실패). 맥 hosts 파일의 board.local 이 VM IP 와 다르면
#               직접 칠 갱신 명령을 안내한다(TASK-36#10, scripts/_hosts.sh — 고치지는 않는다, 실패하지 않는다)
#   stop        게스트에 종료를 요청한다(utmctl stop --request). 시간 안에 안 꺼지면 강제 종료
#   status      상태·IP·메모리(VM·맥)·게스트 OS·커널 버전(이름의 버전과 다르면 경고, TASK-69#4). 다른 VM 이면 실패
#   ssh [명령]  ssh $VM_SSH_HOST(신원 확인 뒤). 꺼져 있으면 켜지 않고 make vm-start 를 안내한다(B2)
#   ssh-config  켜진 VM 의 IP 로 ssh 설정만 다시 쓴다
#   authorize [--drop-old]  기존 VM(옛 파일 키로 만든)에 enclave-ssh-queue 공개키(VM_SSH_PUBKEY)를 넣는다(TASK-70#4): ssh 설정을 새 형식으로 쓰고,
#               새 키로 BatchMode 가 이미 되면 건너뛴다. 안 되면 맥 터미널에서 옛 파일 키로 대화형 ssh(암호 입력) → 없을 때만 더한다.
#               그 뒤 BatchMode 로 확인하고, --drop-old 면 확인이 성공한 뒤에만 옛 키 줄을 지운다(B3)
#   preflight   사전 검사(B2) — 테스트·k8s 진입점이 부르는 것과 같다
#   run <명령>  맥에서 VM 안의 <명령>(사전 검사 포함). Makefile 의 backend-test·backend-build 가 on-mac 일 때 부른다
#   on-mac      맥에서 VM 을 쓰는 경우 0
set -euo pipefail

# shellcheck source=scripts/_vm.sh
source "$(dirname "${BASH_SOURCE[0]}")/_vm.sh"
# shellcheck source=scripts/_hosts.sh
source "$(dirname "${BASH_SOURCE[0]}")/_hosts.sh"

cmd_start() {
  local state; state="$(vm_state)"
  [ "$state" = absent ] || vm_check_agent_key || exit 1  # ---- 1
  case "$state" in
    absent) vm_die "$(vm_not_running_msg absent)" ;;
    started) ;;
    *) vm_log "VM '$VM_NAME' 시작(상태: $state)"; vm_start_checked ;;
  esac
  vm_connect
  hosts_check "$(vm_ip)" || true
  vm_log "준비됐다: ssh $VM_SSH_HOST · 끄기: make vm-stop"
}

cmd_stop() {
  local state deadline; state="$(vm_state)"
  if [ "$state" != started ]; then vm_log "VM '$VM_NAME' 은 켜져 있지 않다(상태: $state)"; return 0; fi
  vm_log "VM '$VM_NAME' 에 종료 요청(게스트 OS 정상 종료)"
  "$UTMCTL" stop --hide "$VM_NAME" --request
  deadline=$(( $(date +%s) + ${VM_STOP_TIMEOUT:-90} ))
  while [ "$(vm_state)" = started ] || [ "$(vm_state)" = stopping ]; do
    if [ "$(date +%s)" -ge "$deadline" ]; then
      vm_warn "${VM_STOP_TIMEOUT:-90}초 안에 꺼지지 않아 강제로 끈다"
      "$UTMCTL" stop --hide "$VM_NAME" --force
      break
    fi
    sleep 2
  done
  vm_log "꺼졌다(메모리 회수). 다시: make vm-start"
}

# 게스트 OS·커널 버전이 이름의 버전(VM_OS_VERSION·VM_KERNEL_VERSION)과 같은지(TASK-69#4). dnf 로 커널이 바뀌면 이름이 낡는다 — 경고만 한다.
# OS 는 /etc/rocky-release("Rocky Linux release 9.8 (…)"), 없으면 /etc/os-release 의 VERSION_ID. 커널은 uname -r 이 VM_KERNEL_VERSION 으로
# 시작하는지(뒤에 .el9_8.aarch64 같은 꼬리 — 5.14.0-687.10.11 을 같다고 보지 않게 바로 다음 글자는 점)
cmd_status_versions() {
  local rel os kernel
  rel="$(vm_ssh 'cat /etc/rocky-release 2>/dev/null || cat /etc/os-release' 2>/dev/null || true)"
  os="$(sed -nE 's/.*release ([0-9]+(\.[0-9]+)*).*/\1/p' <<<"$rel" | head -n1)"
  [ -n "$os" ] || os="$(sed -nE 's/^VERSION_ID="?([0-9.]+)"?.*/\1/p' <<<"$rel" | head -n1)"
  kernel="$(vm_ssh uname -r 2>/dev/null | tr -d '[:space:]' || true)"
  echo "  게스트: Rocky ${os:-?} · 커널 ${kernel:-?} (이름: Rocky $VM_OS_VERSION · 커널 $VM_KERNEL_VERSION)"
  if [ "$os" != "$VM_OS_VERSION" ]; then
    vm_warn "게스트 OS 버전 ${os:-(읽지 못함)} 이 VM 이름의 버전 $VM_OS_VERSION 과 다르다 — 이름(VM_OS_VERSION, scripts/_vm.sh)이 낡았다"
  fi
  case "$kernel" in
    "$VM_KERNEL_VERSION" | "$VM_KERNEL_VERSION".*) ;;
    *) vm_warn "게스트 커널 ${kernel:-(읽지 못함)} 이 VM 이름의 커널 $VM_KERNEL_VERSION 과 다르다(dnf 로 커널이 바뀌었다?) — 이름(VM_KERNEL_VERSION, scripts/_vm.sh)이 낡았다" ;;
  esac
}

cmd_status() {
  local state ip kb mac; state="$(vm_state)"
  if [ "$state" = absent ]; then echo "VM '$VM_NAME': 없다 — make vm-create"; return 0; fi
  echo "VM '$VM_NAME': $state (설정 ${VM_MEMORY_MIB} MiB, CPU $VM_CPUS)"
  mac="$(vm_mac_free_mib)"
  if [ "$state" = started ]; then
    ip="$(vm_ip)"; echo "  IP: ${ip:-(모름)} (게스트 hostname $VM_HOSTNAME)"
    # 다른 VM 의 메모리·버전을 우리 것처럼 보이지 않는다(TASK-69#B1). ssh 가 안 될 때(부팅 중·키 암호 없음)도 여기서 원인별 안내와 함께 실패한다
    vm_verify_identity || { echo "  맥 여유 메모리: ${mac:-?} MiB"; return 1; }
    kb="$(vm_ssh awk "'/^(MemTotal|MemAvailable):/ { printf \"%s \", int(\$2 / 1024) }'" /proc/meminfo 2>/dev/null || true)"
    read -r total avail <<<"$kb"
    echo "  VM 메모리: 전체 ${total:-?} MiB, 사용 가능 ${avail:-?} MiB"
    cmd_status_versions
    hosts_check "$ip" || true
  fi
  echo "  맥 여유 메모리: ${mac:-?} MiB"
}

cmd_ssh() {
  local state; state="$(vm_state)"
  [ "$state" = started ] || vm_die "$(vm_not_running_msg "$state")"
  vm_verify_identity || exit 1
  exec ssh "$VM_SSH_HOST" "$@"
}

cmd_ssh_config() {
  local state ip; state="$(vm_state)"
  [ "$state" = started ] || vm_die "$(vm_not_running_msg "$state")"
  ip="$(vm_ip)"
  [ -n "$ip" ] || vm_die "VM '$VM_NAME' 의 IP 를 찾지 못했다(utmctl ip-address·$VM_DHCP_LEASES)"
  vm_write_ssh_config "$ip"
}

# 새 키로 BatchMode 접속이 되는지 조용히 본다: 0 = 우리 VM 에 들어갔다, 1 = ssh 가 안 된다(VM_PROBE_ERR 에 ssh 오류), 2 = 다른 VM
VM_PROBE_GOT=""
VM_PROBE_ERR=""
vm_new_key_probe() {
  local got errf rc=0
  errf="$(mktemp "${TMPDIR:-/tmp}/vm-ssh-err.XXXXXX")"
  got="$(vm_ssh hostname 2>"$errf")" || rc=1
  VM_PROBE_ERR="$(tail -n 3 "$errf")"; rm -f "$errf"
  [ "$rc" = 0 ] || return 1
  got="$(printf '%s' "$got" | tr -d '[:space:]')"; got="${got%%.*}"
  [ -n "$got" ] || return 1
  [ "$got" = "$VM_HOSTNAME" ] || { VM_PROBE_GOT="$got"; return 2; }
}

# authorize 가 ssh 설정의 키를 바꾸면 분명히 알린다 — 이후 모든 VM 명령이 그 키를 쓴다
vm_warn_key_change() {  # ---- 2
  local cur want
  cur="$(ssh -G "$VM_SSH_HOST" 2>/dev/null | awk '$1 == "identityfile" { sub(/^identityfile /, ""); print; exit }' || true)"
  want="$(vm_tilde "$VM_SSH_PUBKEY")"
  if [ "$VM_SSH_PUBKEY" != "$VM_SSH_PUBKEY_DEFAULT" ] || { [ -n "$cur" ] && [ "${cur/#\~/$HOME}" != "$VM_SSH_PUBKEY" ]; }; then
    vm_warn "ssh 설정의 키를 바꾼다: $(vm_tilde "$VM_SSH_CONFIG_FILE") 의 IdentityFile ${cur:-(없음)} → $want (VM_SSH_PUBKEY) 로 다시 쓴다.
  이후 make test 등 모든 VM 명령이 이 키를 쓴다. 기본 키($(vm_tilde "$VM_SSH_PUBKEY_DEFAULT"))로 돌리려면 VM_SSH_PUBKEY 없이 make vm-start"
  fi
}

cmd_authorize() {
  local drop=0 state ip line old_line="" rc=0 out
  case "$#:${1:-}" in
    0:) ;;
    1:--drop-old) drop=1 ;;
    *) echo "사용: $0 authorize [--drop-old]" >&2; exit 2 ;;
  esac
  state="$(vm_state)"
  [ "$state" = started ] || vm_die "$(vm_not_running_msg "$state")"
  vm_check_agent_key || exit 1
  line="$(head -n1 "$VM_SSH_PUBKEY" | tr -d '\r')"
  if [ "$drop" = 1 ]; then
    [ -f "$VM_SSH_OLD_KEY.pub" ] && old_line="$(head -n1 "$VM_SSH_OLD_KEY.pub" | tr -d '\r')"
    [ -n "$(vm_key_field 2 "$old_line")" ] || vm_die "--drop-old: 옛 공개키 $(vm_tilde "$VM_SSH_OLD_KEY.pub") 가 없어 VM 에서 지울 줄을 알 수 없다 — 아무것도 지우지 않는다. 옛 줄은 VM 의 ~/.ssh/authorized_keys 에서 직접 지운다"
    [ "$(vm_key_field 2 "$old_line")" != "$(vm_key_field 2 "$line")" ] || vm_die "--drop-old: 옛 키와 새 키가 같다($(vm_tilde "$VM_SSH_OLD_KEY.pub")) — 지우지 않는다"
  fi
  ip="$(vm_ip)"
  [ -n "$ip" ] || vm_die "VM '$VM_NAME' 의 IP 를 찾지 못했다(utmctl ip-address·$VM_DHCP_LEASES)"
  vm_warn_key_change
  vm_write_ssh_config "$ip"
  vm_new_key_probe || rc=$?
  case "$rc" in
    0) vm_log "새 키 $(vm_tilde "$VM_SSH_PUBKEY") 가 이미 VM authorized_keys 에 있다(BatchMode 로 들어간다) — 옛 키 없이 건너뛴다" ;;
    2) vm_die "ssh $VM_SSH_HOST 가 다른 VM 에 닿았다: 기대 hostname $VM_HOSTNAME, 실제 $VM_PROBE_GOT — 아무것도 바꾸지 않는다. 해결: make vm-start (IP 를 다시 읽는다)" ;;
    *)
      case "$VM_PROBE_ERR" in
        *"Permission denied"*) ;;  # ---- 3
        *) vm_die "새 키로 ssh $VM_SSH_HOST 를 확인하지 못했는데 키가 거부된 것이 아니다 — 옛 키로 넘어가지 않는다.
$(vm_ssh_fail_hint "$VM_PROBE_ERR")" ;;
      esac
      [ -f "$VM_SSH_OLD_KEY" ] || vm_die "새 키로 들어가지 못했고 옛 파일 키 $(vm_tilde "$VM_SSH_OLD_KEY") 도 없다 — 스크립트로 공개키를 넣을 수 없다.
  해결: UTM 창의 VM 콘솔에서 $VM_USER 로 로그인해 이 한 줄을 ~/.ssh/authorized_keys 에 더한 뒤 다시 make vm-authorize:
    $line"
      vm_is_tty || vm_die "새 키가 VM 에 없어 옛 파일 키 $(vm_tilde "$VM_SSH_OLD_KEY") 로 한 번 들어가야 하는데, 옛 키 암호를 물을 터미널이 없다(커밋 훅·파이프).
  해결: 맥 터미널에서 직접 make vm-authorize  (옛 키 암호를 한 번 입력한다)"
      vm_log "옛 파일 키 $(vm_tilde "$VM_SSH_OLD_KEY") 로 대화형 ssh — 옛 키 암호를 묻는다. 새 공개키가 없을 때만 더한다"
      out="$(ssh -o IdentitiesOnly=yes -i "$VM_SSH_OLD_KEY" "$VM_SSH_HOST" "$(vm_authorize_add_script "$line")")" \
        || vm_die "옛 키로 새 공개키를 더하지 못했다(ssh -i $(vm_tilde "$VM_SSH_OLD_KEY")) — 옛 키 줄은 그대로다"
      vm_log "VM authorized_keys: $out" ;;
  esac
  vm_verify_identity || vm_die "새 키 BatchMode 확인이 실패했다 — 옛 키 줄은 그대로 둔다(TASK-70#B3)"  # ---- 4
  vm_log "확인: ssh -o BatchMode=yes $VM_SSH_HOST hostname → $VM_HOSTNAME (enclave-ssh-queue 키 $(vm_tilde "$VM_SSH_PUBKEY"), 암호 입력 없이)"
  if [ "$drop" = 0 ]; then
    vm_log "VM 의 옛 파일 키 줄은 남겼다. 지우려면(새 키 확인 뒤에만 지운다): make vm-authorize DROP_OLD=1"
    return 0
  fi
  out="$(vm_ssh "$(vm_authorize_drop_script "$line" "$old_line")")" || vm_die "VM 에서 옛 키 줄을 지우지 못했다 — authorized_keys 는 그대로다"
  vm_log "VM authorized_keys: $out. 맥의 옛 키 파일 $(vm_tilde "$VM_SSH_OLD_KEY")* 는 직접 지운다(README 로컬 개발 환경)"
}

case "${1:-}" in
  create) vm_create ;;
  start) cmd_start ;;
  stop) cmd_stop ;;
  status) cmd_status ;;
  ssh) shift; cmd_ssh "$@" ;;
  ssh-config) cmd_ssh_config ;;
  authorize) shift; cmd_authorize "$@" ;;
  preflight) vm_preflight ;;
  run) shift; vm_on_mac || vm_die "vm.sh run 은 맥에서만 쓴다(리눅스에서는 명령을 그대로 실행한다)"; vm_proxy_if_mac "$*" ;;
  on-mac) vm_on_mac ;;
  *) echo "사용: $0 create|start|stop|status|ssh [명령]|ssh-config|authorize [--drop-old]|preflight|run <명령>|on-mac" >&2; exit 2 ;;
esac

# ======== 노트 ========
# 1 vm-start 의 agent 확인
#   설명: VM 을 켜기(utmctl start) 전에 agent 키부터 본다 — 키가 없으면 켜도 ssh 대기에서 시간만 쓰고 실패한다(TASK-70#B1).
#   VM 이 없으면(absent) 키와 상관없이 make vm-create 안내가 먼저다.
#   관련: TASK-70#2
# 2 키를 바꾼다는 알림
#   설명: ssh 설정은 하나라 authorize 를 다른 키(VM_SSH_PUBKEY, 예: ai-sign-antigravity)로 돌리면 그 키로 다시 쓰이고 make test 등 모든 VM 명령이
#   그 키를 쓴다. 기본 키가 아니거나 지금 설정(ssh -G 의 identityfile)과 다르면 쓰기 전에 경고한다.
# 3 옛 키로 넘어가는 조건
#   설명: 새 키 접속 실패가 Permission denied(VM 에 새 공개키가 없다)일 때만 옛 키로 들어간다. 연결 거부·시간 초과·이름 풀이 실패는 키 문제가
#   아니라 옛 키로도 안 되므로 부팅·IP 안내(vm_ssh_fail_hint)를 내고 멈춘다.
#   관련: TASK-70#4
# 4 옛 키 제거는 확인 뒤에만
#   설명: 새 키 BatchMode 확인(vm_verify_identity: agent 키·hostname)이 실패하면 여기서 멈춰 --drop-old 여도 옛 키 줄을 지우지 않는다.
#   지우는 일도 새 키 세션에서 하고, 지운 결과에 새 키가 남을 때만 바꾼다 — 두 키를 모두 잃어 VM 에 못 들어가는 일이 없게 한다(TASK-70#B3).
#   옛 키 세션(-o IdentitiesOnly=yes -i)은 맥 터미널에서만 연다. 옛 키는 암호가 있어 터미널이 없으면 물을 수 없다.
#   관련: TASK-70#4, TASK-70#B3
