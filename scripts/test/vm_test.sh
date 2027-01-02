#!/usr/bin/env bash
# ---
# title: vm_test
# description: Rocky 개발 VM 테스트 — 가짜 utmctl·ssh 로 vm.sh 생성·시작·사전 검사, 맥 make test 의 VM 프록시(rsync·잠금·worktree), install.sh 공유·고정 버전, 이름 조합·신원 불일치 거부, enclave-ssh-queue agent 키(ssh 블록·agent 확인·파일 개인키 없음, 응답 끊김만 인증 단계에서 다시)·make vm-authorize 를 검증
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2027-01-01'
# ---
# shellcheck disable=SC2016,SC2015,SC2088 # sh -c '...' 안의 $ 는 하위 셸에서 풀린다, A && B || C 는 실패 출력용, ~ 는 글자 그대로 찾는다
# [설계 메모] Rocky 개발 VM(UTM) + Podman 테스트 (TASK-64). scripts/test.sh 가 호출한다.
#   - make vm-create: 이미지 체크섬·raw 변환·seed ISO·AppleScript 호출 순서, 이미 있으면 거부, 권한 창 안내(B1)
#   - cloud-init·설치 스크립트(deploy/rocky/install.sh): 고정 버전·sha256, SELinux enforcing 유지, podman 소켓
#   - ~/.ssh/config Include(별도 파일), make vm-start·vm-stop·vm-status·vm-ssh
#   - 사전 검사(B2): VM 이 꺼져 있으면 켜지 않고 make vm-start 를 안내하며 실패. 테스트·k8s 진입점이 같은 검사를 거친다
#   - 맥의 make test 는 VM 안에서 돈다(ssh board-rocky9.8). 리눅스(VM·CI)에서는 그대로
#   - YAML→JSON 은 고정 버전 yq(ruby 없음)
# 진짜 UTM·ssh·osascript·네트워크는 부르지 않는다(PATH 앞에 둔 가짜 utmctl·ssh·osascript·curl·qemu-img·hdiutil·vm_stat, 임시 HOME).
# 맥이 아닌 곳(VM·CI)에서도 돌도록 VM_HOST_OS=Darwin 으로 맥을 흉내 낸다.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1

failures=0
passes=0
OUT=""
RC=0

check() {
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

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "vm tests"

FAKE="$TMP/fake"  # ---- 1
mkdir -p "$FAKE/bin" "$FAKE/state"
export FAKE_STATE="$FAKE/state"
calls() { cat "$FAKE_STATE/calls.log" 2>/dev/null || true; }
called() { grep -qF -- "$1" "$FAKE_STATE/calls.log" 2>/dev/null || { echo "호출 없음: $1"; echo "--- calls:"; calls; echo "--- output:"; echo "$OUT"; return 1; }; }
not_called() { ! grep -qF -- "$1" "$FAKE_STATE/calls.log" 2>/dev/null || { echo "호출되면 안 됨: $1"; echo "--- calls:"; calls; return 1; }; }

cat >"$FAKE/bin/utmctl" <<'SH'  # ---- 2
#!/usr/bin/env bash
printf 'utmctl %s\n' "$*" >>"$FAKE_STATE/calls.log"
args=(); for a in "$@"; do case "$a" in --*) ;; *) args+=("$a") ;; esac; done
state="$(cat "$FAKE_STATE/vm" 2>/dev/null || true)"
case "${args[0]:-}" in
  status) [ -n "$state" ] || { echo "Error: Virtual machine not found." >&2; exit 1; }; echo "$state" ;;
  start) [ -n "$state" ] || exit 1; [ "${FAKE_START_NOOP:-0}" = 1 ] && { echo "Error from event: (OSStatus error -10004.)" >&2; exit 0; }; echo started >"$FAKE_STATE/vm" ;;
  stop) [ -n "$state" ] || exit 1; echo stopped >"$FAKE_STATE/vm" ;;
  ip-address) [ -n "${FAKE_VM_IP:-}" ] || { echo "Error: Operation not supported by the backend." >&2; exit 1; }; echo "$FAKE_VM_IP" ;;
  *) exit 0 ;;
esac
SH
cat >"$FAKE/bin/ssh" <<'SH'  # ---- 3
#!/usr/bin/env bash
printf 'ssh %s\n' "$*" >>"$FAKE_STATE/calls.log"
if [ "${1:-}" = -G ]; then  # ---- 4
  f="$HOME/.ssh/config.d/$2"; [ -f "$f" ] || exit 0
  awk -v h="$HOME" '$1 == "IdentityAgent" { v = $0; sub(/^[[:space:]]*IdentityAgent[[:space:]]+/, "", v); gsub(/"/, "", v); sub(/^~/, h, v); print "identityagent " v }
    $1 == "IdentityFile" { v = $0; sub(/^[[:space:]]*IdentityFile[[:space:]]+/, "", v); gsub(/"/, "", v); print "identityfile " v }' "$f"  # 값은 빈칸까지 통째로(TASK-80)
  exit 0
fi
# FAKE_SSH_AGENT_FLAKY=N: (FAKE_SSH_AGENT_FLAKY_ON 이 있으면 그 문자열이 든 호출만) 처음 N번은 enclave-ssh-queue 응답 끊김으로 인증 실패(원격 명령은 돌지 않는다)
if [ "${FAKE_SSH_AGENT_FLAKY:-0}" -gt 0 ] && { [ -z "${FAKE_SSH_AGENT_FLAKY_ON:-}" ] || [[ "$*" == *"$FAKE_SSH_AGENT_FLAKY_ON"* ]]; }; then
  n="$(cat "$FAKE_STATE/agent-flaky" 2>/dev/null || echo 0)"
  if [ "$n" -lt "$FAKE_SSH_AGENT_FLAKY" ]; then
    echo $((n + 1)) >"$FAKE_STATE/agent-flaky"
    printf 'sign_and_send_pubkey: signing failed for ECDSA "enclave_ssh_queue_ai_claude_code.pub" from agent: communication with agent failed\nrocky@192.168.64.7: Permission denied (publickey).\n' >&2
    exit 255
  fi
fi
[ "${FAKE_SSH_FAIL:-0}" = 1 ] && { echo "ssh: connect to host board-rocky9.8 port 22: Connection refused" >&2; exit 255; }
# FAKE_SSH_ERR: 그 오류(예: Permission denied (publickey) — VM authorized_keys 에 공개키가 없다)로 실패한다
[ -n "${FAKE_SSH_ERR:-}" ] && { echo "$FAKE_SSH_ERR" >&2; exit 255; }
if [ "${FAKE_NEWKEY_DENIED:-0}" = 1 ] && [ ! -e "$FAKE_STATE/authorized" ]; then  # ---- 5
  case " $* " in *" -i "*) ;; *) echo "rocky@192.168.64.7: Permission denied (publickey)." >&2; exit 255 ;; esac
fi
case "$*" in
  *": vm-authorize-add"*) [ "${FAKE_APPEND_NOOP:-0}" = 1 ] || : >"$FAKE_STATE/authorized"; echo ADDED; exit 0 ;;
  *": vm-authorize-drop"*) echo DROPPED; exit 0 ;;
  # 신원 확인(TASK-69#3): 게스트 hostname. FAKE_GUEST_HOSTNAME 이 빈 값으로 설정되면 빈 출력(읽지 못함 흉내)
  *" hostname") if [ "${FAKE_GUEST_HOSTNAME+x}" = x ]; then printf '%s\n' "$FAKE_GUEST_HOSTNAME"; else echo board-rocky9-8-5-14-0-687-10-1; fi ;;
  # 게스트 OS·커널 버전(TASK-69#4): FAKE_NO_ROCKY_RELEASE=1 이면 /etc/os-release 형식
  *rocky-release*) if [ "${FAKE_NO_ROCKY_RELEASE:-0}" = 1 ]; then printf 'NAME="Rocky Linux"\nVERSION_ID="%s"\n' "${FAKE_GUEST_OS:-9.8}"; else echo "Rocky Linux release ${FAKE_GUEST_OS:-9.8} (Blue Onyx)"; fi ;;
  *"uname -r"*) echo "${FAKE_GUEST_KERNEL:-5.14.0-687.10.1.el9_8.aarch64}" ;;
  *meminfo*) echo "${FAKE_VM_MEM_KB:-4900000}" ;;
  # 잠금 사전 확인(flock -n -E 75 … true): FAKE_LOCK_BUSY=1 이면 다른 실행이 잡고 있다
  *"-E 75"*) exit "$([ "${FAKE_LOCK_BUSY:-0}" = 1 ] && echo 75 || echo 0)" ;;
  # VirtioFS 공유의 bind 덮기 확인: 빠진 디렉터리를 한 줄씩(FAKE_OVERLAY_MISSING)
  *"frontend/node_modules"*) [ -n "${FAKE_OVERLAY_MISSING:-}" ] && echo "$FAKE_OVERLAY_MISSING"; exit 0 ;;
  # /repo 가 VirtioFS(/mnt/share 안 저장소의 bind)인지(FAKE_VIRTIOFS), 태그만 /mnt/share 에 붙고 bind 는 없는지(FAKE_STAGE_MOUNTED)
  *findmnt*) exit "$([ "${FAKE_VIRTIOFS:-0}" = 1 ] && echo 0 || echo 1)" ;;
  # rsync 전에 /repo 를 쓸 수 있는지(FAKE_REPO_RO=1 이면 공유가 빠진 뒤 root 소유)
  *"-w '/repo'"*) exit "$([ "${FAKE_REPO_RO:-0}" = 1 ] && echo 1 || echo 0)" ;;
  *"mountpoint -q '/mnt/share'"*) exit "$([ "${FAKE_STAGE_MOUNTED:-0}" = 1 ] && echo 0 || echo 1)" ;;
  *"cloud-init status --wait"*) exit "${FAKE_CLOUD_INIT_RC:-0}" ;;
  *"make "*) echo "FAKE-REMOTE-MAKE"; [ -z "${FAKE_MAKE_STDERR:-}" ] || echo "$FAKE_MAKE_STDERR" >&2; exit "${FAKE_MAKE_RC:-0}" ;;
  *) exit 0 ;;
esac
SH
cat >"$FAKE/bin/osascript" <<'SH'  # ---- 6
#!/usr/bin/env bash
printf 'osascript %s\n' "$*" >>"$FAKE_STATE/calls.log"
echo "FAKE-OSASCRIPT-RUN" >&2
[ "${FAKE_OSA_FAIL:-0}" = 1 ] && exit 1
echo stopped >"$FAKE_STATE/vm"
SH
cat >"$FAKE/bin/curl" <<'SH'  # ---- 7
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >>"$FAKE_STATE/calls.log"
out=""; url=""
while [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift 2 ;; -*) shift ;; *) url="$1"; shift ;; esac; done
case "$url" in
  *CHECKSUM) printf 'SHA256 (%s) = %s\n' "$(basename "${url%.CHECKSUM}")" "${FAKE_CHECKSUM_SHA:-}" | { if [ -n "$out" ]; then cat >"$out"; else cat; fi; } ;;
  *) if [ -n "$out" ]; then printf '%s' "${FAKE_IMAGE_BODY:-FAKE-IMAGE}" >"$out"; else printf '%s' "${FAKE_IMAGE_BODY:-FAKE-IMAGE}"; fi ;;
esac
SH
cat >"$FAKE/bin/qemu-img" <<'SH'
#!/usr/bin/env bash
printf 'qemu-img %s\n' "$*" >>"$FAKE_STATE/calls.log"
case "$1" in convert) out="${*: -1}"; echo RAW >"$out" ;; esac
SH
cat >"$FAKE/bin/hdiutil" <<'SH'  # ---- 8
#!/usr/bin/env bash
printf 'hdiutil %s\n' "$*" >>"$FAKE_STATE/calls.log"
out=""; src="${*: -1}"
while [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift 2 ;; *) shift ;; esac; done
rm -rf "$FAKE_STATE/seed"; cp -R "$src" "$FAKE_STATE/seed"; echo ISO >"$out"
SH
cat >"$FAKE/bin/rsync" <<'SH'
#!/usr/bin/env bash
printf 'rsync %s\n' "$*" >>"$FAKE_STATE/calls.log"
if [ "${FAKE_RSYNC_AGENT_FLAKY:-0}" = 1 ] && [ ! -e "$FAKE_STATE/rsync-flaky" ]; then
  : >"$FAKE_STATE/rsync-flaky"
  printf 'sign_and_send_pubkey: signing failed for ECDSA "x.pub" from agent: communication with agent failed\nrocky@192.168.64.7: Permission denied (publickey).\nrsync: connection unexpectedly closed (0 bytes received so far) [sender]\nrsync error: unexplained error (code 255)\n' >&2
  exit 255
fi
exit "${FAKE_RSYNC_RC:-0}"
SH
# 가짜 ssh-keygen(TASK-70#B2): 호출 인자를 기록한다. 지문(-l·-lf)은 FAKE_KEY_FP, 그 밖(키 생성)은 -f 경로에 키 쌍을 만들어 생성 여부가 드러나게 한다
cat >"$FAKE/bin/ssh-keygen" <<'SH'
#!/usr/bin/env bash
printf 'ssh-keygen %s\n' "$*" >>"$FAKE_STATE/calls.log"
case " $* " in *" -l "* | *" -lf "*) [ "${FAKE_KEY_BAD:-0}" = 1 ] && { echo "not a public key file." >&2; exit 255; }; echo "256 ${FAKE_KEY_FP:-SHA256:FAKEFP} ai-claude-code (ECDSA)"; exit 0 ;; esac
f=""
while [ $# -gt 0 ]; do case "$1" in -f) f="$2"; shift 2 ;; *) shift ;; esac; done
[ -n "$f" ] || { echo "fake ssh-keygen: -f 없음" >&2; exit 1; }
echo "FAKE-PRIVATE-KEY" >"$f"; echo "ssh-ed25519 AAAAC3FAKE fake@test" >"$f.pub"
SH
cat >"$FAKE/bin/ssh-add" <<'SH'  # ---- 9
#!/usr/bin/env bash
printf 'ssh-add %s SOCK=%s\n' "$*" "${SSH_AUTH_SOCK:-}" >>"$FAKE_STATE/calls.log"
if [ "${1:-}" = -l ]; then
  [ "${FAKE_AGENT_DOWN:-0}" = 1 ] && { echo "Could not open a connection to your authentication agent." >&2; exit 2; }
  [ -n "${FAKE_AGENT_KEYS:-}" ] || { echo "The agent has no identities."; exit 1; }; echo "$FAKE_AGENT_KEYS"; exit 0
fi
exit 0
SH
cat >"$FAKE/bin/vm_stat" <<'SH'
#!/usr/bin/env bash
cat <<EOF
Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free:                               ${FAKE_MAC_FREE_PAGES:-20000}.
Pages active:                              60000.
Pages inactive:                           ${FAKE_MAC_INACTIVE_PAGES:-30000}.
Pages speculative:                          2000.
EOF
SH
chmod +x "$FAKE/bin/"*

FAKE_HOME="$TMP/home"
IMG_SHA="$(printf '%s' FAKE-IMAGE | { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi; } | cut -d' ' -f1)"
PUB_LINE="ecdsa-sha2-nistp256 AAAAE2FAKEENCLAVE ai-sign-claude-code@enclave-ssh-queue"
OLD_PUB_LINE="ssh-ed25519 AAAAC3FAKEOLDFILEKEY board-rocky9.8-5.14.0-687.10.1"
fake_reset() {  # ---- 10
  rm -rf "$FAKE_STATE" "$FAKE_HOME"; mkdir -p "$FAKE_STATE" "$FAKE_HOME/.ssh"
  : >"$FAKE_STATE/calls.log"
  printf '%s\n' "$PUB_LINE" >"$FAKE_HOME/.ssh/enclave_ssh_queue_ai_claude_code.pub"
  mkdir -p "$FAKE_HOME/.ssh/config.d"
  printf 'Host board-rocky9.8\n  IdentityFile "~/.ssh/enclave_ssh_queue_ai_claude_code.pub"\n  IdentityAgent "~/agent.sock"\n' >"$FAKE_HOME/.ssh/config.d/board-rocky9.8"
}
vm_run() {  # ---- 11
  env -u VM_NAME -u VM_HOSTNAME -u VM_SSH_HOST -u VM_SSH_PUBKEY -u VM_SSH_OLD_KEY PATH="$FAKE/bin:$PATH" HOME="$FAKE_HOME" VM_HOST_OS=Darwin UTMCTL="$FAKE/bin/utmctl" VM_ASSUME_TTY=1 HOSTS_FILE="${HOSTS_FILE:-$TMP/hosts-none}" \
    VM_SSH_AGENT="$FAKE_HOME/agent.sock" FAKE_AGENT_KEYS="256 SHA256:FAKEFP ai-sign-claude-code@enclave-ssh-queue (ECDSA)" \
    VM_CACHE_DIR="$FAKE_HOME/cache" VM_IMAGE_SHA256="$IMG_SHA" FAKE_CHECKSUM_SHA="$IMG_SHA" \
    VM_DHCP_LEASES="$FAKE_STATE/leases" VM_WAIT_TIMEOUT=3 VM_SHARE_DIR="$ROOT" VM_SSH_RETRY_DELAY=0 "$@"
}

# ================================================================ TASK-64#1 make vm-create
check "TASK-64#1 make vm-create 타깃은 scripts/vm.sh create 를 부른다" sh -c 'make -n vm-create | grep -q "scripts/vm.sh create"'
check "TASK-64#1 AppleScript 는 저장소에 있다(deploy/dev-vm/create-vm.applescript): Apple 백엔드·NAT, 디스크·seed 는 VM 안으로 복사(이동식·공유 디렉터리 없음 — UTM 샌드박스가 원본 경로를 다시 못 연다)" sh -c '
  f=deploy/dev-vm/create-vm.applescript
  test -f $f && grep -q "backend:apple" $f && grep -q "mode:shared" $f && grep -q "memory:" $f && grep -q "cpu cores:" $f \
    && grep -q "{source:seedFile}" $f && ! grep -q "removable:true" $f && ! grep -Eq "^[^-]*update registry" $f'

check "TASK-64#1 이미지는 버전·sha256 고정(Rocky 9 aarch64 GenericCloud)" sh -c '
  grep -Eq "^VM_IMAGE_URL_DEFAULT=\"https://dl.rockylinux.org/.*/Rocky-9-GenericCloud-Base-9\.[0-9]+-[0-9]+\.[0-9]+\.aarch64\.qcow2\"" scripts/_vm.sh \
    && grep -Eq "^VM_IMAGE_SHA256_DEFAULT=\"?[0-9a-f]{64}\"?" scripts/_vm.sh'
check "TASK-64#1 VM 크기: 메모리 5GB(5120MiB)·CPU 4·디스크 40GB" sh -c '
  grep -Eq "^VM_MEMORY_MIB=\"?\\\$\{VM_MEMORY_MIB:-5120\}\"?" scripts/_vm.sh && grep -Eq "^VM_CPUS=\"?\\\$\{VM_CPUS:-4\}\"?" scripts/_vm.sh \
    && grep -Eq "^VM_DISK_SIZE=\"?\\\$\{VM_DISK_SIZE:-40G\}\"?" scripts/_vm.sh'
check "TASK-64#1 이미지 캐시는 저장소 밖(~/.cache/board-rocky9.8)" grep -q 'VM_CACHE_DIR:-$HOME/.cache/$VM_SSH_HOST' scripts/_vm.sh

t_create_ok() {
  fake_reset
  run_capture vm_run FAKE_VM_IP=192.168.64.9 ./scripts/vm.sh create
  rc_is 0 || return 1
  called "curl" && called "qemu-img convert -f qcow2 -O raw" && called "qemu-img resize -f raw" && called "40G" \
    && called "hdiutil makehybrid -iso -joliet -default-volume-name cidata" \
    && called "osascript $ROOT/deploy/dev-vm/create-vm.applescript board-rocky9.8-5.14.0-687.10.1-claude 5120 4" && called "utmctl start --hide board-rocky9.8-5.14.0-687.10.1-claude" || return 1
  [ ! -e "$FAKE_HOME/.ssh/board-rocky9.8_ed25519" ] && not_called "ssh-keygen -t" || { echo "파일 개인키를 만들었다(TASK-70#B2)"; return 1; }
  test -f "$FAKE_HOME/cache/Rocky-9-GenericCloud-Base-9.8-20260525.0.aarch64.qcow2" || { echo "캐시에 이미지 없음"; ls -R "$FAKE_HOME/cache"; return 1; }
}
check "TASK-64#1 vm-create: 다운로드 → sha256 → raw 변환 + 40G → seed ISO(cidata) → AppleScript(board-rocky9.8-5.14.0-687.10.1-claude 5120MiB CPU 4) → 시작" t_create_ok
t_create_exists() {
  fake_reset; echo stopped >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/vm.sh create
  rc_is 1 && has_text "이미 있다" && has_text "board-rocky9.8-5.14.0-687.10.1-claude" && has_text "UTM" && not_called "osascript" && not_called "curl"
}
t_create_start_fail() {
  fake_reset
  run_capture vm_run FAKE_VM_IP=192.168.64.9 FAKE_START_NOOP=1 VM_START_TIMEOUT=2 ./scripts/vm.sh create  # ---- 12
  rc_is 1 && has_text "켜지지 않았다" && has_text "UTM" && not_called "ssh "
}
check "TASK-64#1 VM 이 켜지지 않으면(utmctl start 오류) IP 를 기다리지 않고 바로 실패한다" t_create_start_fail
check "TASK-64#1 VM 이 이미 있으면 거부하고 다시 만드는 법을 안내한다(osascript·다운로드 없음)" t_create_exists
t_create_bad_sha() {
  fake_reset
  run_capture vm_run FAKE_IMAGE_BODY=TAMPERED ./scripts/vm.sh create
  rc_is 1 && has_text "sha256" && not_called "osascript" && not_called "qemu-img" || return 1
  [ ! -e "$FAKE_HOME/cache/Rocky-9-GenericCloud-Base-9.8-20260525.0.aarch64.qcow2" ] || { echo "틀린 이미지가 캐시에 남았다"; return 1; }
  fake_reset
  run_capture vm_run FAKE_CHECKSUM_SHA=0000000000000000000000000000000000000000000000000000000000000000 ./scripts/vm.sh create
  rc_is 1 && has_text "CHECKSUM" && not_called "osascript"
}
check "TASK-64#1 sha256 이 고정값과 다르거나 Rocky CHECKSUM 에 고정값이 없으면 실패하고 이미지를 지운다" t_create_bad_sha
t_create_no_qemu() {
  fake_reset
  local nb="$TMP/noqemu"; rm -rf "$nb"; mkdir -p "$nb"
  local c; for c in "$FAKE/bin/"*; do [ "$(basename "$c")" = qemu-img ] || ln -sf "$c" "$nb/"; done
  run_capture env PATH="$nb:/usr/bin:/bin" HOME="$FAKE_HOME" VM_HOST_OS=Darwin UTMCTL="$FAKE/bin/utmctl" VM_CACHE_DIR="$FAKE_HOME/cache" \
    VM_QEMU_IMG=/nonexistent ./scripts/vm.sh create
  rc_is 1 && has_text "qemu-img" && has_text "brew install qemu" && not_called "osascript"
}
check "TASK-64#1 qemu-img 가 없으면 설치 방법(brew install qemu)을 안내하고 실패한다" t_create_no_qemu
t_create_linux() {
  fake_reset
  run_capture env PATH="$FAKE/bin:$PATH" HOME="$FAKE_HOME" VM_HOST_OS=Linux UTMCTL="$FAKE/bin/utmctl" ./scripts/vm.sh create
  rc_is 1 && has_text "macOS" && not_called "osascript"
}
check "TASK-64#1 vm-create 는 맥에서만 돈다" t_create_linux
t_create_cloud_init_timeout() {
  fake_reset
  run_capture vm_run FAKE_VM_IP=192.168.64.9 FAKE_CLOUD_INIT_RC=124 ./scripts/vm.sh create  # ---- 13
  rc_is 1 && has_text "20분" && has_text "cloud-init" && called "sudo -n timeout 1200 cloud-init status --wait" \
    && called "ServerAliveInterval=15" && called "ServerAliveCountMax=4" || return 1
  fake_reset
  run_capture vm_run FAKE_VM_IP=192.168.64.9 FAKE_CLOUD_INIT_RC=1 ./scripts/vm.sh create
  rc_is 1 && has_text "cloud-init 이 실패했다" && lacks_text "20분"
}
check "TASK-64#1 cloud-init 완료 대기는 20분 제한(timeout)·ssh keepalive — 넘으면 시간 초과를 알리고 실패" t_create_cloud_init_timeout

# ================================================================ TASK-64#B1 권한 창은 vm-create 의 UTM 자동화 허용 1회, 실행 전 안내
t_b1_announce() {
  fake_reset
  run_capture vm_run FAKE_VM_IP=192.168.64.9 ./scripts/vm.sh create
  rc_is 0 || return 1
  local ann osa
  ann="$(grep -n "자동화" <<<"$OUT" | head -n1 | cut -d: -f1)"; osa="$(grep -n "FAKE-OSASCRIPT-RUN" <<<"$OUT" | head -n1 | cut -d: -f1)"
  [ -n "$ann" ] && [ -n "$osa" ] && [ "$ann" -lt "$osa" ] || { echo "안내($ann)가 osascript($osa)보다 먼저 나와야 한다"; echo "$OUT"; return 1; }
  has_text "허용"
}
check "TASK-64#B1 osascript 전에 'UTM 자동화 허용' 창이 한 번 뜬다고 안내한다" t_b1_announce
check "TASK-64#B1 맥 권한이 필요한 명령(맥의 sudo·open -a·launchctl·tccutil — VM 안 vm_ssh sudo -n 만 예외)을 쓰지 않고, osascript 는 vm_create 안에서만" sh -c '
  ! grep -nE "(^|[;&|[:space:]])(sudo|launchctl|tccutil)[[:space:]]|open -a" scripts/vm.sh scripts/_vm.sh | grep -v "vm_ssh sudo -n " || exit 1
  cat scripts/vm.sh scripts/_vm.sh | awk "/^vm_create\\(\\)/ { f = 1 } /^}/ { f = 0 } !/^[[:space:]]*#/ && /osascript/ { n++; if (!f) bad = 1 } END { exit (bad || n == 0) }"'

# ================================================================ TASK-64#2 cloud-init + 공유 설치 스크립트
t_user_data() {
  fake_reset
  run_capture vm_run FAKE_VM_IP=192.168.64.9 ./scripts/vm.sh create
  rc_is 0 || return 1
  local ud="$FAKE_STATE/seed/user-data" md="$FAKE_STATE/seed/meta-data" pub
  pub="$(cat "$FAKE_HOME/.ssh/enclave_ssh_queue_ai_claude_code.pub")"
  grep -qx '#cloud-config' <<<"$(head -n1 "$ud")" && grep -qF "$pub" "$ud" && grep -q 'NOPASSWD:ALL' "$ud" \
    && grep -q "uid: $(id -u)" "$ud" && grep -q 'ssh_pwauth: false' "$ud" && grep -q 'lock_passwd: true' "$ud" \
    && grep -q 'deploy/rocky/install.sh' "$ud" && grep -q -- '--profile dev' "$ud" && grep -q 'encoding: b64' "$ud" \
    && grep -q 'local-hostname: board-rocky9-8-5-14-0-687-10-1' "$md" && grep -q 'instance-id:' "$md" || { echo "--- user-data:"; cat "$ud"; return 1; }
  local b64; b64="$(base64 <deploy/rocky/install.sh | tr -d '\n')"  # ---- 14
  grep -qF "$b64" <<<"$(tr -d '\n ' <"$ud")" || { echo "install.sh 본문이 seed 에 없다"; return 1; }
}
check "TASK-64#2 cloud-init: enclave-ssh-queue 공개키(TASK-70)·비밀번호 로그인 없음·NOPASSWD sudo·맥과 같은 uid·install.sh(--profile dev) 실행" t_user_data
I=deploy/rocky/install.sh
check "TASK-64#2 install.sh 는 실행 가능하고 bash 문법이 맞다" sh -c "test -x $I && bash -n $I"
check "TASK-64#2 install.sh 는 SELinux 를 끄지 않고 enforcing 을 확인한다" sh -c "
  ! grep -nE 'setenforce 0|SELINUX=(disabled|permissive)|selinux=0' $I && grep -q 'getenforce' $I && grep -q 'Enforcing' $I"
check "TASK-64#2 install.sh 고정 버전 + sha256: kubectl·kubeconform 0.8.0·yq·node·shellcheck·actionlint·terraform" sh -c "
  for v in KUBECTL KUBECONFORM YQ NODE SHELLCHECK ACTIONLINT TERRAFORM; do
    grep -Eq \"^\$v\"'_VERSION=\"?[0-9]+\.[0-9]+\.[0-9]+\"?' $I && grep -Eq \"^\$v\"'_SHA256=\"?[0-9a-f]{64}\"?' $I || { echo \"\$v 고정 없음\"; exit 1; }
  done
  grep -Eq '^KUBECONFORM_VERSION=\"?0\.8\.0\"?' $I && grep -q 'sha256sum -c' $I"
check "TASK-64#2 install.sh: podman·temurin-25·clang·llvm·libbpf-devel·bpftool·kernel-devel·git·make·rsync, podman.socket(사용자)·linger" sh -c "
  for p in podman temurin-25-jdk clang llvm libbpf-devel bpftool kernel-devel git make rsync; do grep -q \"\$p\" $I || { echo \"\$p 없음\"; exit 1; }; done
  grep -q 'enable-linger' $I && grep -q 'podman.socket' $I"
check "TASK-64#2 install.sh 는 AWS Rocky EC2 와 같이 쓴다(--profile server|dev), dev 만 저장소 공유 /repo(virtiofs, container_file_t)" sh -c "
  grep -q -- '--profile' $I && grep -q 'server' $I && grep -q 'virtiofs' $I && grep -q '/repo' $I && grep -q 'container_file_t' $I"
check "TASK-64#2 install.sh 의 Node 는 CI(ci.yml node-version)와 같은 메이저" sh -c "
  ci=\$(sed -nE 's/^[[:space:]]*node-version: \"?([0-9]+)\"?.*/\1/p' .github/workflows/ci.yml | head -n1)
  grep -Eq \"^NODE_VERSION=\\\"?\$ci\.\" $I"
check "TASK-64#2 install.sh 의 shellcheck·kubeconform 버전은 ci.yml 고정값과 같다" sh -c "
  for v in SHELLCHECK KUBECONFORM; do
    ci=\$(sed -nE \"s/^[[:space:]]*\${v}_VERSION: \\\"?([0-9.]+)\\\"?.*/\1/p\" .github/workflows/ci.yml | head -n1)
    loc=\$(sed -nE \"s/^\${v}_VERSION=\\\"?([0-9.]+)\\\"?.*/\1/p\" $I | head -n1)
    [ -n \"\$ci\" ] && [ \"\$ci\" = \"\$loc\" ] || { echo \"\$v ci=\$ci install=\$loc\"; exit 1; }
  done"

IFAKE="$TMP/ifake"; IS="$TMP/istate"  # ---- 15
mkdir -p "$IFAKE/bin"
cat >"$IFAKE/bin/mount" <<'SH'
#!/usr/bin/env bash
printf 'mount %s\n' "$*" >>"$FAKE_ISTATE/calls.log"
t="${*: -1}"
if [ "$1" = -t ]; then
  [ "${FAKE_SHARE:-0}" = 1 ] || exit 32
else
  line="$(awk -v p="$t" '$2 == p' "$FAKE_FSTAB" | tail -n1)"
  [ -n "$line" ] || exit 1
  read -r src _ type _ <<<"$line"
  case "$type" in
    virtiofs) [ "${FAKE_SHARE:-0}" = 1 ] || exit 32 ;;
    none) src="$(printf '%b' "${src//\\/\\0}")"; rmdir "$t" 2>/dev/null || exit 32; ln -s "$src" "$t" ;;
  esac
fi
echo "$t" >>"$FAKE_ISTATE/mounted"
SH
cat >"$IFAKE/bin/umount" <<'SH'
#!/usr/bin/env bash
printf 'umount %s\n' "$*" >>"$FAKE_ISTATE/calls.log"
t="${*: -1}"
under() { awk -v p="$t" 'index($0, p "/") == 1' "$FAKE_ISTATE/mounted"; }
while read -r m; do [ -L "$m" ] && { rm "$m"; mkdir "$m"; }; done < <(under)
awk -v p="$t" 'index($0, p "/") != 1' "$FAKE_ISTATE/mounted" >"$FAKE_ISTATE/m.tmp"; mv "$FAKE_ISTATE/m.tmp" "$FAKE_ISTATE/mounted"
[ "${FAKE_UMOUNT_BUSY:-0}" = 1 ] && { echo "umount: $t: target is busy." >&2; exit 32; }
grep -vxF -- "$t" "$FAKE_ISTATE/mounted" >"$FAKE_ISTATE/m.tmp"; mv "$FAKE_ISTATE/m.tmp" "$FAKE_ISTATE/mounted"
rm -rf "$t"; mkdir "$t"
SH
cat >"$IFAKE/bin/mountpoint" <<'SH'
#!/usr/bin/env bash
grep -qxF -- "${*: -1}" "$FAKE_ISTATE/mounted"
SH
cat >"$IFAKE/bin/runuser" <<'SH'
#!/usr/bin/env bash
shift 3; "$@"
SH
cat >"$IFAKE/bin/systemctl" <<'SH'
#!/usr/bin/env bash
printf '%s %s\n' "${0##*/}" "$*" >>"$FAKE_ISTATE/calls.log"
SH
cp "$IFAKE/bin/systemctl" "$IFAKE/bin/chown"
chmod +x "$IFAKE/bin/"*
SHARE_OPTS="rw,nofail,context=system_u:object_r:container_file_t:s0"
ist_reset() {
  rm -rf "$IS"; mkdir -p "$IS/mnt/share" "$IS/repo"
  echo "UUID=f871 / xfs defaults 0 1" >"$IS/fstab"; : >"$IS/mounted"; : >"$IS/calls.log"
}
mk_share_repo() { mkdir -p "$IS/mnt/share/$1/frontend" "$IS/mnt/share/$1/backend"; touch "$IS/mnt/share/$1/Makefile"; }  # ---- 16
inst_share() {
  env PATH="$IFAKE/bin:$PATH" FAKE_ISTATE="$IS" FAKE_FSTAB="$IS/fstab" ROCKY_INSTALL_LIB=1 "$@" bash -c '
    . deploy/rocky/install.sh
    FSTAB="$FAKE_FSTAB"; SHARE_STAGE="$FAKE_ISTATE/mnt/share"; SHARE_PATH="$FAKE_ISTATE/repo"; TARGET_USER=rocky
    dev_share_setup "$FAKE_ISTATE/overlay"'
}
fstab_has() { grep -qxF -- "$1" "$IS/fstab" || { echo "fstab 에 없음: $1"; echo "--- fstab:"; cat "$IS/fstab"; echo "--- output:"; echo "$OUT"; return 1; }; }
fstab_lacks() { ! grep -qF -- "$1" "$IS/fstab" || { echo "fstab 에 있으면 안 됨: $1"; cat "$IS/fstab"; return 1; }; }
called_i() { grep -qF -- "$1" "$IS/calls.log" || { echo "호출 없음: $1"; cat "$IS/calls.log"; return 1; }; }
same_dir() { [ "$(cd "$1" && pwd -P)" = "$(cd "$2" && pwd -P)" ] || { echo "$1 → $(cd "$1" && pwd -P) (기대 $2)"; return 1; }; }
repo_line() { printf '%s %s none bind,nofail,x-systemd.requires-mounts-for=%s 0 0' "$1" "$IS/repo" "$IS/mnt/share"; }
repo_line_first() {  # ---- 17
  local r o
  [ "$(grep -c " $IS/repo " "$IS/fstab")" = 1 ] || { echo "/repo 줄이 하나가 아니다"; cat "$IS/fstab"; return 1; }
  r="$(grep -n " $IS/repo " "$IS/fstab" | cut -d: -f1)"; o="$(grep -n " $IS/repo/" "$IS/fstab" | head -n1 | cut -d: -f1)"
  [ -z "$o" ] || [ "$r" -lt "$o" ] || { echo "/repo 줄이 덮기 줄보다 뒤다"; cat "$IS/fstab"; return 1; }
}
share_rename() { mv "$IS/mnt/share/$1" "$IS/mnt/share/$2"; rm "$IS/repo"; ln -s "$IS/mnt/share/$2" "$IS/repo"; }  # ---- 18
snap() { cp "$IS/fstab" "$IS/fstab.snap"; cp "$IS/mounted" "$IS/mounted.snap"; }
unchanged() { diff "$IS/fstab.snap" "$IS/fstab" && diff "$IS/mounted.snap" "$IS/mounted" || { echo "--- output:"; echo "$OUT"; return 1; }; }
t_share_nested() {
  ist_reset; mk_share_repo react-x  # ---- 19
  run_capture inst_share FAKE_SHARE=1
  rc_is 0 && fstab_has "share $IS/mnt/share virtiofs $SHARE_OPTS 0 0" && fstab_has "$(repo_line "$IS/mnt/share/react-x")" \
    && fstab_has "$IS/overlay/frontend-node_modules $IS/repo/frontend/node_modules none bind,nofail,x-systemd.requires-mounts-for=$IS/repo 0 0" \
    && fstab_has "$IS/overlay/backend-build $IS/repo/backend/build none bind,nofail,x-systemd.requires-mounts-for=$IS/repo 0 0" \
    && fstab_has "$IS/overlay/backend-.gradle $IS/repo/backend/.gradle none bind,nofail,x-systemd.requires-mounts-for=$IS/repo 0 0" \
    && repo_line_first || return 1
  [ -f "$IS/repo/Makefile" ] || { echo "/repo 에 저장소 파일이 없다"; return 1; }
  same_dir "$IS/repo/frontend/node_modules" "$IS/overlay/frontend-node_modules" && same_dir "$IS/repo/backend/build" "$IS/overlay/backend-build" || return 1
  called_i "chown rocky: $IS/repo" || return 1  # ---- 20
  snap; run_capture inst_share FAKE_SHARE=1  # ---- 21
  rc_is 0 && unchanged
}
check "TASK-64#1 TASK-96#3 install.sh 공유: Apple 백엔드(태그 루트 아래 폴더 하나) → /mnt/share/<폴더> 를 /repo(사용자 소유 마운트 지점)로 bind + VM 로컬 덮기, 다시 돌려도 그대로" t_share_nested
t_share_root_repo() {
  ist_reset; mkdir -p "$IS/mnt/share/.git" "$IS/mnt/share/frontend" "$IS/mnt/share/docs"; touch "$IS/mnt/share/Makefile"  # ---- 22
  run_capture inst_share FAKE_SHARE=1
  rc_is 0 && fstab_has "$(repo_line "$IS/mnt/share")" && fstab_lacks "$IS/mnt/share/docs" && [ -f "$IS/repo/Makefile" ] \
    && same_dir "$IS/repo/frontend/node_modules" "$IS/overlay/frontend-node_modules"
}
check "TASK-64#1 TASK-98#3 install.sh 공유: 태그 루트가 저장소(.git·Makefile)면 루트를 /repo 로 bind" t_share_root_repo
t_share_space() {
  ist_reset; mk_share_repo 'my repo\x'  # ---- 23
  run_capture inst_share FAKE_SHARE=1
  rc_is 0 && fstab_has "$(repo_line "$IS/mnt/share/my\\040repo\\134x")" && [ -f "$IS/repo/Makefile" ] || return 1
  snap; run_capture inst_share FAKE_SHARE=1
  rc_is 0 && unchanged
}
check "TASK-64#1 install.sh 공유: 폴더 이름의 공백·역슬래시는 fstab 이스케이프(\\040·\\134)로 다시 돌려도 그대로" t_share_space
t_share_ambiguous() {
  ist_reset; mkdir -p "$IS/mnt/share/a" "$IS/mnt/share/b"; snap  # ---- 24
  run_capture inst_share FAKE_SHARE=1
  rc_is 1 && has_text "저장소를 고르지 못했다" && has_text "a b" && has_text "아무것도 바꾸지 않았다" && unchanged || return 1
  ist_reset; mkdir -p "$IS/mnt/share/Downloads/x"; snap
  run_capture inst_share FAKE_SHARE=1
  rc_is 1 && has_text "저장소를 고르지 못했다" && unchanged || return 1
  ist_reset; mkdir -p "$IS/mnt/share/a" "$IS/mnt/share/b" "$IS/repo/a" "$IS/repo/b"  # ---- 25
  echo "share $IS/repo virtiofs $SHARE_OPTS 0 0" >>"$IS/fstab"; echo "$IS/repo" >"$IS/mounted"; snap
  run_capture inst_share FAKE_SHARE=1
  rc_is 1 && has_text "저장소를 고르지 못했다" && unchanged && [ -d "$IS/repo/a" ] && ! grep -q "^umount" "$IS/calls.log" || { calls_i; return 1; }
}
calls_i() { echo "--- calls:"; cat "$IS/calls.log"; }
check "TASK-64#1 install.sh 공유: 저장소를 고를 수 없으면(하위 디렉터리 여럿·저장소 아님, 옛 배치 이전 중 포함) fstab·마운트를 그대로 두고 실패" t_share_ambiguous
t_share_migrate() {
  ist_reset; mk_share_repo react-x; mkdir -p "$IS/repo/react-x"; touch "$IS/repo/react-x/Makefile"  # ---- 26
  echo "share $IS/repo virtiofs $SHARE_OPTS 0 0" >>"$IS/fstab"; echo "$IS/repo" >"$IS/mounted"
  run_capture inst_share FAKE_SHARE=1
  rc_is 0 && fstab_lacks "share $IS/repo virtiofs" && called_i "umount -R $IS/repo" \
    && fstab_has "share $IS/mnt/share virtiofs $SHARE_OPTS 0 0" && fstab_has "$(repo_line "$IS/mnt/share/react-x")" \
    && [ -f "$IS/repo/Makefile" ] && repo_line_first
}
check "TASK-64#1 install.sh 공유: 옛 fstab 줄(share /repo virtiofs)을 내리고 /mnt/share + bind 로 바꾼다" t_share_migrate
t_share_busy() {
  ist_reset; mkdir -p "$IS/repo/react-x/frontend" "$IS/repo/react-x/backend"; touch "$IS/repo/react-x/Makefile"; mk_share_repo react-x  # ---- 27
  echo "share $IS/repo virtiofs $SHARE_OPTS 0 0" >>"$IS/fstab"; echo "$IS/repo" >"$IS/mounted"; snap
  run_capture inst_share FAKE_SHARE=1 FAKE_UMOUNT_BUSY=1
  rc_is 1 && has_text "내리지 못했다" && has_text "fstab 은 바꾸지 않았다" && diff "$IS/fstab.snap" "$IS/fstab" && grep -qxF "$IS/repo" "$IS/mounted" || return 1
  ist_reset; mk_share_repo react-x  # ---- 28
  run_capture inst_share FAKE_SHARE=1
  rc_is 0 || return 1
  share_rename react-x react-y; snap
  run_capture inst_share FAKE_SHARE=1 FAKE_UMOUNT_BUSY=1
  rc_is 1 && has_text "fstab 은 바꾸지 않았다" && diff "$IS/fstab.snap" "$IS/fstab" \
    && grep -qxF "$IS/repo/frontend/node_modules" "$IS/mounted" && grep -qxF "$IS/repo/backend/build" "$IS/mounted"
}
check "TASK-64#1 install.sh 공유: /repo 를 내리지 못하면(EBUSY) 덮기를 다시 붙이고 fstab 을 바꾸지 않은 채 실패" t_share_busy
t_share_renamed() {
  ist_reset; mk_share_repo react-x  # ---- 29
  run_capture inst_share FAKE_SHARE=1
  rc_is 0 || return 1
  share_rename react-x react-y
  run_capture inst_share FAKE_SHARE=1
  rc_is 0 && fstab_has "$(repo_line "$IS/mnt/share/react-y")" && fstab_lacks "react-x" && repo_line_first && [ -f "$IS/repo/Makefile" ] \
    && same_dir "$IS/repo/frontend/node_modules" "$IS/overlay/frontend-node_modules"
}
check "TASK-64#1 install.sh 공유: 공유 폴더 이름이 바뀐 뒤 다시 돌리면 /repo bind 를 새 폴더로 바꾼다" t_share_renamed
t_share_none() {
  ist_reset; echo "share $IS/repo virtiofs $SHARE_OPTS 0 0" >>"$IS/fstab"  # ---- 30
  run_capture inst_share FAKE_SHARE=0
  rc_is 0 && has_text "rsync" && fstab_has "share $IS/mnt/share virtiofs $SHARE_OPTS 0 0" && fstab_lacks " $IS/repo " \
    && called_i "chown rocky: $IS/repo" && [ -d "$IS/repo" ] && [ ! -L "$IS/repo" ]
}
check "TASK-64#1 install.sh 공유: 공유가 없으면 /repo 는 VM 로컬(사용자 소유, rsync 방식)" t_share_none

# ================================================================ TASK-64#3 ~/.ssh/config Include + make vm-*
for t in vm-create vm-start vm-stop vm-status vm-ssh; do
  check "TASK-64#3 make $t 타깃" sh -c "grep -Eq '^$t:' Makefile"
done
t_ssh_config() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  printf 'Host github.com\n  User git\n' >"$FAKE_HOME/.ssh/config"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh ssh-config
  rc_is 0 || return 1
  local cfg="$FAKE_HOME/.ssh/config" inc="$FAKE_HOME/.ssh/config.d/board-rocky9.8"
  grep -qx 'Include config.d/board-rocky9.8' <<<"$(head -n1 "$cfg")" || { echo "Include 가 첫 줄이 아니다"; cat "$cfg"; return 1; }
  grep -q 'Host github.com' "$cfg" && [ "$(wc -l <"$cfg" | tr -d ' ')" = 3 ] || { echo "원래 설정이 바뀌었다"; cat "$cfg"; return 1; }
  bak_count() { local f n=0; for f in "$FAKE_HOME"/.ssh/config.bak-board-rocky9.8*; do [ -e "$f" ] && n=$((n + 1)); done; echo "$n"; }
  [ "$(bak_count)" = 1 ] || { echo "백업 없음"; ls -a "$FAKE_HOME/.ssh"; return 1; }
  grep -q '^Host board-rocky9\.8$' "$inc" && grep -q 'HostName 192.168.64.7' "$inc" && grep -qF 'IdentityFile "~/.ssh/enclave_ssh_queue_ai_claude_code.pub"' "$inc" \
    && grep -q 'IdentitiesOnly yes' "$inc" && grep -qF 'UserKnownHostsFile "~/.ssh/known_hosts.board-rocky9.8"' "$inc" || { cat "$inc"; return 1; }
  run_capture vm_run FAKE_VM_IP=192.168.64.8 ./scripts/vm.sh ssh-config  # ---- 31
  rc_is 0 && [ "$(grep -c 'Include config.d/board-rocky9.8' "$cfg")" = 1 ] && grep -q 'HostName 192.168.64.8' "$inc" \
    && [ "$(bak_count)" = 1 ]
}
check "TASK-64#3 ~/.ssh/config 는 백업 후 Include 한 줄만 맨 위에 더하고, Host board-rocky9.8 은 config.d/board-rocky9.8 에(다시 돌려도 한 줄)" t_ssh_config
t_ssh_config_leases() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  cat >"$FAKE_STATE/leases" <<'EOF'  # ---- 32
{
	name=board-rocky9-8-5-14-0-687-10-1
	ip_address=192.168.64.3
	hw_address=1,aa:bb:cc:dd:ee:01
	lease=0x60000000
}
{
	name=other
	ip_address=192.168.64.4
	lease=0x70000000
}
{
	name=board-rocky9-8-5-14-0-687-10-1
	ip_address=192.168.64.5
	hw_address=1,aa:bb:cc:dd:ee:02
	lease=0x65000000
}
EOF
  run_capture vm_run ./scripts/vm.sh ssh-config
  rc_is 0 && grep -q 'HostName 192.168.64.5' "$FAKE_HOME/.ssh/config.d/board-rocky9.8"
}
check "TASK-64#3 IP 는 utmctl ip-address, 안 되면 DHCP 임대 파일의 게스트 hostname 이 같은 최신 항목" t_ssh_config_leases
t_ssh_config_no_file() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh ssh-config
  rc_is 0 && grep -qx 'Include config.d/board-rocky9.8' <<<"$(head -n1 "$FAKE_HOME/.ssh/config")" \
    && [ -n "$(find "$FAKE_HOME/.ssh/config" -perm 600)" ]
}
check "TASK-64#3 ~/.ssh/config 가 없으면 Include 한 줄로 만든다(600)" t_ssh_config_no_file
t_vm_start() {
  fake_reset; echo stopped >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh start
  rc_is 0 && called "utmctl start --hide board-rocky9.8-5.14.0-687.10.1-claude" && grep -q 'HostName 192.168.64.7' "$FAKE_HOME/.ssh/config.d/board-rocky9.8" && called "ssh" || return 1
  fake_reset
  run_capture vm_run ./scripts/vm.sh start
  rc_is 1 && has_text "make vm-create"
}
check "TASK-64#3 vm-start: 켜고 IP 로 ssh 설정을 다시 쓰고 ssh 가 될 때까지 기다린다. VM 이 없으면 make vm-create 안내" t_vm_start
t_vm_stop() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/vm.sh stop
  rc_is 0 && called "utmctl stop --hide board-rocky9.8-5.14.0-687.10.1-claude --request" || return 1
  fake_reset; echo stopped >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/vm.sh stop
  rc_is 0 && not_called "utmctl stop"
}
check "TASK-64#3 vm-stop: 게스트에 종료를 요청(--request)한다. 이미 꺼져 있으면 아무것도 하지 않는다" t_vm_stop
t_vm_status() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh status
  rc_is 0 && has_text "started" && has_text "192.168.64.7" && has_text "MiB" || return 1
  fake_reset
  run_capture vm_run ./scripts/vm.sh status
  rc_is 0 && has_text "없다" && has_text "make vm-create"
}
check "TASK-64#3 vm-status: 상태·IP·메모리(VM·맥), 없으면 make vm-create 안내" t_vm_status
t_vm_ssh() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/vm.sh ssh
  rc_is 0 && called "ssh board-rocky9.8" || return 1
  fake_reset; echo stopped >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/vm.sh ssh
  rc_is 1 && has_text "make vm-start" && not_called "ssh board-rocky9.8" && not_called "utmctl start"
}
check "TASK-64#3 vm-ssh: ssh board-rocky9.8, 꺼져 있으면 켜지 않고 make vm-start 안내" t_vm_ssh

# ================================================================ TASK-64#4 · B2 사전 검사
t_preflight_ok() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_MEM_KB=4900000 ./scripts/vm.sh preflight
  rc_is 0 && has_text "VM 메모리" && has_text "4785 MiB" && has_text "맥 여유 메모리" && called "meminfo" && not_called "utmctl start"
}
check "TASK-64#4 사전 검사: VM 메모리(/proc/meminfo)·맥 여유 메모리(vm_stat)를 재서 출력한다" t_preflight_ok
t_b2_stopped() {
  local s
  for s in stopped paused; do
    fake_reset; echo "$s" >"$FAKE_STATE/vm"
    run_capture vm_run ./scripts/vm.sh preflight
    rc_is 1 && has_text "make vm-start" && not_called "utmctl start" && not_called "ssh" || return 1
  done
  fake_reset
  run_capture vm_run ./scripts/vm.sh preflight
  rc_is 1 && has_text "make vm-create" && not_called "osascript"
}
check "TASK-64#B2 VM 이 꺼져 있으면 켜지 않고 make vm-start 를 안내하며 실패한다(없으면 make vm-create)" t_b2_stopped
t_preflight_low_mem() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_MEM_KB=3900000 ./scripts/vm.sh preflight
  rc_is 1 && has_text "VM 메모리" && has_text "4500" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_SSH_FAIL=1 ./scripts/vm.sh preflight
  rc_is 1 && has_text "ssh" && has_text "Connection refused" && has_text "잠시 뒤"
}
check "TASK-64#4 VM 메모리가 vm-min(4500MiB) 미만이거나 ssh 가 안 되면 실패한다" t_preflight_low_mem
t_vm_min_headroom() {
  local v; v="$(awk '$1 == "vm-min" { print $2 }' deploy/k8s/budgets.txt)"  # ---- 33
  [ -n "$v" ] && [ $((4649 - v)) -ge 100 ] && [ "$v" -ge 4096 ] || { echo "vm-min=$v (실측 4649 − 100 이하, 4096 이상이어야)"; return 1; }
  grep -qF "\`vm-min\`($v MiB)" README.md || { echo "README 의 vm-min 숫자가 budgets.txt($v)와 다르다"; grep -n "vm-min" README.md; return 1; }
}
check "TASK-64#4 vm-min 은 실측(4649MiB)보다 100MiB 이상 낮고, README 숫자와 budgets.txt 가 같다" t_vm_min_headroom
t_preflight_mac_low() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_MAC_FREE_PAGES=1000 FAKE_MAC_INACTIVE_PAGES=1000 ./scripts/vm.sh preflight
  rc_is 0 && has_text "WARNING" && has_text "맥 여유 메모리"
}
check "TASK-64#4 맥 여유 메모리가 mac-free-min 미만이면 경고한다" t_preflight_mac_low
check "TASK-64#4 예산 파일에 vm-min·mac-free-min" sh -c 'grep -Eq "^vm-min [0-9]+" deploy/k8s/budgets.txt && grep -Eq "^mac-free-min [0-9]+" deploy/k8s/budgets.txt'
t_preflight_linux() {
  fake_reset
  run_capture env PATH="$FAKE/bin:$PATH" HOME="$FAKE_HOME" VM_HOST_OS=Linux UTMCTL="$FAKE/bin/utmctl" ./scripts/vm.sh preflight
  rc_is 0 && not_called "utmctl"
}
check "TASK-64#4 리눅스(VM 안·CI)에서는 사전 검사가 할 일이 없다" t_preflight_linux
check "TASK-64#4 테스트·k8s 진입점이 같은 사전 검사를 거친다(test.sh·test-integration.sh·_k8s.sh·k8s.sh·Makefile backend-*)" sh -c '
  grep -q "vm_proxy_if_mac" scripts/test.sh && grep -q "vm_proxy_if_mac" scripts/test-integration.sh && grep -q "vm_preflight" scripts/_k8s.sh && grep -q "vm_proxy_if_mac" scripts/k8s.sh \
    && grep -q "vm_proxy_if_mac\|vm_preflight" scripts/_vm.sh && make -n backend-test | grep -q "scripts/vm.sh" && make -n backend-build | grep -q "scripts/vm.sh"'
t_k8s_preflight_vm() {
  fake_reset; echo stopped >"$FAKE_STATE/vm"
  run_capture vm_run bash -c 'source scripts/_k8s.sh; k8s_preflight core'  # ---- 34
  rc_is 1 && has_text "make vm-start" && not_called "utmctl start"
}
check "TASK-64#4 TASK-64#B2 k8s_preflight 도 VM 사전 검사를 거친다" t_k8s_preflight_vm

# ================================================================ TASK-64#5 맥의 make test → VM 안에서
t_proxy() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/test.sh
  rc_is 0 && called "cd '/repo' || exit 1" && called "setsid bash -lc 'make test'" && has_text "FAKE-REMOTE-MAKE" && lacks_text "==> repo" || return 1
  called "rsync -a --delete" && called "$ROOT/ board-rocky9.8:/repo/" && called "--exclude=node_modules/" && called "--exclude=/backend/build/" \
    && called "--exclude=.terraform/" && called "--exclude=/.claude/worktrees/" || return 1  # ---- 35
  called "--rsync-path=mkdir -p '/repo' && flock -n '/tmp/board-repo-test.lock' rsync" && called "flock -n -E 75 '/tmp/board-repo-test.lock' true" || return 1  # ---- 36
  [ "$(grep -n '^rsync' "$FAKE_STATE/calls.log" | cut -d: -f1)" -lt "$(grep -n "make test" "$FAKE_STATE/calls.log" | cut -d: -f1)" ] || { echo "rsync 가 make 보다 먼저여야 한다"; calls; return 1; }
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_MAKE_RC=3 ./scripts/test.sh
  rc_is 3 || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/test-integration.sh
  rc_is 0 && called "make test-integration"
}
check "TASK-64#5 맥의 make test·test-integration 은 사전 검사 → rsync(작업 트리 → VM /repo) → ssh board-rocky9.8 'cd /repo && make …', 종료 코드 그대로" t_proxy
t_proxy_virtiofs() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VIRTIOFS=1 ./scripts/test.sh  # ---- 37
  rc_is 0 && not_called "rsync" && called "make test" && called "findmnt -n -o FSTYPE -M '/repo'" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_RSYNC_RC=12 ./scripts/test.sh
  rc_is 1 && has_text "rsync" && not_called "make test"
}
check "TASK-64#5 /repo 가 VirtioFS 공유면 rsync 를 건너뛰고, rsync 가 실패하면 make 를 돌리지 않는다" t_proxy_virtiofs
t_proxy_virtiofs_overlay() {
  fake_reset; echo started >"$FAKE_STATE/vm"  # ---- 38
  run_capture vm_run FAKE_VIRTIOFS=1 FAKE_OVERLAY_MISSING="frontend/node_modules" ./scripts/test.sh
  rc_is 0 && has_text "WARNING" && has_text "frontend/node_modules" \
    && has_text "sudo /usr/local/sbin/rocky-install.sh --profile dev --user rocky --share-tag share --share-path /repo" && called "make test" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VIRTIOFS=1 ./scripts/test.sh
  rc_is 0 && lacks_text "WARNING" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"  # ---- 39
  run_capture vm_run FAKE_OVERLAY_MISSING="frontend/node_modules" ./scripts/test.sh
  rc_is 0 && lacks_text "WARNING"
}
check "TASK-64#5 VirtioFS 공유인데 VM 로컬 bind 덮기가 없으면 install.sh 재실행 명령을 안내한다" t_proxy_virtiofs_overlay
t96_overlay_cmd() {  # VM 에 보내는 덮기 확인 명령: 배열 원소마다 따옴표, VM 의 sh 에서 돌리면 마운트가 빠진 디렉터리만 낸다
  local d out
  d="$(mktemp -d "$TMP/ov.XXXX")"
  mkdir -p "$d/repo/frontend" "$d/repo/backend" "$d/bin"
  printf '#!/bin/sh\n[ "$2" = backend/build ]\n' >"$d/bin/mountpoint"; chmod +x "$d/bin/mountpoint"
  # shellcheck disable=SC2016 # $1·$2 는 bash -c 안에서 풀린다
  out="$(PATH="$d/bin:$PATH" bash -c 'source scripts/_vm.sh; VM_GUEST_REPO="$1"; cmd_file="$2"
    vm_ssh() { printf "%s\n" "$1" >"$cmd_file"; sh -c "$1"; }; vm_warn() { echo "WARNING: $*"; }
    vm_check_overlays' _ "$d/repo" "$d/cmd" 2>&1)"
  grep -qF "for d in 'frontend/node_modules' 'backend/build' 'backend/.gradle'; do" "$d/cmd" || { echo "명령: $(cat "$d/cmd" 2>/dev/null)"; return 1; }
  case "$out" in *"frontend/node_modules backend/.gradle"*) ;; *) echo "빠진 디렉터리: $out"; return 1 ;; esac
  case "$out" in *"backend/build"*) echo "마운트된 backend/build 를 냈다: $out"; return 1 ;; esac
}
check "TASK-96#1 TASK-99#3 VirtioFS 덮기 확인: 디렉터리 배열을 하나씩 따옴표 쳐 VM 명령에 넣고, VM 의 sh 에서 마운트가 빠진 것만 낸다" t96_overlay_cmd
t_proxy_share_unbound() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_STAGE_MOUNTED=1 ./scripts/test.sh  # ---- 40
  rc_is 0 && has_text "WARNING" && has_text "/mnt/share" && has_text "저장소를 고를 수 없다" \
    && has_text "sudo /usr/local/sbin/rocky-install.sh --profile dev --user rocky --share-tag share --share-path /repo" \
    && called "rsync -a --delete" && called "make test"
}
check "TASK-64#1 공유가 /mnt/share 에만 있고 /repo bind 가 없으면 rsync 로 계속하며 install.sh 재실행 명령을 안내한다" t_proxy_share_unbound
t_proxy_repo_ro() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_REPO_RO=1 ./scripts/test.sh  # ---- 41
  rc_is 1 && has_text "쓸 수 없다" \
    && has_text "sudo /usr/local/sbin/rocky-install.sh --profile dev --user rocky --share-tag share --share-path /repo" \
    && not_called "rsync" && not_called "make test"
}
check "TASK-64#1 TASK-99#3 /repo 를 쓸 수 없으면(공유가 빠진 뒤 root 소유) rsync 전에 install.sh 재실행 명령을 안내하고 실패한다" t_proxy_repo_ro
t_proxy_lock_busy() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_LOCK_BUSY=1 ./scripts/test.sh  # ---- 42
  rc_is 1 && has_text "다른" && has_text "/tmp/board-repo-test.lock" && not_called "rsync" && not_called "make test"
}
check "TASK-64#5 VM 안에서 다른 실행이 잠금(/tmp/board-repo-test.lock)을 잡고 있으면 rsync·make 없이 바로 실패한다" t_proxy_lock_busy
t_proxy_stopped() {
  fake_reset; echo stopped >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/test.sh
  rc_is 1 && has_text "make vm-start" && not_called "make test" && not_called "utmctl start"
}
check "TASK-64#5 TASK-64#B2 VM 이 꺼져 있으면 make test 는 켜지 않고 실패한다" t_proxy_stopped
t_proxy_worktree() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  local wt="$TMP/share/.claude/worktrees/x"; mkdir -p "$wt/scripts"
  cp scripts/test.sh scripts/_vm.sh "$wt/scripts/"; cp -R deploy "$wt/" 2>/dev/null || true
  run_capture vm_run VM_SHARE_DIR="$TMP/share" "$wt/scripts/test.sh"  # ---- 43
  rc_is 0 && called "cd '/repo/.claude/worktrees/x'" && called "$wt/ board-rocky9.8:/repo/.claude/worktrees/x/" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run VM_SHARE_DIR="$TMP/elsewhere" "$wt/scripts/test.sh"
  rc_is 1 && has_text "공유" && not_called "make test"
}
check "TASK-64#5 공유 디렉터리 아래의 경로는 /repo 기준 상대 경로로 바꾸고, 밖이면 실패한다" t_proxy_worktree
t_proxy_git_worktree() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  local sh; mkdir -p "$TMP/gshare"; sh="$(cd "$TMP/gshare" && pwd -P)"
  local wt="$sh/.claude/worktrees/x"; rm -rf "$sh"/.git "$sh"/.claude; mkdir -p "$wt/scripts" "$sh/.git/worktrees/x"
  cp scripts/test.sh scripts/_vm.sh "$wt/scripts/"; cp -R deploy "$wt/" 2>/dev/null || true
  printf '../..\n' >"$sh/.git/worktrees/x/commondir"; printf '%s/.git\n' "$wt" >"$sh/.git/worktrees/x/gitdir"
  printf 'gitdir: %s/.git/worktrees/x\n' "$sh" >"$wt/.git"  # ---- 44
  run_capture vm_run VM_SHARE_DIR="$sh" "$wt/scripts/test.sh"
  linked() { grep -qF "$sh" <<<"$(grep "ln -sfn" "$FAKE_STATE/calls.log" | grep -F "/repo")" || { echo "링크 명령 없음"; calls; return 1; }; }  # ---- 45
  rc_is 0 && linked && called "$sh/.git/ board-rocky9.8:/repo/.git/" && called "$wt/ board-rocky9.8:/repo/.claude/worktrees/x/" \
    && called "cd '/repo/.claude/worktrees/x'" || return 1
  local ln com wtl mk
  ln="$(grep -n 'ln -sfn' "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"; com="$(grep -nF "$sh/.git/ board-rocky9.8:" "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"
  wtl="$(grep -nF "$wt/ board-rocky9.8:" "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"; mk="$(grep -n "setsid bash -lc 'make test'" "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"
  [ "$ln" -lt "$mk" ] && [ "$com" -lt "$mk" ] && [ "$wtl" -lt "$mk" ] || { echo "링크($ln)·공통 .git($com)·worktree($wtl) 가 make($mk) 보다 먼저여야"; calls; return 1; }
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run VM_SHARE_DIR="$sh" FAKE_VIRTIOFS=1 "$wt/scripts/test.sh"  # ---- 46
  rc_is 0 && linked && not_called "rsync" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  local other; mkdir -p "$TMP/other/.git/worktrees/x"; other="$(cd "$TMP/other" && pwd -P)"
  printf '../..\n' >"$other/.git/worktrees/x/commondir"; printf 'gitdir: %s/.git/worktrees/x\n' "$other" >"$wt/.git"  # ---- 47
  run_capture vm_run VM_SHARE_DIR="$sh" "$wt/scripts/test.sh"
  rc_is 1 && has_text "worktree" && has_text "$other/.git" && not_called "rsync" && not_called "make test"
}
check "TASK-64#5 TASK-99#3 git worktree(.git 파일의 맥 절대 gitdir): VM 에 맥 경로 → /repo 링크 + 공통 .git 동기화, 공유 밖 공통 .git 은 거부" t_proxy_git_worktree
if command -v flock >/dev/null 2>&1 && command -v setsid >/dev/null 2>&1; then  # ---- 48
  rs() { VM_LOCK_FILE="$TMP/rlock" bash -c 'source scripts/_vm.sh; vm_remote_script "$1" "$2"' _ "$@"; }
  t_remote_rc() {
    mkdir -p "$TMP/rdir"
    local s out err rc
    s="$(rs "$TMP/rdir" 'echo OUT-LINE; echo ERR-LINE >&2; pwd; exit 3')"
    out="$(bash -c "$s" 2>"$TMP/rerr")"; rc=$?; err="$(cat "$TMP/rerr")"
    [ "$rc" = 3 ] || { echo "rc=$rc (기대 3)"; return 1; }
    [ "$out" = "OUT-LINE"$'\n'"$TMP/rdir" ] && [ "$err" = "ERR-LINE" ] || { echo "out=[$out] err=[$err]"; return 1; }  # ---- 49
  }
  check "TASK-64#5 원격 실행: 지정 디렉터리에서 명령을 돌리고 종료 코드·stdout/stderr 를 그대로 돌려준다" t_remote_rc
  t_remote_lock_busy() {
    mkdir -p "$TMP/rdir"
    flock "$TMP/rlock" sleep 30 & local holder=$!
    sleep 1
    local s rc; s="$(rs "$TMP/rdir" 'echo SHOULD-NOT-RUN')"
    run_capture bash -c "$s"
    kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
    rc_is 75 && has_text "다른" && lacks_text "SHOULD-NOT-RUN"
  }
  check "TASK-64#5 원격 실행: 잠금이 잡혀 있으면 기다리지 않고 75 로 실패한다" t_remote_lock_busy
  t_remote_watchdog() {
    mkdir -p "$TMP/rdir"; rm -f "$TMP/sleep.pid"  # ---- 50
    local s mid sp
    s="$(rs "$TMP/rdir" "sleep 317 & echo \$! >$TMP/sleep.pid; wait")"
    bash -c 'bash -c "$1"; echo after' _ "$s" >/dev/null 2>&1 & mid=$!
    for _ in $(seq 1 50); do [ -s "$TMP/sleep.pid" ] && break; sleep 0.2; done
    sp="$(cat "$TMP/sleep.pid" 2>/dev/null)"; [ -n "$sp" ] && kill -0 "$sp" || { echo "원격 명령이 시작되지 않았다"; return 1; }
    kill -9 "$mid"
    for _ in $(seq 1 30); do kill -0 "$sp" 2>/dev/null || break; sleep 0.5; done
    ! kill -0 "$sp" 2>/dev/null || { kill "$sp"; echo "부모가 죽었는데 원격 명령(sleep $sp)이 살아 있다"; return 1; }
    for _ in $(seq 1 30); do flock -n "$TMP/rlock" true && return 0; sleep 0.5; done
    echo "잠금이 풀리지 않았다"; return 1
  }
  check "TASK-64#5 원격 실행: 호출한 ssh 가 죽으면 남은 원격 명령(프로세스 그룹)을 멈추고 잠금을 푼다" t_remote_watchdog
else
  echo "  WARNING: flock·setsid 가 없어(맥) 원격 실행 스크립트 동작 검사를 건너뛴다 — VM 안 make test 에서 돈다" >&2
fi
t_proxy_optout() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run VM_PROXY=0 bash -c 'source scripts/_vm.sh; vm_proxy_if_mac "make test"; echo NOT-PROXIED'  # ---- 51
  rc_is 0 && has_text "NOT-PROXIED" && not_called "ssh"
}
check "TASK-64#5 VM_PROXY=0 이면 맥에서도 VM 으로 보내지 않는다" t_proxy_optout
t_proxy_linux() {
  fake_reset
  run_capture env PATH="$FAKE/bin:$PATH" HOME="$FAKE_HOME" VM_HOST_OS=Linux bash -c 'source scripts/_vm.sh; vm_proxy_if_mac "make test"; echo NOT-PROXIED'
  rc_is 0 && has_text "NOT-PROXIED" && not_called "ssh" && not_called "utmctl"
}
check "TASK-64#5 리눅스(VM 안·CI ubuntu)에서는 그대로 실행한다" t_proxy_linux
t_no_docker_stop_if_running() {
  local nb="$TMP/nodocker"; rm -rf "$nb"; mkdir -p "$nb"
  local c; for c in bash env dirname cat grep awk sed tr; do ln -sf "$(command -v "$c")" "$nb/$c"; done
  run_capture env PATH="$nb" VM_HOST_OS=Linux K3S_BIN="$nb/no-k3s" bash ./scripts/k8s.sh stop-if-running "make test"  # ---- 52
  rc_is 0 && lacks_text "ERROR"
}
check "TASK-64#5 컨테이너 런타임·k3s 가 없어도(CI) k8s stop-if-running 은 실패하지 않는다" t_no_docker_stop_if_running
check "TASK-64#5 CI(ubuntu)는 그대로: ci.yml 에 VM·ssh·utmctl 없음" sh -c '! grep -nE "utmctl|rocky-dev|board-rocky|VM_PROXY" .github/workflows/ci.yml'
check "TASK-64#5 VM 안 Testcontainers: DOCKER_HOST=Podman 사용자 소켓 + Ryuk privileged" sh -c "
  grep -q 'DOCKER_HOST=unix:///run/user/' $I && grep -q 'TESTCONTAINERS_RYUK_CONTAINER_PRIVILEGED=true' $I \
    && grep -q 'TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE' $I"
check "TASK-64#5 Podman API 서비스는 유휴 종료하지 않는다(--time=0 — 기본 5초 종료가 Testcontainers 연결을 끊어 Broken pipe)" sh -c "
  grep -q 'podman.service.d' $I && grep -q 'system service --time=0' $I"
check "TASK-64#5 VM 안 node_modules·backend 빌드 산출물은 VM 로컬 디렉터리(bind)로 — 맥과 섞이지 않는다" sh -c "
  grep -q 'frontend/node_modules' $I && grep -q 'backend/build' $I && grep -q 'backend/.gradle' $I && grep -q 'bind' $I"

# ================================================================ TASK-64#6 YAML→JSON 은 고정 yq
check "TASK-64#6 테스트에 ruby 가 없다" sh -c '! grep -nE "(^|[^a-z])ruby([^a-z]|$)" scripts/test/*.sh scripts/*.sh | grep -v "vm_test.sh"'
check "TASK-64#6 k8s_test 의 y2j 는 yq" grep -Eq '^y2j\(\) \{ yq ' scripts/test/k8s_test.sh
check "TASK-64#6 ci.yml 은 yq 를 버전·sha256 고정 설치하고, 버전은 install.sh 와 같다" sh -c "
  grep -Eq '^\s*YQ_VERSION: \"?[0-9.]+\"?' .github/workflows/ci.yml && grep -Eq '^\s*YQ_SHA256: [0-9a-f]{64}$' .github/workflows/ci.yml \
    && grep -Eq 'YQ_SHA256.*sha256sum -c -' .github/workflows/ci.yml || exit 1
  ci=\$(sed -nE 's/^[[:space:]]*YQ_VERSION: \"?([0-9.]+)\"?.*/\1/p' .github/workflows/ci.yml | head -n1)
  loc=\$(sed -nE 's/^YQ_VERSION=\"?([0-9.]+)\"?.*/\1/p' $I | head -n1)
  [ \"\$ci\" = \"\$loc\" ] || { echo \"ci=\$ci install=\$loc\"; exit 1; }"
if command -v yq >/dev/null 2>&1; then
  t_yq_y2j() {
    local got
    got="$(printf 'a: 1\n---\n---\nb: [x, "2"]\n' | bash -c "$(grep -E '^y2j\(\)' scripts/test/k8s_test.sh); y2j")"
    [ "$got" = '[{"a":1},{"b":["x","2"]}]' ] || { echo "got: $got"; return 1; }
  }
  check "TASK-64#6 y2j: 여러 문서 YAML → 빈 문서를 뺀 JSON 배열 한 줄" t_yq_y2j
else
  echo "  WARNING: yq 가 없어 y2j 동작 검사를 건너뛴다" >&2
fi

# ================================================================ TASK-64#7 README
t_readme() {
  local sec
  sec="$(awk '/^## 로컬 개발 환경/ { f = 1; print; next } f && /^## / { exit } f { print }' README.md)"
  [ -n "$sec" ] || { echo "README 에 '## 로컬 개발 환경' 절이 없다"; return 1; }
  local w
  for w in "make vm-create" "make vm-start" "make vm-stop" "make vm-status" "make vm-ssh" "다시 만들기" "메모리" "SELinux" "자동화" "make test" "ssh board-rocky9.8" "~/.ssh/config"; do
    grep -qF -- "$w" <<<"$sec" || { echo "README 로컬 개발 환경 절에 '$w' 가 없다"; return 1; }
  done
}
check "TASK-64#7 README 로컬 개발 환경 절(만들기·켜기·끄기·다시 만들기, 메모리 규칙, SELinux, 권한 창 1회)" t_readme
t_readme_ops() {
  local sec
  sec="$(awk '/^## 로컬 개발 환경/ { f = 1; print; next } f && /^## / { exit } f { print }' README.md)"
  grep -qF "sudo /usr/local/sbin/rocky-install.sh --profile dev --user rocky --share-tag share --share-path /repo" <<<"$sec" \
    && grep -qF "/tmp/board-repo-test.lock" <<<"$sec" && grep -qF "worktree" <<<"$sec" || { echo "README 로컬 개발 환경 절에 재실행 명령·잠금·worktree 설명이 없다"; return 1; }  # ---- 53
  awk '/^## 개발 워크플로/ { f = 1 } f && /시간 제한/ { ok = 1 } END { exit !ok }' README.md || { echo "README 개발 워크플로 절에 훅 시간 제한 안내가 없다"; return 1; }  # ---- 54
  grep -q "rsync" scripts/test.sh && ! grep -q "저장소는 VirtioFS 공유 /repo" scripts/test.sh || { echo "scripts/test.sh 머리 주석이 저장소 공유 방식을 잘못 말한다"; return 1; }  # ---- 55
}
check "TASK-64#7 README: 공유 추가 뒤 install.sh 재실행 명령·동시 실행 잠금·worktree·커밋 훅 시간 제한, test.sh 주석은 rsync 기본" t_readme_ops

N_VM=board-rocky9.8-5.14.0-687.10.1-claude  # ---- 56
N_HOST=board-rocky9-8-5-14-0-687-10-1
N_SSH=board-rocky9.8
EBPF_HOST=ebpf-wire-to-code-tracer-v2-0-0-rocky9-8
names_of() {  # ---- 57
  env -i PATH="$PATH" HOME=/h "$@" bash -c 'source scripts/_vm.sh && printf "%s\n" "$VM_NAME" "$VM_HOSTNAME" "$VM_SSH_HOST" "$VM_SSH_PUBKEY" "$VM_SSH_OLD_KEY" "$VM_KNOWN_HOSTS" "$VM_SSH_CONFIG_FILE" "$VM_CACHE_DIR"'
}
t69_names() {
  run_capture names_of
  rc_is 0 || return 1
  local want
  want="$(printf '%s\n' "$N_VM" "$N_HOST" "$N_SSH" /h/.ssh/enclave_ssh_queue_ai_claude_code.pub "/h/.ssh/${N_SSH}_ed25519" "/h/.ssh/known_hosts.$N_SSH" "/h/.ssh/config.d/$N_SSH" "/h/.cache/$N_SSH")"
  [ "$OUT" = "$want" ] || { echo "--- 기대:"; echo "$want"; echo "--- 실제:"; echo "$OUT"; return 1; }
  run_capture names_of VM_SERVICE=shop VM_OS_VERSION=9.9 VM_KERNEL_VERSION=5.14.0-700.1.1  # ---- 58
  want="$(printf '%s\n' shop-rocky9.9-5.14.0-700.1.1-claude shop-rocky9-9-5-14-0-700-1-1 shop-rocky9.9 /h/.ssh/enclave_ssh_queue_ai_claude_code.pub /h/.ssh/shop-rocky9.9_ed25519 \
    /h/.ssh/known_hosts.shop-rocky9.9 /h/.ssh/config.d/shop-rocky9.9 /h/.cache/shop-rocky9.9)"
  [ "$OUT" = "$want" ] || { echo "--- 기대:"; echo "$want"; echo "--- 실제:"; echo "$OUT"; return 1; }
}
check "TASK-69#1 이름 조합: VM $N_VM · hostname $N_HOST · ssh 별칭·옛 파일 키(TASK-70: vm-authorize 이전용)·known_hosts·config.d·캐시 $N_SSH (VM_SERVICE·VM_OS_VERSION·VM_KERNEL_VERSION 에서), 접속 공개키는 enclave-ssh-queue" t69_names
t80_owner_suffix() {  # UTM 이름 끝의 쓰는 에이전트(VM_OWNER) — hostname·ssh 별칭에는 붙지 않는다(게스트 hostname 이 신원 확인 기준)
  local o
  for o in "antigravity:board-rocky9.8-5.14.0-687.10.1-antigravity" ":board-rocky9.8-5.14.0-687.10.1"; do
    run_capture names_of VM_OWNER="${o%%:*}"
    rc_is 0 || return 1
    [ "$(sed -n 1p <<<"$OUT")" = "${o#*:}" ] || { echo "VM_OWNER='${o%%:*}' → VM 이름 $(sed -n 1p <<<"$OUT") (기대 ${o#*:})"; return 1; }
    [ "$(sed -n 2p <<<"$OUT")" = "$N_HOST" ] && [ "$(sed -n 3p <<<"$OUT")" = "$N_SSH" ] || { echo "VM_OWNER 가 hostname·ssh 별칭을 바꿨다:"; echo "$OUT"; return 1; }
  done
}
check "TASK-80#2 UTM VM 이름 끝에 VM_OWNER(기본 claude, 빈 값이면 없음)를 붙이고 hostname·ssh 별칭은 그대로다" t80_owner_suffix
t69_names_one_place() {
  grep -Eq '^VM_SERVICE="\$\{VM_SERVICE:-board\}"' scripts/_vm.sh && grep -Eq '^VM_OS_VERSION="\$\{VM_OS_VERSION:-9\.8\}"' scripts/_vm.sh \
    && grep -Eq '^VM_KERNEL_VERSION="\$\{VM_KERNEL_VERSION:-5\.14\.0-687\.10\.1\}"' scripts/_vm.sh || { echo "_vm.sh 에 VM_SERVICE·VM_OS_VERSION·VM_KERNEL_VERSION 기본값이 없다"; return 1; }  # ---- 59
  local hits; hits="$(grep -n "board-rocky" scripts/*.sh | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' || true)"
  [ -z "$hits" ] || { echo "조합된 이름을 글자로 박은 곳:"; echo "$hits"; return 1; }
}
check "TASK-69#1 서비스명·버전은 scripts/_vm.sh 한 곳에만 있고 다른 스크립트는 조합된 변수를 쓴다" t69_names_one_place
t69_hostname_limit() {
  run_capture names_of VM_SERVICE=a-very-long-service-name-that-does-not-fit-in-a-hostname
  [ "$RC" != 0 ] && has_text "63"
}
check "TASK-69#1 게스트 hostname 이 63자를 넘으면 실패한다" t69_hostname_limit

lease() { printf '{\n\tname=%s\n\tip_address=%s\n\thw_address=1,%s\n\tlease=%s\n}\n' "$@"; }
vm_ip_of() { vm_run "$@" bash -c 'source scripts/_vm.sh; vm_ip'; }
t69_vm_ip_hostname() {
  fake_reset
  { lease rocky-dev 192.168.64.13 4a:8b:97:99:1c:3 0x6a000000  # ---- 60
    lease rocky-dev 192.168.64.14 4a:8b:97:99:1c:20 0x6b000000
    lease "$N_HOST" 192.168.64.20 4a:8b:97:99:1c:30 0x69000000; } >"$FAKE_STATE/leases"
  run_capture vm_ip_of
  [ "$OUT" = 192.168.64.20 ] || { echo "vm_ip=$OUT (기대 192.168.64.20)"; return 1; }
  lease "$N_HOST" 192.168.64.21 4a:8b:97:99:1c:31 0x6c000000 >>"$FAKE_STATE/leases"  # ---- 61
  run_capture vm_ip_of
  [ "$OUT" = 192.168.64.21 ] || { echo "vm_ip=$OUT (기대 192.168.64.21 — 최신)"; return 1; }
  { lease rocky-dev 192.168.64.13 4a:8b:97:99:1c:3 0x6a000000; lease "$N_VM" 192.168.64.15 4a:8b:97:99:1c:40 0x6a000000; } >"$FAKE_STATE/leases"  # ---- 62
  run_capture vm_ip_of
  [ -z "$OUT" ] || { echo "vm_ip=$OUT (기대 빈 값)"; return 1; }
  run_capture vm_ip_of FAKE_VM_IP=192.168.64.9  # ---- 63
  [ "$OUT" = 192.168.64.9 ] || { echo "vm_ip=$OUT (기대 192.168.64.9 — utmctl 먼저)"; return 1; }
}
check "TASK-69#2 vm_ip 는 DHCP 임대를 게스트 hostname 으로 찾는다(같은 DHCP 이름 rocky-dev 둘 픽스처, 같은 hostname 둘이면 최신, utmctl 먼저)" t69_vm_ip_hostname

t69_identity_proxy() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_GUEST_HOSTNAME="$EBPF_HOST" ./scripts/test.sh
  rc_is 1 && has_text "$N_HOST" && has_text "$EBPF_HOST" && not_called "rsync" && not_called "make test" && not_called "meminfo" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_GUEST_HOSTNAME="$EBPF_HOST" ./scripts/test-integration.sh
  rc_is 1 && not_called "make test-integration" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_GUEST_HOSTNAME="$EBPF_HOST" bash -c 'source scripts/_k8s.sh; k8s_preflight core'
  rc_is 1 && has_text "$EBPF_HOST" || { calls; return 1; }
}
check "TASK-69#3 TASK-69#B1 ssh 대상 hostname 이 기대값과 다르면 make test·test-integration·k8s 사전 검사가 명령을 돌리지 않고 실패한다" t69_identity_proxy
t69_identity_ok_order() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/test.sh
  rc_is 0 || return 1
  local h m
  h="$(grep -n " hostname$" "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"; m="$(grep -n "make test" "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"
  [ -n "$h" ] && [ -n "$m" ] && [ "$h" -lt "$m" ] || { echo "hostname 확인($h)이 make($m)보다 먼저여야"; calls; return 1; }
}
check "TASK-69#3 hostname 이 맞으면 신원 확인 뒤에 VM 안 명령을 돌린다" t69_identity_ok_order
t69_identity_unreadable() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_GUEST_HOSTNAME= ./scripts/test.sh  # ---- 64
  rc_is 1 && has_text "hostname" && not_called "make test" && not_called "rsync" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_SSH_FAIL=1 ./scripts/test.sh
  rc_is 1 && not_called "make test" && not_called "rsync"
}
check "TASK-69#3 TASK-69#B1 hostname 을 읽지 못하면(빈 출력·ssh 실패) 확인되지 않은 VM 으로 보고 실패한다" t69_identity_unreadable
t69_identity_vm_cmds() {
  fake_reset; echo stopped >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_GUEST_HOSTNAME="$EBPF_HOST" ./scripts/vm.sh start  # ---- 65
  rc_is 1 && has_text "$N_HOST" && has_text "$EBPF_HOST" && lacks_text "준비됐다" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_GUEST_HOSTNAME="$EBPF_HOST" ./scripts/vm.sh ssh  # ---- 66
  rc_is 1 && has_text "$EBPF_HOST" || return 1
  ! grep -qx "ssh $N_SSH" "$FAKE_STATE/calls.log" || { echo "확인되지 않은 VM 에 ssh 로 들어갔다"; calls; return 1; }
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_GUEST_HOSTNAME="$EBPF_HOST" ./scripts/vm.sh status  # ---- 67
  rc_is 1 && has_text "$EBPF_HOST" && not_called "meminfo" && not_called "uname -r"
}
check "TASK-69#3 TASK-69#B1 hostname 이 다르면 make vm-start·vm-ssh·vm-status 도 실패하고 VM 안 명령을 돌리지 않는다" t69_identity_vm_cmds

t69_status_versions() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh status
  rc_is 0 && has_text "9.8" && has_text "5.14.0-687.10.1" && lacks_text "WARNING" || return 1
  local env_kv kv=()
  for env_kv in FAKE_GUEST_OS=9.9 FAKE_GUEST_KERNEL=5.14.0-700.1.1.el9_9.aarch64 FAKE_GUEST_KERNEL=5.14.0-687.10.11.el9_8.aarch64 \
    "FAKE_NO_ROCKY_RELEASE=1 FAKE_GUEST_OS=9.7"; do
    fake_reset; echo started >"$FAKE_STATE/vm"
    read -ra kv <<<"$env_kv"
    run_capture vm_run FAKE_VM_IP=192.168.64.7 "${kv[@]}" ./scripts/vm.sh status
    rc_is 0 && has_text "WARNING" && has_text "${env_kv##*=}" || { echo "($env_kv)"; return 1; }
  done
}
check "TASK-69#4 TASK-96#3 make vm-status 는 게스트 OS(/etc/rocky-release, 없으면 os-release)·커널(uname -r)이 이름의 버전과 다르면 경고만 한다(종료 0)" t69_status_versions

t69_hostkeyalias() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh ssh-config  # ---- 68
  rc_is 0 && grep -q "^[[:space:]]*HostKeyAlias $N_SSH\$" "$FAKE_HOME/.ssh/config.d/$N_SSH" \
    || { echo "HostKeyAlias $N_SSH 가 없다"; cat "$FAKE_HOME/.ssh/config.d/$N_SSH"; return 1; }
}
check "TASK-69#3 TASK-69#B1 생성 ssh 설정에 HostKeyAlias(별칭) — IP 가 바뀌어도 호스트 키가 고정된다" t69_hostkeyalias
# TASK-69#5·#B2 의 키 규칙(파일 키 + 암호 + 맥 키체인)은 TASK-70 이 Secretive agent 키로, TASK-80 이 enclave-ssh-queue agent 키로 바꿨다(아래 -N 검사 줄의 노트). 아직 맞는 부분 —
# 암호 없는 키를 만들지 않는다, 이제는 파일 개인키 자체를 만들지 않는다 — 은 TASK-69#5·#B2 표식을 단 채 남긴다
t70_ssh_block() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh ssh-config
  rc_is 0 || return 1
  local inc="$FAKE_HOME/.ssh/config.d/$N_SSH"
  grep -qx "Include config.d/$N_SSH" <<<"$(head -n1 "$FAKE_HOME/.ssh/config")" || { cat "$FAKE_HOME/.ssh/config"; return 1; }
  grep -q "^Host $N_SSH\$" "$inc" && grep -qx '  IdentityFile "~/.ssh/enclave_ssh_queue_ai_claude_code.pub"' "$inc" && grep -qx '  IdentitiesOnly yes' "$inc" \
    && grep -qx '  IdentityAgent "~/agent.sock"' "$inc" && grep -qx "  UserKnownHostsFile \"~/.ssh/known_hosts.$N_SSH\"" "$inc" \
    && grep -qx "  HostKeyAlias $N_SSH" "$inc" && grep -qx '  StrictHostKeyChecking accept-new' "$inc" || { cat "$inc"; return 1; }  # ---- 69
  ! grep -nE 'UseKeychain|AddKeysToAgent|_ed25519' "$inc" || { echo "키체인 옵션·파일 개인키 참조가 남았다"; return 1; }
  ! grep -niE 'secretive|maxgoedjen' "$inc" || { echo "생성 ssh 설정에 Secretive 가 남았다(TASK-80)"; return 1; }
  [ "$(grep -c '^[[:space:]]*IdentityFile' "$inc")" = 1 ] && grep -q '\.pub"$' <<<"$(grep '^[[:space:]]*IdentityFile' "$inc")" || { echo "IdentityFile 은 공개키 하나여야"; cat "$inc"; return 1; }
}
check "TASK-70#1 생성 ssh 블록: IdentityFile <enclave-ssh-queue 공개키>·IdentitiesOnly yes·IdentityAgent <VM_SSH_AGENT>(경로는 모두 따옴표), UseKeychain·AddKeysToAgent·파일 개인키 없음, HostKeyAlias·accept-new 유지" t70_ssh_block
t70_agent_default() {
  run_capture env -i PATH="$PATH" HOME=/h bash -c 'source scripts/_vm.sh && printf "%s\n" "$VM_SSH_PUBKEY" "$VM_SSH_AGENT"'
  [ "$OUT" = "$(printf '%s\n' /h/.ssh/enclave_ssh_queue_ai_claude_code.pub "/h/Library/Application Support/enclave-ssh-queue/agent.sock")" ] || { echo "$OUT"; return 1; }
  run_capture env -i PATH="$PATH" HOME=/h SSH_AUTH_SOCK=/tmp/other.sock VM_SSH_AGENT=/x/a.sock VM_SSH_PUBKEY=/x/k.pub bash -c 'source scripts/_vm.sh && printf "%s\n" "$VM_SSH_PUBKEY" "$VM_SSH_AGENT"'  # ---- 70
  [ "$OUT" = "$(printf '%s\n' /x/k.pub /x/a.sock)" ] || { echo "$OUT"; return 1; }
  run_capture env -i PATH="$PATH" HOME=/h SSH_AUTH_SOCK=/tmp/other.sock bash -c 'source scripts/_vm.sh && printf "%s\n" "$VM_SSH_AGENT"'
  [ "$OUT" = "/h/Library/Application Support/enclave-ssh-queue/agent.sock" ] || { echo "SSH_AUTH_SOCK 을 따라갔다: $OUT"; return 1; }
}
check "TASK-70#1 IdentityAgent 기본값은 enclave-ssh-queue 소켓(SSH_AUTH_SOCK 을 따르지 않는다), VM_SSH_AGENT·VM_SSH_PUBKEY 로 덮는다" t70_agent_default
check "TASK-69#5 TASK-69#B2 스크립트에 암호 없는 키 생성(ssh-keygen -N)이 없다" sh -c '! grep -nE "ssh-keygen[^#]*-N" scripts/*.sh'  # ---- 71
t70_no_file_key() {
  fake_reset
  run_capture vm_run FAKE_VM_IP=192.168.64.9 ./scripts/vm.sh create
  rc_is 0 || return 1
  not_called "ssh-keygen -t" && not_called "ssh-add --apple-use-keychain" || return 1
  local extra; extra="$(cd "$FAKE_HOME/.ssh" && find . -type f ! -name enclave_ssh_queue_ai_claude_code.pub ! -name config ! -path './config.d/*' ! -name "known_hosts.$N_SSH" | sort)"
  [ -z "$extra" ] || { echo "~/.ssh 에 생긴 파일: $extra"; return 1; }
  grep -qF -- "- $PUB_LINE" "$FAKE_STATE/seed/user-data" || { echo "seed ssh_authorized_keys 에 enclave-ssh-queue 공개키가 없다"; cat "$FAKE_STATE/seed/user-data"; return 1; }
  ! grep -nE 'ssh-keygen[^#]*-t |vm_make_key|vm_check_existing_key|VM_SSH_KEY([^_A-Z]|$)' scripts/*.sh || { echo "파일 키 생성·검사 코드가 남았다"; return 1; }
}
check "TASK-69#5 TASK-69#B2 TASK-70#3 TASK-70#B2 vm-create 는 파일 개인키를 만들지 않고(암호 없는 키는 물론) seed ssh_authorized_keys 에 enclave-ssh-queue 공개키(VM_SSH_PUBKEY)를 넣는다" t70_no_file_key
t70_create_no_pub() {
  fake_reset; rm -f "$FAKE_HOME/.ssh/enclave_ssh_queue_ai_claude_code.pub"
  run_capture vm_run FAKE_VM_IP=192.168.64.9 ./scripts/vm.sh create
  rc_is 1 && has_text "enclave_ssh_queue_ai_claude_code.pub" && has_text "enclave-ssh-queue" && not_called "curl" && not_called "osascript" && not_called "ssh-keygen -t"
}
check "TASK-70#3 TASK-70#B1 공개키가 없으면 vm-create 는 이미지 받기·VM 만들기 전에 실패하고 키를 만들지 않는다" t70_create_no_pub

# ================================================================ TASK-70#2 · B1 agent 키 확인(fail-closed)
t70_vm_cmds() {
  local c out argv=()
  for c in "./scripts/vm.sh preflight" "./scripts/vm.sh status" "./scripts/vm.sh ssh" "./scripts/vm.sh start" "./scripts/test.sh" "./scripts/vm.sh authorize"; do
    fake_reset; echo started >"$FAKE_STATE/vm"; [ "$c" = "./scripts/vm.sh start" ] && echo stopped >"$FAKE_STATE/vm"
    read -ra argv <<<"$c"
    run_capture vm_run FAKE_VM_IP=192.168.64.7 "$@" "${argv[@]}"
    out="$OUT"
    [ "$RC" != 0 ] && grep -q "^ssh " "$FAKE_STATE/calls.log" && { echo "($c) ssh 를 불렀다"; calls; return 1; }
    [ "$RC" != 0 ] || { echo "($c) rc=0"; echo "$out"; return 1; }
    not_called "utmctl start" && not_called "rsync" || { echo "($c)"; return 1; }
    [ -z "${T70_WANT:-}" ] || grep -qF -- "$T70_WANT" <<<"$out" || { echo "($c) '$T70_WANT' 없음"; echo "$out"; return 1; }
    grep -qF "enclave-ssh-queue" <<<"$out" || { echo "($c) 해결 안내(enclave-ssh-queue) 없음"; echo "$out"; return 1; }
  done
}
t70_b1_no_pub() {
  local c argv=()
  for c in "./scripts/vm.sh preflight" "./scripts/vm.sh status" "./scripts/vm.sh ssh" "./scripts/vm.sh start" "./scripts/test.sh" "./scripts/vm.sh authorize"; do
    fake_reset; rm -f "$FAKE_HOME/.ssh/enclave_ssh_queue_ai_claude_code.pub"; echo started >"$FAKE_STATE/vm"; [ "$c" = "./scripts/vm.sh start" ] && echo stopped >"$FAKE_STATE/vm"
    read -ra argv <<<"$c"
    run_capture vm_run FAKE_VM_IP=192.168.64.7 "${argv[@]}"
    [ "$RC" != 0 ] && has_text "공개키" && has_text "enclave_ssh_queue_ai_claude_code.pub" && has_text "enclave-ssh-queue" && not_called "utmctl start" || { echo "($c)"; return 1; }
    ! grep -q "^ssh " "$FAKE_STATE/calls.log" || { echo "($c) 공개키가 없는데 ssh 를 불렀다"; calls; return 1; }
  done
}
check "TASK-70#2 TASK-96#3 TASK-70#B1 공개키 파일이 없으면 preflight·status·ssh·start·make test(프록시)·authorize 가 ssh·utmctl start 전에 이유·해결(enclave-ssh-queue)을 내고 실패한다" \
  t70_b1_no_pub
t70_b1_not_in_agent() {
  T70_WANT="SHA256:FAKEFP" t70_vm_cmds FAKE_AGENT_KEYS="256 SHA256:OTHERKEY ai-sign-antigravity (ECDSA)" || return 1
  T70_WANT="EnclaveSSHQueue 앱" t70_vm_cmds FAKE_AGENT_KEYS= || return 1
  T70_WANT="~/agent.sock" t70_vm_cmds FAKE_AGENT_DOWN=1 || return 1
  T70_WANT="enclave_ssh_queue_ai_claude_code.pub" t70_vm_cmds FAKE_KEY_BAD=1
}
check "TASK-70#2 TASK-96#3 TASK-70#B1 agent(ssh-add -l)에 그 지문이 없거나 agent 소켓에 닿지 못하거나 공개키를 읽지 못하면 VM 명령 전에 지문·소켓·해결을 내고 실패한다" t70_b1_not_in_agent
t70_b1_order() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/test.sh
  rc_is 0 || return 1
  local a h
  a="$(grep -n "^ssh-add -l SOCK=$FAKE_HOME/agent.sock\$" "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"; h="$(grep -n "^ssh " "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"
  [ -n "$a" ] && [ -n "$h" ] && [ "$a" -lt "$h" ] || { echo "agent 확인($a, VM_SSH_AGENT 소켓)이 첫 ssh($h)보다 먼저여야"; calls; return 1; }
  [ "$(grep -c '^ssh-add -l' "$FAKE_STATE/calls.log")" = 1 ] || { echo "agent 확인은 한 번이면 된다"; calls; return 1; }
}
check "TASK-70#2 TASK-70#B1 agent 확인은 VM_SSH_AGENT 소켓에 묻고(SSH_AUTH_SOCK), 첫 ssh 보다 먼저, 한 번만 한다" t70_b1_order
t70_b1_stopped_first() {
  fake_reset; rm -f "$FAKE_HOME/.ssh/enclave_ssh_queue_ai_claude_code.pub"; echo stopped >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/vm.sh status
  rc_is 0 && has_text "stopped" && not_called "ssh "
}
check "TASK-70#2 꺼진 VM 의 vm-status 는 ssh 가 없어 agent 확인 없이 상태만 보인다" t70_b1_stopped_first
check "TASK-70#2 스크립트(ssh 실패 안내 vm_ssh_fail_hint 포함)에 ssh-add --apple-use-keychain·UseKeychain·AddKeysToAgent 가 없다" sh -c '! grep -nE "apple-use-keychain|UseKeychain|AddKeysToAgent" scripts/_vm.sh scripts/vm.sh'
t69_identity_unreadable_hint() {
  fake_reset; echo started >"$FAKE_STATE/vm"  # ---- 72
  run_capture vm_run FAKE_SSH_ERR="rocky@192.168.64.7: Permission denied (publickey,gssapi-keyex,gssapi-with-mic)." ./scripts/test.sh
  rc_is 1 && has_text "Permission denied" && has_text "make vm-authorize" && has_text "enclave_ssh_queue_ai_claude_code.pub" && lacks_text "make vm-start" \
    && lacks_text "ssh-add --apple-use-keychain" && not_called "make test" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"  # ---- 73
  run_capture vm_run FAKE_SSH_FAIL=1 ./scripts/test.sh
  rc_is 1 && has_text "Connection refused" && has_text "잠시 뒤" && has_text "ssh-config" && lacks_text "make vm-authorize" \
    && lacks_text "make vm-start" || return 1
  fake_reset; echo stopped >"$FAKE_STATE/vm"  # ---- 74
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_SSH_ERR="rocky@192.168.64.7: Permission denied (publickey)." ./scripts/vm.sh start
  rc_is 1 && has_text "Permission denied" && has_text "make vm-authorize" && lacks_text "make vm-start"
}
check "TASK-69#3 TASK-69#B1 TASK-70#2 hostname 을 못 읽으면 ssh 오류를 보이고 원인별로 안내한다(키는 agent 에 있는데 거부되면 make vm-authorize, 연결 거부면 부팅·IP) — make vm-start 로 돌려보내지 않는다" t69_identity_unreadable_hint
t70_agent_sign_refused_hint() {
  local e
  for e in 'sign_and_send_pubkey: signing failed for ECDSA "x.pub" from agent: agent refused operation' \
           'sign_and_send_pubkey: signing failed for ECDSA "x.pub" from agent: communication with agent failed'; do
    fake_reset; echo started >"$FAKE_STATE/vm"
    run_capture vm_run FAKE_SSH_ERR="$e
rocky@192.168.64.7: Permission denied (publickey)." ./scripts/test.sh
    rc_is 1 && has_text "enclave-ssh-queue" && has_text "승인" && lacks_text "make vm-authorize" && not_called "make test" || return 1
  done
}
check "TASK-70#2 TASK-70#B1 맥 쪽 서명 거부(agent refused operation·communication with agent failed)는 enclave-ssh-queue·승인 창을 안내하고 make vm-authorize 로 보내지 않는다" t70_agent_sign_refused_hint
ssh_count() { grep -c -- "$1" "$FAKE_STATE/calls.log" 2>/dev/null || true; }
t36_ssh_agent_retry() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_SSH_AGENT_FLAKY=2 bash -c 'source scripts/_vm.sh; vm_ssh hostname'
  rc_is 0 && has_text "board-rocky9-8-5-14-0-687-10-1" && has_text "(2/2)" && [ "$(ssh_count ' hostname$')" = 3 ] || { calls; return 1; }
  called "-o ForwardAgent=no board-rocky9.8 hostname" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_SSH_AGENT_FLAKY=9 bash -c 'source scripts/_vm.sh; vm_ssh hostname'
  rc_is 255 && has_text "communication with agent failed" && [ "$(ssh_count ' hostname$')" = 3 ] || { echo "최대 2번 더(모두 3번)"; calls; return 1; }
}
check "TASK-36#8 TASK-70#B1 vm_ssh 는 enclave-ssh-queue 응답 끊김(communication with agent failed, 종료 코드 255)이면 몇 초 뒤 최대 2번 더 하고, 그래도 안 되면 그 오류로 실패한다" t36_ssh_agent_retry
t36_ssh_no_retry_other() {
  local e
  for e in 'sign_and_send_pubkey: signing failed for ECDSA "x.pub" from agent: agent refused operation' \
           'ssh: connect to host board-rocky9.8 port 22: Connection refused' \
           'rocky@192.168.64.7: Permission denied (publickey).'; do
    fake_reset; echo started >"$FAKE_STATE/vm"
    run_capture vm_run FAKE_SSH_ERR="$e" bash -c 'source scripts/_vm.sh; vm_ssh hostname'
    rc_is 255 && [ "$(ssh_count ' hostname$')" = 1 ] && lacks_text "다시 (1/" || { echo "다시 하면 안 되는 오류: $e"; calls; return 1; }
  done
}
check "TASK-36#8 TASK-70#B1 agent refused operation(맥 잠금 화면)·연결 거부·키 거부는 다시 하지 않고 바로 실패한다(fail-closed)" t36_ssh_no_retry_other
t36_identity_agent_retry() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_SSH_AGENT_FLAKY=1 FAKE_SSH_AGENT_FLAKY_ON=" hostname" bash -c 'source scripts/_vm.sh; vm_verify_identity && echo IDENTITY-OK'
  rc_is 0 && has_text "IDENTITY-OK" && [ "$(ssh_count ' hostname$')" = 2 ] || { calls; return 1; }
}
check "TASK-36#8 TASK-70#B1 신원 확인(vm_verify_identity)도 agent 응답 끊김을 다시 해 통과한다" t36_identity_agent_retry
t36_proxy_agent_retry() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_SSH_AGENT_FLAKY=1 FAKE_SSH_AGENT_FLAKY_ON="make test" ./scripts/test.sh
  rc_is 0 && has_text "FAKE-REMOTE-MAKE" && [ "$(ssh_count "setsid bash -lc 'make test'")" = 2 ] || { calls; return 1; }
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_RSYNC_AGENT_FLAKY=1 ./scripts/test.sh
  rc_is 0 && [ "$(ssh_count '^rsync ')" = 2 ] && called "ForwardAgent=no" || { calls; return 1; }
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_MAKE_RC=2 FAKE_MAKE_STDERR="원격 출력: communication with agent failed" ./scripts/test.sh
  rc_is 2 && [ "$(ssh_count "setsid bash -lc 'make test'")" = 1 ] || { echo "원격 명령이 이미 돈 뒤에는 다시 하지 않는다"; calls; return 1; }
}
check "TASK-36#8 TASK-70#B1 맥 프록시(ssh·rsync)도 인증 단계의 agent 응답 끊김만 다시 하고, 원격 명령이 돈 뒤(종료 코드가 255 가 아님)에는 다시 돌리지 않는다" t36_proxy_agent_retry
t36_retry_only_auth_stage() {
  rm -rf "$TMP/agent-tmp"; mkdir -p "$TMP/agent-tmp"
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_MAKE_RC=255 FAKE_MAKE_STDERR="sign_and_send_pubkey: signing failed ... communication with agent failed" ./scripts/test.sh
  if ! { rc_is 255 && [ "$(ssh_count "setsid bash -lc 'make test'")" = 1 ]; }; then echo "인증은 됐는데(원격 출력에 문구만) 다시 돌렸다"; calls; return 1; fi
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_MAKE_RC=255 FAKE_MAKE_STDERR="$(printf 'line%s\n' 1 2 3 4 5 6 7 8)
communication with agent failed
rocky@x: Permission denied (publickey)." TMPDIR="$TMP/agent-tmp" ./scripts/test.sh
  if ! { rc_is 255 && [ "$(ssh_count "setsid bash -lc 'make test'")" = 1 ]; }; then echo "원격 출력 뒤쪽의 문구로 다시 돌렸다"; calls; return 1; fi
  [ -z "$(ls -A "$TMP/agent-tmp")" ] || { echo "임시 파일이 남았다:"; ls -A "$TMP/agent-tmp"; return 1; }
}
check "TASK-36#8 TASK-70#B1 다시 하기는 인증 단계 실패(앞 몇 줄에 communication with agent failed 와 Permission denied (publickey)가 함께)일 때만 — 원격 명령이 그 문구를 내고 연결이 255 로 끊겨도 다시 돌리지 않는다" t36_retry_only_auth_stage
t69_status_booting() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_SSH_FAIL=1 ./scripts/vm.sh status  # ---- 75
  rc_is 1 && has_text "192.168.64.7" && has_text "잠시 뒤" && lacks_text "make vm-start" || return 1
  ! grep -q "안 됨 — make vm-start" scripts/vm.sh || { echo "scripts/vm.sh 에 죽은 'ssh 안 됨' 분기가 남았다"; return 1; }
}
check "TASK-69#3 TASK-69#B1 vm-status 는 ssh 가 안 되면 신원 확인 실패(종료 1)로 부팅·IP 안내를 한다" t69_status_booting
t69_sonar_refuse_identity() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_GUEST_HOSTNAME="$EBPF_HOST" bash -c 'source scripts/_vm.sh; source scripts/_sonar.sh; sonar_refuse_if_running "make e2e"'  # ---- 76
  rc_is 1 && has_text "$EBPF_HOST" && has_text "make e2e" && not_called "podman ps" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run bash -c 'source scripts/_vm.sh; source scripts/_sonar.sh; sonar_refuse_if_running "make e2e"'
  rc_is 0 && called " hostname" && called "podman ps"
}
check "TASK-69#3 TASK-69#B1 맥의 sonar refuse-if-running(make e2e 등)도 podman ps 전에 신원을 확인하고, 실패면 거부한다" t69_sonar_refuse_identity

t69_docs() {
  local f hits=""
  for f in Makefile deploy/k8s/budgets.txt deploy/rocky/install.sh deploy/sonar/compose.yaml scripts/*.sh; do
    hits+="$(grep -Hn "rocky-dev" "$f" || true)"
  done
  hits+="$(grep -n "rocky-dev" README.md | grep -v "옛" | sed 's/^/README.md:/' || true)"  # ---- 77
  [ -z "$hits" ] || { echo "옛 이름 rocky-dev 가 남았다:"; echo "$hits"; return 1; }
  grep -q "$N_SSH" <<<"$(make help 2>/dev/null)" || grep -q "$N_SSH" <<<"$(grep -E '^vm-(create|start):' Makefile)" || { echo "Makefile vm-* 도움말에 새 이름이 없다"; return 1; }
  grep -q "$N_SSH" deploy/k8s/budgets.txt || { echo "budgets.txt 에 새 이름이 없다"; return 1; }
  local sec; sec="$(awk '/^## 로컬 개발 환경/ { f = 1; print; next } f && /^## / { exit } f { print }' README.md)"
  local w
  for w in "$N_VM" "$N_HOST" "$N_SSH" "VM_SERVICE" "VM_OS_VERSION" "VM_KERNEL_VERSION" "~/.ssh/${N_SSH}_ed25519" "enclave_ssh_queue_ai_claude_code.pub" "rocky-dev"; do
    grep -qF -- "$w" <<<"$sec" || { echo "README 로컬 개발 환경 절에 '$w' 가 없다"; return 1; }
  done
}
check "TASK-69#6 README·Makefile·budgets.txt(와 스크립트·설치 주석)가 새 이름을 쓰고, README 는 이름 규칙과 옛 rocky-dev 정리(직접)를 안내한다" t69_docs

# ================================================================ TASK-70#4 · B3 make vm-authorize (기존 VM 에 enclave-ssh-queue 공개키)
check "TASK-70#4 make vm-authorize 는 scripts/vm.sh authorize, DROP_OLD=1 이면 --drop-old" sh -c '
  make -n vm-authorize | grep -qx "./scripts/vm.sh authorize *" && make -n vm-authorize DROP_OLD=1 | grep -qx "./scripts/vm.sh authorize --drop-old" \
    && grep -Eq "^\.PHONY:.* vm-authorize( |$)" Makefile'
old_key() { local k="$FAKE_HOME/.ssh/${N_SSH}_ed25519"; echo "FAKE-OLD-PRIVATE" >"$k"; printf '%s\n' "$OLD_PUB_LINE" >"$k.pub"; }
t70_auth_present() {
  fake_reset; echo started >"$FAKE_STATE/vm"; old_key
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh authorize
  rc_is 0 && has_text "이미" && has_text "BatchMode" && has_text "$N_HOST" && not_called " -i " && not_called "vm-authorize-add" && not_called "vm-authorize-drop" || return 1
  grep -qx '  IdentityFile "~/.ssh/enclave_ssh_queue_ai_claude_code.pub"' "$FAKE_HOME/.ssh/config.d/$N_SSH" || { echo "ssh 설정을 새 형식으로 쓰지 않았다"; return 1; }  # ---- 78
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 VM_ASSUME_TTY=0 ./scripts/vm.sh authorize
  rc_is 0 && has_text "이미" && not_called " -i "
}
check "TASK-70#4 authorize: 새 공개키로 BatchMode 가 이미 되면(지금 실제 상태) 옛 키·터미널 없이 건너뛰고 확인만 한다(멱등)" t70_auth_present
t70_auth_add() {
  fake_reset; echo started >"$FAKE_STATE/vm"; old_key
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_NEWKEY_DENIED=1 ./scripts/vm.sh authorize
  rc_is 0 && called "-o IdentitiesOnly=yes -i $FAKE_HOME/.ssh/${N_SSH}_ed25519 $N_SSH" && called ": vm-authorize-add" && called "AAAAE2FAKEENCLAVE" \
    && called "$N_HOST" && not_called "vm-authorize-drop" && has_text "DROP_OLD=1" || return 1
  local add after
  add="$(grep -n "vm-authorize-add" "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"
  after="$(awk -v a="$add" 'NR > a && /BatchMode=yes/ && / hostname$/ { print NR; exit }' "$FAKE_STATE/calls.log")"
  [ -n "$after" ] || { echo "추가 뒤 BatchMode hostname 확인이 없다"; calls; return 1; }
  grep -qF 'if has_key "$t" "$b" "$f"; then echo "PRESENT' "$FAKE_STATE/calls.log" || { echo "이미 있으면 더하지 않는(멱등) 검사가 원격 스크립트에 없다"; calls; return 1; }  # ---- 79
}
check "TASK-70#4 TASK-99#3 authorize: 새 키가 거부되면 옛 키(ssh -o IdentitiesOnly=yes -i <옛 키>, 대화형)로 공개키를 없을 때만 더하고, BatchMode 로 다시 확인한다" t70_auth_add
t70_auth_no_tty() {
  fake_reset; echo started >"$FAKE_STATE/vm"; old_key
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_NEWKEY_DENIED=1 VM_ASSUME_TTY=0 ./scripts/vm.sh authorize
  rc_is 1 && has_text "터미널" && has_text "make vm-authorize" && not_called " -i " && not_called "vm-authorize-add" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_NEWKEY_DENIED=1 ./scripts/vm.sh authorize
  rc_is 1 && has_text "${N_SSH}_ed25519" && has_text "$PUB_LINE" && not_called "vm-authorize-add"
}
check "TASK-70#4 authorize: 옛 키가 필요한데 터미널이 없으면 맥 터미널에서 돌릴 명령을 안내하고, 옛 키 파일이 없으면 VM 콘솔에서 더할 줄을 안내하며 실패한다" t70_auth_no_tty
t70_auth_other_vm() {
  fake_reset; echo started >"$FAKE_STATE/vm"; old_key
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_GUEST_HOSTNAME="$EBPF_HOST" ./scripts/vm.sh authorize --drop-old
  rc_is 1 && has_text "$EBPF_HOST" && not_called "vm-authorize-add" && not_called "vm-authorize-drop" || return 1
  run_capture vm_run ./scripts/vm.sh authorize --bogus
  rc_is 2 && has_text "--drop-old"
}
check "TASK-70#4 authorize: 다른 VM(hostname 다름)이면 아무것도 더하거나 지우지 않고 실패한다. 모르는 인자는 사용법(종료 2)" t70_auth_other_vm
t70_b3_drop_after_verify() {
  fake_reset; echo started >"$FAKE_STATE/vm"; old_key
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_NEWKEY_DENIED=1 ./scripts/vm.sh authorize --drop-old
  rc_is 0 && called ": vm-authorize-drop" && called "AAAAC3FAKEOLDFILEKEY" && has_text "DROPPED" || return 1
  local v d
  d="$(grep -n "vm-authorize-drop" "$FAKE_STATE/calls.log" | head -n1 | cut -d: -f1)"
  v="$(awk -v d="$d" 'NR < d && /BatchMode=yes/ && / hostname$/ { n = NR } END { print n }' "$FAKE_STATE/calls.log")"
  [ -n "$v" ] || { echo "옛 키 줄 제거($d) 전에 BatchMode 확인이 없다"; calls; return 1; }
  grep -qF 'has_key "$nt" "$nb" "$tmp" ||' "$FAKE_STATE/calls.log" || { echo "제거 스크립트가 새 키가 남는지 보지 않는다"; calls; return 1; }  # ---- 80
  ! grep -q -- " -i " <<<"$(grep "vm-authorize-drop" "$FAKE_STATE/calls.log")" || { echo "옛 키 줄 제거는 새 키(BatchMode)로 해야"; calls; return 1; }
}
check "TASK-70#4 TASK-70#B3 --drop-old 는 새 키 BatchMode 확인이 성공한 뒤에만, 새 키로 접속해 옛 키 줄을 지운다(새 키 줄이 남는지 확인)" t70_b3_drop_after_verify
t70_b3_no_drop_on_fail() {
  fake_reset; echo started >"$FAKE_STATE/vm"; old_key
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_NEWKEY_DENIED=1 FAKE_APPEND_NOOP=1 ./scripts/vm.sh authorize --drop-old
  rc_is 1 && called ": vm-authorize-add" && not_called "vm-authorize-drop" && has_text "옛 키" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"; old_key; rm -f "$FAKE_HOME/.ssh/${N_SSH}_ed25519.pub"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh authorize --drop-old
  rc_is 1 && has_text "${N_SSH}_ed25519.pub" && not_called "vm-authorize-drop"
}
check "TASK-70#B3 새 키 BatchMode 확인이 실패하면 --drop-old 여도 옛 키 줄을 지우지 않고 실패한다. 옛 공개키를 몰라도 지우지 않는다" t70_b3_no_drop_on_fail

t70_auth_conn_refused() {
  fake_reset; echo started >"$FAKE_STATE/vm"; old_key
  run_capture vm_run FAKE_VM_IP=192.168.64.7 FAKE_SSH_FAIL=1 ./scripts/vm.sh authorize
  rc_is 1 && has_text "Connection refused" && has_text "잠시 뒤" && not_called " -i " && not_called "vm-authorize-add"
}
check "TASK-70#4 authorize: 새 키 접속이 Permission denied 가 아니면(연결 거부·시간 초과) 옛 키로 넘어가지 않고 부팅·IP 안내 후 멈춘다" t70_auth_conn_refused
t70_auth_other_pubkey() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  local k="$FAKE_HOME/.ssh/enclave_ssh_queue_ai_antigravity.pub"; echo "ecdsa-sha2-nistp256 AAAAE2FAKEANTIGRAVITY ai-sign-antigravity" >"$k"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 VM_SSH_PUBKEY="$k" ./scripts/vm.sh authorize
  rc_is 0 && has_text "ssh 설정의 키를 바꾼다" && has_text "enclave_ssh_queue_ai_antigravity.pub" && has_text "make test" || return 1
  grep -qF 'IdentityFile "~/.ssh/enclave_ssh_queue_ai_antigravity.pub"' "$FAKE_HOME/.ssh/config.d/$N_SSH" || { echo "설정이 바뀐 키로 쓰이지 않았다"; return 1; }
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh authorize
  rc_is 0 && lacks_text "ssh 설정의 키를 바꾼다"
}
check "TASK-70#4 authorize 를 다른 키(VM_SSH_PUBKEY)로 돌리면 ssh 설정을 그 키로 다시 쓴다고 분명히 알린다(기본 키·같은 설정이면 알리지 않는다)" t70_auth_other_pubkey
t70_b1_config_mismatch() {
  local c argv=()
  for c in "./scripts/test.sh" "./scripts/vm.sh status" "./scripts/vm.sh ssh" "./scripts/vm.sh preflight"; do
    fake_reset; echo started >"$FAKE_STATE/vm"
    printf 'Host board-rocky9.8\n  IdentityFile ~/.ssh/board-rocky9.8_ed25519\n' >"$FAKE_HOME/.ssh/config.d/$N_SSH"  # ---- 81
    read -ra argv <<<"$c"
    run_capture vm_run FAKE_VM_IP=192.168.64.7 "${argv[@]}"
    [ "$RC" != 0 ] && has_text "make vm-start" && has_text "identityagent" && not_called "make test" || { echo "($c)"; return 1; }
    ! grep -qv '^ssh -G ' < <(grep '^ssh ' "$FAKE_STATE/calls.log") || { echo "($c) 설정이 다른데 ssh 로 접속했다"; calls; return 1; }
  done
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 VM_SSH_AGENT="$FAKE_HOME/other.sock" ./scripts/vm.sh preflight
  rc_is 1 && has_text "other.sock" && has_text "make vm-start" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"; rm -f "$FAKE_HOME/.ssh/config.d/$N_SSH"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh preflight
  rc_is 1 && has_text "make vm-start" || return 1
  fake_reset; echo stopped >"$FAKE_STATE/vm"; rm -f "$FAKE_HOME/.ssh/config.d/$N_SSH"
  run_capture vm_run FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh start
  rc_is 0 && has_text "준비됐다"
}
check "TASK-70#2 TASK-96#3 TASK-70#B1 ssh 가 실제로 쓰는 설정(ssh -G 의 identityagent·identityfile)이 확인한 키·소켓과 다르면 make vm-start 를 안내하고 VM 에 접속하지 않는다(vm-start 는 설정을 다시 써서 지나간다)" \
  t70_b1_config_mismatch

# 원격(게스트) 스크립트를 이 호스트의 bash 로 실제로 돌린다 — 임시 HOME 의 authorized_keys 결과를 본다
GUEST="$TMP/guest"; mkdir -p "$GUEST/bin"
printf '#!/bin/sh\necho "${FAKE_GUEST_HOST:-board-rocky9-8-5-14-0-687-10-1}.localdomain"\n' >"$GUEST/bin/hostname"; chmod +x "$GUEST/bin/hostname"
gen_script() { env -i PATH="$PATH" HOME=/h bash -c 'source scripts/_vm.sh; "$@"' _ "$@"; }
ADD_SCRIPT="$(gen_script vm_authorize_add_script "$PUB_LINE")"  # ---- 82
DROP_SCRIPT="$(gen_script vm_authorize_drop_script "$PUB_LINE" "$OLD_PUB_LINE")"
guest_reset() { rm -rf "${GUEST:?}/home"; mkdir -p "$GUEST/home"; }
AK="$GUEST/home/.ssh/authorized_keys"
guest_ak() { mkdir -p "$GUEST/home/.ssh"; printf '%b' "$1" >"$AK"; }
guest_run() { run_capture env -i PATH="$GUEST/bin:/usr/bin:/bin" HOME="$GUEST/home" "$@" bash -c "$SCRIPT"; }
lines_are() { local want; want="$(printf '%s\n' "$@")"; [ "$(tr -d '\r' <"$AK")" = "$want" ] || { echo "--- 기대:"; echo "$want"; echo "--- 실제:"; od -c "$AK" | head -20; return 1; }; }
mode_600() { [ "$(stat -c %a "$AK" 2>/dev/null || stat -f %Lp "$AK")" = 600 ] || { echo "authorized_keys 권한이 600 이 아니다"; return 1; }; }
t70_guest_add() {
  SCRIPT="$ADD_SCRIPT"
  guest_reset; guest_run
  rc_is 0 && has_text "ADDED" && lines_are "$PUB_LINE" && mode_600 || { echo "(파일 없음)"; return 1; }
  guest_run
  rc_is 0 && has_text "PRESENT" && lines_are "$PUB_LINE" || { echo "(다시 돌림)"; return 1; }
  guest_reset; guest_ak "$OLD_PUB_LINE"
  guest_run
  rc_is 0 && has_text "ADDED" && lines_are "$OLD_PUB_LINE" "$PUB_LINE" || { echo "(끝 줄바꿈 없음)"; return 1; }
  guest_run
  rc_is 0 && has_text "PRESENT" && lines_are "$OLD_PUB_LINE" "$PUB_LINE" || { echo "(끝 줄바꿈 없음 뒤 다시)"; return 1; }
  guest_reset; guest_ak "$OLD_PUB_LINE\r\n$PUB_LINE\r\n"; cp "$AK" "$GUEST/before"
  guest_run
  rc_is 0 && has_text "PRESENT" && cmp -s "$AK" "$GUEST/before" || { echo "(CRLF, 이미 있음)"; return 1; }
  guest_reset; guest_ak "$OLD_PUB_LINE\r\n"
  guest_run
  rc_is 0 && has_text "ADDED" && lines_are "$OLD_PUB_LINE" "$PUB_LINE" || { echo "(CRLF, 옛 키만)"; return 1; }
  guest_reset; guest_ak "$OLD_PUB_LINE\n"
  guest_run
  rc_is 0 && has_text "ADDED" && lines_are "$OLD_PUB_LINE" "$PUB_LINE" || { echo "(옛 키만)"; return 1; }
  guest_reset; guest_ak "ssh-ed25519 AAAAOTHER note-AAAAE2FAKEENCLAVE\n"  # ---- 83
  guest_run
  rc_is 0 && has_text "ADDED" && lines_are "ssh-ed25519 AAAAOTHER note-AAAAE2FAKEENCLAVE" "$PUB_LINE" || { echo "(본문이 다른 줄의 일부)"; return 1; }
  guest_reset; guest_ak "$OLD_PUB_LINE\n"; cp "$AK" "$GUEST/before"
  guest_run FAKE_GUEST_HOST="$EBPF_HOST"
  [ "$RC" = 3 ] && cmp -s "$AK" "$GUEST/before" || { echo "(다른 VM) rc=$RC"; return 1; }
}
check "TASK-70#4 게스트 추가 스크립트를 실제로 돌린다: 파일 없음·끝 줄바꿈 없음·CRLF·이미 있음·옛 키만·본문이 다른 줄의 일부 — 줄 전체(종류+본문)로 비교하고 없을 때만 새 줄로 더한다, 다른 VM 이면 그대로" t70_guest_add
t70_guest_drop() {
  SCRIPT="$DROP_SCRIPT"
  guest_reset; guest_ak "$OLD_PUB_LINE\n$PUB_LINE"
  guest_run
  rc_is 0 && has_text "DROPPED" && lines_are "$PUB_LINE" && mode_600 || { echo "(옛+새, 끝 줄바꿈 없음)"; return 1; }
  guest_reset; guest_ak "$OLD_PUB_LINE\r\n$PUB_LINE\r\n"
  guest_run
  rc_is 0 && has_text "DROPPED" && lines_are "$PUB_LINE" || { echo "(CRLF)"; return 1; }
  guest_reset; guest_ak "$OLD_PUB_LINE\n"; cp "$AK" "$GUEST/before"
  guest_run
  [ "$RC" != 0 ] && cmp -s "$AK" "$GUEST/before" && lacks_text "DROPPED" || { echo "(옛 키만 — 지우면 잠긴다) rc=$RC"; return 1; }
  guest_reset; guest_ak "ssh-ed25519 AAAAOTHER note-AAAAE2FAKEENCLAVE\n$OLD_PUB_LINE\n"; cp "$AK" "$GUEST/before"
  guest_run
  [ "$RC" != 0 ] && cmp -s "$AK" "$GUEST/before" || { echo "(새 키 본문이 다른 줄의 일부일 뿐)"; return 1; }
  guest_reset
  guest_run
  [ "$RC" != 0 ] && [ ! -e "$AK" ] || { echo "(파일 없음) rc=$RC"; return 1; }
  guest_reset; guest_ak "$OLD_PUB_LINE\n$PUB_LINE\n"; cp "$AK" "$GUEST/before"
  guest_run FAKE_GUEST_HOST="$EBPF_HOST"
  [ "$RC" = 3 ] && cmp -s "$AK" "$GUEST/before" || { echo "(다른 VM) rc=$RC"; return 1; }
}
check "TASK-70#B3 게스트 제거 스크립트를 실제로 돌린다: 옛 키 줄만 지우고(CRLF·끝 줄바꿈 없음 포함) 새 키 줄이 없으면(옛 키만·파일 없음) 바꾸지 않고 실패, 다른 VM 이면 그대로" t70_guest_drop

# ================================================================ TASK-70#5 문서
t70_readme() {
  local sec w
  sec="$(awk '/^## 로컬 개발 환경/ { f = 1; print; next } f && /^## / { exit } f { print }' README.md)"
  for w in "~/.ssh/enclave_ssh_queue_ai_claude_code.pub" "VM_SSH_PUBKEY" "VM_SSH_AGENT" "IdentityAgent" "enclave-ssh-queue" "make vm-authorize" "DROP_OLD=1" \
    "~/.ssh/board-rocky9.8_ed25519" ".bak-task70" "ai-sign-antigravity" "TASK-70"; do
    grep -qF -- "$w" <<<"$sec" || { echo "README 로컬 개발 환경 절에 '$w' 가 없다"; return 1; }
  done
  for w in "UseKeychain yes" "ssh-add --apple-use-keychain" "AddKeysToAgent"; do
    ! grep -qF -- "$w" <<<"$sec" || { echo "README 에 옛 키체인 안내 '$w' 가 남았다"; return 1; }
  done
  grep -qF "enclave_ssh_queue_ai_claude_code.pub" <<<"$(grep -E '^\| ssh 별칭' <<<"$sec")" || { echo "이름 표의 키 칸이 enclave-ssh-queue 공개키가 아니다"; return 1; }
  ! grep -rnE 'VM_SSH_KEY([^_A-Z]|$)' scripts/*.sh Makefile README.md || { echo "VM_SSH_KEY 가 남았다"; return 1; }
}
check "TASK-70#5 README: 이름 표·키 절(enclave-ssh-queue 공개키·IdentityAgent·VM_SSH_PUBKEY·VM_SSH_AGENT), make vm-authorize, 옛 파일 키·.bak-task70 직접 정리, ai-sign-antigravity" t70_readme

# ================================================================ TASK-80 agent 를 Secretive 에서 enclave-ssh-queue 로
t80_no_secretive_code() {  # 실행 줄(주석 밖)에 Secretive 경로·이름이 남지 않는다 — 설명 주석의 이력(TASK-70)은 남겨 둔다
  local files hits; mapfile -t files < <(git ls-files 'scripts/*.sh' 'deploy/*' Makefile | grep -v '^scripts/test/')
  hits="$(grep -nE 'Secretive|secretive_|maxgoedjen' "${files[@]}" | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' || true)"
  [ -z "$hits" ] || { echo "실행 줄에 Secretive 가 남았다:"; echo "$hits"; return 1; }
}
check "TASK-80#1 scripts(테스트 밖)·deploy·Makefile 의 실행 줄에 Secretive 경로·이름이 없다(기본값·안내는 enclave-ssh-queue — 기본값은 TASK-70#1 검사)" t80_no_secretive_code
t80_readme() {
  ! grep -nE 'secretive_|maxgoedjen' README.md || { echo "README 에 옛 Secretive 경로가 남았다"; return 1; }
  grep -qF 'IdentityAgent "~/Library/Application Support/enclave-ssh-queue/agent.sock"' README.md || { echo "README ssh 블록의 IdentityAgent 가 enclave-ssh-queue 소켓이 아니다"; return 1; }
  grep -qF '옛 키 `~/.ssh/rocky-dev_ed25519*`는 **지우지 않는다**' README.md || { echo "README 가 rocky-dev_ed25519 를 지우지 말라고 하지 않는다(ebpf VM 이 쓴다)"; return 1; }
  local cleanup; cleanup="$(awk '/^옛 이름에서 옮기기/ { f = 1 } f && index($0, "**지우지 않는다**") { exit } f { print }' README.md)"
  [ -n "$cleanup" ] || { echo "README 에 '옛 이름에서 옮기기' 문단이 없다"; return 1; }
  ! grep -qF 'rocky-dev_ed25519' <<<"$cleanup" || { echo "README 정리 목록에 rocky-dev_ed25519 가 다시 들어갔다"; return 1; }
}
check "TASK-80#3 README: Secretive 경로 없음, ssh 블록은 enclave-ssh-queue 소켓, 옛 rocky-dev_ed25519 는 지우지 않는다(ebpf VM 이 쓴다)" t80_readme
t80_agent_path_space() {  # 기본 소켓 경로에는 빈칸이 있다(Application Support) — 설정 쓰기·ssh -G 읽기·agent 묻기를 그 경로로 끝까지 돌린다
  local sock="$FAKE_HOME/Library/Application Support/enclave-ssh-queue/agent.sock" inc="$FAKE_HOME/.ssh/config.d/$N_SSH" g
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run VM_SSH_AGENT="$sock" FAKE_VM_IP=192.168.64.7 ./scripts/vm.sh ssh-config
  rc_is 0 || return 1
  grep -qxF '  IdentityAgent "~/Library/Application Support/enclave-ssh-queue/agent.sock"' "$inc" || { echo "IdentityAgent 줄이 따옴표 친 빈칸 경로가 아니다"; cat "$inc"; return 1; }
  run_capture vm_run VM_SSH_AGENT="$sock" ./scripts/vm.sh preflight
  rc_is 0 || return 1
  grep -qxF "ssh-add -l SOCK=$sock" "$FAKE_STATE/calls.log" || { echo "agent 에 빈칸 경로 그대로 묻지 않았다"; calls; return 1; }
  # 진짜 OpenSSH 가 생성 파일을 같은 경로로 읽는지(접속하지 않는다, ~ 는 진짜 홈으로 풀린다)
  if [ -x /usr/bin/ssh ]; then
    g="$(/usr/bin/ssh -F "$inc" -G "$N_SSH" 2>/dev/null)"
    grep -qE '^identityagent .*/Library/Application Support/enclave-ssh-queue/agent\.sock$' <<<"$g" || { echo "진짜 ssh -G 가 소켓 경로를 다르게 읽었다:"; grep -i identityagent <<<"$g"; return 1; }
  fi
}
check "TASK-80#1 agent 소켓 경로의 빈칸: 생성 설정은 따옴표, ssh -G·preflight·ssh-add 가 경로를 통째로 쓴다(진짜 OpenSSH 로도 읽어 본다)" t80_agent_path_space

# TASK-69 DoD: D1 은 shellcheck 를 직접 돌리고, D2~D4 는 실제 VM·리뷰에서 얻은 증거가 카드 Implementation Notes 에 남았는지 본다
if command -v shellcheck >/dev/null 2>&1; then
  check "TASK-69#D1 바뀐 VM 스크립트·테스트가 shellcheck 경고 0" shellcheck scripts/_vm.sh scripts/vm.sh scripts/_hosts.sh scripts/_sonar.sh scripts/test.sh scripts/test/vm_test.sh
fi
t69_card_notes() {
  local card; card="$(find backlog/tasks -maxdepth 1 -name 'task-69 -*.md' | head -n1)"
  [ -n "$card" ] || { echo "TASK-69 카드 없음"; return 1; }
  NEEDLE="$1" awk '/^## Implementation Notes/ { f = 1 } f && index($0, ENVIRON["NEEDLE"]) { ok = 1 } END { exit !ok }' "$card"  # 파이프 없이(TASK-81: SIGPIPE)
}
check "TASK-69#D2 ebpf VM 을 켠 채 vm-status 가 우리 VM(hostname $N_HOST)을 골랐다는 출력이 노트에 있다" t69_card_notes "(게스트 hostname $N_HOST)"
check "TASK-69#D3 make test 녹색 요약(all tests passed)이 노트에 있다" t69_card_notes "make test(VM) all tests passed"
check "TASK-69#D4 독립 리뷰 지적 반영 기록이 노트에 있다" t69_card_notes "독립 리뷰 서브에이전트 지적"

# TASK-70 DoD: D1 은 shellcheck 를 직접 돌리고, D2~D4 는 실제 VM·리뷰에서 얻은 증거가 카드 노트에 남았는지 본다
if command -v shellcheck >/dev/null 2>&1; then
  check "TASK-70#D1 바뀐 VM 스크립트·테스트가 shellcheck 경고 0" shellcheck -x scripts/_vm.sh scripts/vm.sh scripts/test/vm_test.sh
fi
t70_card_notes() {
  local card; card="$(find backlog/tasks -maxdepth 1 -name 'task-70 -*.md' | head -n1)"
  [ -n "$card" ] || { echo "TASK-70 카드 없음"; return 1; }
  NEEDLE="$1" awk '/^## Implementation Notes/ { f = 1 } f && index($0, ENVIRON["NEEDLE"]) { ok = 1 } END { exit !ok }' "$card"  # 파이프 없이(TASK-81: SIGPIPE)
}
check "TASK-70#D2 실 VM 에서 키체인 없이 BatchMode hostname 이 성공한 출력이 노트에 있다" t70_card_notes "→ $N_HOST (키체인 없이 성공)"
check "TASK-70#D3 make test 녹색 요약이 노트에 있다" t70_card_notes "make test(VM) all tests passed"
check "TASK-70#D4 독립 리뷰 지적 반영 기록이 노트에 있다" t70_card_notes "독립 리뷰 서브에이전트 지적"

# ================================================================ TASK-36#10 맥 브라우저: VM IP + /etc/hosts 이름 하나(board.local), 포트 포워딩 없음
HF="$TMP/hosts"
t36_hosts_ok() {
  printf '127.0.0.1 localhost\n192.168.64.9 board.local  # board\n' >"$HF"
  run_capture env HOSTS_FILE="$HF" bash -c 'source scripts/_hosts.sh; hosts_check 192.168.64.9'
  rc_is 0 && has_text "http://board.local" && lacks_text "WARNING"
}
check "TASK-36#10 /etc/hosts 의 board.local 이 VM IP 와 같으면 한 줄로 확인한다" t36_hosts_ok
t36_hosts_fix() {
  local cmd case
  for case in missing stale; do
    if [ "$case" = missing ]; then printf '127.0.0.1 localhost\n10.0.0.5 other.local\n' >"$HF"
    else printf '127.0.0.1 localhost\n192.168.64.3 board.local\n10.0.0.5 other.local\n' >"$HF"; fi
    run_capture env HOSTS_FILE="$HF" bash -c 'source scripts/_hosts.sh; hosts_check 192.168.64.9'
    rc_is 1 && has_text "board.local" && has_text "192.168.64.9" && has_text "dscacheutil -flushcache" && has_text "고치지 않는다" || return 1
    [ "$case" = missing ] || has_text "192.168.64.3" || return 1
    cmd="$(bash -c 'source scripts/_hosts.sh; hosts_fix_cmd 192.168.64.9')"
    case "$cmd" in "sudo sh -c "*) ;; *) echo "명령이 sudo sh -c 로 시작하지 않는다: $cmd"; return 1 ;; esac
    cmd="${cmd#sudo }"; cmd="${cmd//\/etc\/hosts/$HF}"
    if [ "$(uname -s)" = Darwin ]; then zsh -c "$cmd" && zsh -c "$cmd"; else bash -c "${cmd//sed -i \'\' /sed -i }" && bash -c "${cmd//sed -i \'\' /sed -i }"; fi || { echo "안내 명령 실행 실패: $cmd"; return 1; }
    [ "$(grep -c 'board\.local' "$HF")" = 1 ] && grep -qx '192.168.64.9 board.local' "$HF" && grep -qx '10.0.0.5 other.local' "$HF" \
      && grep -qx '127.0.0.1 localhost' "$HF" || { echo "--- $case:"; cat "$HF"; return 1; }
  done
  cmp -s /etc/hosts "$HF" && { echo "진짜 /etc/hosts 를 건드렸다?"; return 1; }; return 0
}
check "TASK-36#10 board.local 이 없거나 다른 IP 면 그대로 붙여 넣을 수정 명령을 안내한다(스크립트는 고치지 않는다 — 두 번 돌려도 한 줄, 다른 줄은 그대로)" t36_hosts_fix
t36_hosts_fix_mixed() {
  local cmd
  printf '%s\n' '127.0.0.1 localhost board.local' '::1 localhost' '192.168.64.3 board.local # 옛 VM' '10.0.0.5 other.local board.local api.local' \
    '10.0.0.6 board.localdomain' >"$HF"
  cmd="$(bash -c 'source scripts/_hosts.sh; hosts_fix_cmd 192.168.64.9')"
  cmd="${cmd#sudo }"; cmd="${cmd//\/etc\/hosts/$HF}"
  if [ "$(uname -s)" = Darwin ]; then zsh -c "$cmd" && zsh -c "$cmd"; else bash -c "${cmd//sed -i \'\' /sed -i }" && bash -c "${cmd//sed -i \'\' /sed -i }"; fi || { echo "안내 명령 실행 실패: $cmd"; return 1; }
  if ! { grep -qx '127.0.0.1 localhost' "$HF" && grep -qx '::1 localhost' "$HF" && grep -qx '10.0.0.5 other.local api.local' "$HF" \
    && grep -qx '10.0.0.6 board.localdomain' "$HF" && ! grep -q '192.168.64.3' "$HF" \
    && [ "$(grep -cE '(^|[[:space:]])board\.local([[:space:]]|$)' "$HF")" = 1 ] && grep -qx '192.168.64.9 board.local' "$HF"; }; then
    echo "--- hosts:"; cat "$HF"; return 1
  fi
}
check "TASK-36#10 hosts 수정 명령은 board.local 이름만 빼고(localhost 같은 다른 이름이 있는 줄은 남긴다) IP 만 남은 줄만 지운 뒤 새 줄을 더한다" t36_hosts_fix_mixed
t36_hosts_ip_validated() {
  local bad
  for bad in '1.2.3.4; rm -rf ~' '1.2.3.4'"'"' && id' 'board.local' '1.2.3' ''; do
    run_capture bash -c 'source scripts/_hosts.sh; hosts_fix_cmd "$1"' _ "$bad"
    if ! { rc_is 1 && lacks_text "sudo"; }; then echo "검증 없이 명령을 만들었다: $bad"; return 1; fi
    run_capture env HOSTS_FILE="$HF" bash -c 'source scripts/_hosts.sh; hosts_check "$1"' _ "$bad"
    if ! { rc_is 1 && lacks_text "sudo sh"; }; then echo "hosts_check 가 이상한 IP 로 명령을 안내했다: $bad"; return 1; fi
  done
  fake_reset
  lease "$N_HOST" '192.168.64.9;touch /tmp/x' 4a:8b:97:99:1c:30 0x69000000 >"$FAKE_STATE/leases"
  run_capture vm_ip_of
  if ! { rc_is 0 && [ -z "$OUT" ]; }; then echo "DHCP 임대의 이상한 IP 를 그대로 냈다: $OUT"; return 1; fi
  lease "$N_HOST" 192.168.64.9 4a:8b:97:99:1c:30 0x69000000 >"$FAKE_STATE/leases"
  run_capture vm_ip_of
  [ "$OUT" = 192.168.64.9 ] || { echo "정상 IP 를 읽지 못했다: $OUT"; return 1; }
}
check "TASK-36#10 VM IP(DHCP 임대에서 읽은 값 포함)는 IPv4 형식만 쓴다 — 사람이 sudo 로 붙여 넣을 명령에 다른 글자가 들어가지 않게" t36_hosts_ip_validated
check "TASK-36#10 hosts 수정 안내(관리자 권한)는 _hosts.sh 에만 있고 vm.sh·_vm.sh 에는 없다, 스크립트는 /etc/hosts 에 쓰지 않는다" sh -c '
  grep -q "source.*_hosts.sh" scripts/vm.sh && ! grep -n "/etc/hosts" scripts/vm.sh scripts/_vm.sh \
    && ! grep -vE "^[[:space:]]*#|printf|echo|sudo dscacheutil" scripts/_hosts.sh | grep -Eq ">>? *\"?(/etc/hosts|\\\$HOSTS_FILE)"'
t36_vm_start_hosts() {
  fake_reset; echo started >"$FAKE_STATE/vm"; printf '192.168.64.3 board.local\n' >"$HF"
  run_capture vm_run FAKE_VM_IP=192.168.64.9 HOSTS_FILE="$HF" ./scripts/vm.sh start
  rc_is 0 && has_text "board.local" && has_text "192.168.64.3" && has_text "192.168.64.9" && has_text "dscacheutil" || return 1
  printf '192.168.64.9 board.local\n' >"$HF"
  run_capture vm_run FAKE_VM_IP=192.168.64.9 HOSTS_FILE="$HF" ./scripts/vm.sh status
  rc_is 0 && has_text "http://board.local" && lacks_text "dscacheutil"
}
check "TASK-36#10 make vm-start·vm-status 는 hosts 의 board.local 과 VM IP 를 비교해 다르면 갱신 명령을 안내한다(실패하지 않는다)" t36_vm_start_hosts
t36_k8s_smoke_mac() {
  fake_reset; echo started >"$FAKE_STATE/vm"; printf '192.168.64.9 board.local\n' >"$HF"
  run_capture vm_run FAKE_VM_IP=192.168.64.9 HOSTS_FILE="$HF" FAKE_IMAGE_BODY='{"status":"UP"}' ./scripts/k8s.sh smoke
  rc_is 0 && called "make k8s-smoke" && called "-H Host: board.local http://192.168.64.9:80/api/actuator/health" \
    && called "http://board.local/api/actuator/health" && has_text "맥에서" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"; : >"$HF"
  run_capture vm_run FAKE_VM_IP=192.168.64.9 HOSTS_FILE="$HF" FAKE_IMAGE_BODY='{"status":"UP"}' ./scripts/k8s.sh smoke
  rc_is 0 && called "-H Host: board.local http://192.168.64.9:80/api/actuator/health" && not_called "curl -sS --max-time 5 http://board.local" && has_text "dscacheutil" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.9 HOSTS_FILE="$HF" FAKE_IMAGE_BODY='{"status":"DOWN"}' SMOKE_TIMEOUT=0 ./scripts/k8s.sh smoke
  rc_is 1 && has_text "DOWN"
}
check "TASK-36#10 맥의 make k8s-smoke 는 VM 안 스모크 뒤 맥에서 VM IP(Host: board.local)로, hosts 가 맞으면 http://board.local 로도 health UP 을 확인한다" t36_k8s_smoke_mac
t36_k8s_up_hosts() {
  fake_reset; echo started >"$FAKE_STATE/vm"; : >"$HF"
  run_capture vm_run FAKE_VM_IP=192.168.64.9 HOSTS_FILE="$HF" ./scripts/k8s.sh up
  rc_is 0 && called "make k8s-up" && has_text "dscacheutil" || return 1
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.9 HOSTS_FILE="$HF" FAKE_MAKE_RC=3 ./scripts/k8s.sh up
  rc_is 3
}
check "TASK-36#10 맥의 make k8s-up·k8s-status 는 VM 안 실행 뒤 hosts 를 확인한다(VM 안 실패 코드는 그대로)" t36_k8s_up_hosts

# ================================================================ TASK-36#9 dev-db·dev-storage·dev-db-down·e2e 는 맥에서 VM 안 podman compose 로
t36_dev_proxy() {
  local t
  for t in db storage down; do
    fake_reset; echo started >"$FAKE_STATE/vm"
    run_capture vm_run FAKE_VM_IP=192.168.64.9 POSTGRES_PORT=5433 POSTGRES_PASSWORD=leak-pw-1 ./scripts/dev-stack.sh "$t"
    local tgt="dev-$t"; [ "$t" = down ] && tgt=dev-db-down
    rc_is 0 && called "rsync" && called "make $tgt" && called "POSTGRES_PORT=" && called "5433" && not_called "leak-pw-1" && not_called "podman" || { echo "dev-stack $t"; return 1; }
    [ "$t" = down ] || has_text "192.168.64.9" || return 1
  done
  fake_reset; echo stopped >"$FAKE_STATE/vm"
  run_capture vm_run ./scripts/dev-stack.sh db
  rc_is 1 && has_text "make vm-start" && not_called "make dev-db"
}
check "TASK-36#9 TASK-96#3 맥의 dev-db·dev-storage·dev-db-down 은 VM 사전 검사(신원 확인)·동기화 뒤 VM 안 make 로 돈다(비밀값은 ssh 명령줄에 없다), 끝나면 VM IP 를 알린다" t36_dev_proxy
t36_e2e_proxy() {
  fake_reset; echo started >"$FAKE_STATE/vm"
  run_capture vm_run FAKE_VM_IP=192.168.64.9 ./scripts/e2e.sh -g "OTP flow" --headed
  local want
  want="$(bash -c 'source scripts/_vm.sh; vm_q "./scripts/e2e.sh $(vm_q -g) $(vm_q "OTP flow") $(vm_q --headed)"')"
  if ! { rc_is 0 && called "setsid bash -lc $want" && not_called "docker" && not_called "podman" && not_called "gradlew"; }; then echo "기대: $want"; return 1; fi
  bash -c 'eval "set -- $1"; [ "$#" = 3 ] && [ "$2" = "OTP flow" ]' _ "$(bash -c 'source scripts/_vm.sh; printf "%s %s %s" "$(vm_q -g)" "$(vm_q "OTP flow")" "$(vm_q --headed)"')" \
    || { echo "인자 경계가 VM 에서 유지되지 않는다"; return 1; }
}
check "TASK-36#9 맥의 make e2e 는 VM 안에서 돈다(compose·백엔드·next dev·Playwright 모두 VM, 인자는 하나씩 인용해 -g \"OTP flow\" 같은 공백도 그대로)" t36_e2e_proxy
DS="$TMP/devstack"; mkdir -p "$DS/bin"
cat >"$DS/bin/podman" <<'SH'
#!/usr/bin/env bash
printf 'podman %s\n' "$*" >>"$FAKE_STATE/calls.log"
SH
chmod +x "$DS/bin/podman"
t36_dev_linux() {
  fake_reset
  run_capture env PATH="$DS/bin:$PATH" VM_HOST_OS=Linux ./scripts/dev-stack.sh db
  rc_is 0 && called "podman compose -f $ROOT/docker-compose.yml up -d --wait postgres" || return 1
  fake_reset
  run_capture env PATH="$DS/bin:$PATH" VM_HOST_OS=Linux ./scripts/dev-stack.sh storage
  rc_is 0 && called "podman compose -f $ROOT/docker-compose.yml up -d --wait minio" && called "podman compose -f $ROOT/docker-compose.yml run --rm minio-init" || return 1
  fake_reset
  run_capture env PATH="$DS/bin:$PATH" VM_HOST_OS=Linux ./scripts/dev-stack.sh down
  rc_is 0 && called "podman compose -f $ROOT/docker-compose.yml down"
}
check "TASK-36#9 VM 안(리눅스)에서는 podman compose 로 PostgreSQL·MinIO(버킷 준비)를 띄우고 내린다" t36_dev_linux
t36_host_env() {
  local out
  fake_reset; echo started >"$FAKE_STATE/vm"
  out="$(vm_run FAKE_VM_IP=192.168.64.9 DB_URL=jdbc:postgresql://localhost:5432/board UPLOADS_ENDPOINT=http://127.0.0.1:9000 \
    UPLOADS_PUBLIC_BASE_PATH=http://localhost:9000/board-uploads/uploads/ ./scripts/dev-stack.sh host-env 2>/dev/null)"
  ( eval "$out" && [ "$DB_URL" = jdbc:postgresql://192.168.64.9:5432/board ] && [ "$UPLOADS_ENDPOINT" = http://192.168.64.9:9000 ] \
    && [ "$UPLOADS_PUBLIC_BASE_PATH" = http://192.168.64.9:9000/board-uploads/uploads/ ] ) || { echo "$out"; return 1; }
  out="$(vm_run FAKE_VM_IP=192.168.64.9 POSTGRES_PORT=5433 ./scripts/dev-stack.sh host-env 2>/dev/null)"
  grep -qF "DB_URL='jdbc:postgresql://192.168.64.9:5433/board'" <<<"$out" || { echo "기본 DB_URL: $out"; return 1; }
  out="$(vm_run FAKE_VM_IP=192.168.64.9 DB_URL=jdbc:postgresql://db.example:5432/x ./scripts/dev-stack.sh host-env 2>/dev/null)"
  ! grep -q "DB_URL" <<<"$out" || { echo "localhost 가 아닌 주소를 바꿨다: $out"; return 1; }
  out="$(env PATH="$FAKE/bin:$PATH" VM_HOST_OS=Linux DB_URL=jdbc:postgresql://localhost:5432/board ./scripts/dev-stack.sh host-env 2>/dev/null)"
  [ -z "$out" ] || { echo "리눅스에서 바꿨다: $out"; return 1; }
}
check "TASK-36#9 맥의 backend-run 은 localhost 로 적힌 DB·MinIO 주소를 VM IP 로 바꿔 붙는다(다른 주소·리눅스는 그대로)" t36_host_env
check "TASK-36#9 Makefile: dev-db·dev-storage·dev-db-down 은 scripts/dev-stack.sh, backend-run 은 host-env, docker compose 를 직접 부르지 않는다" sh -c '
  make -n dev-db | grep -q "scripts/dev-stack.sh db" && make -n dev-storage | grep -q "scripts/dev-stack.sh storage" \
    && make -n dev-db-down | grep -q "scripts/dev-stack.sh down" && make -n backend-run | grep -q "dev-stack.sh host-env" \
    && ! grep -nE "^\s+.*docker compose" Makefile'
E2R="$TMP/e2e-root"; E2LOG="$TMP/e2e-calls.log"  # ---- 84
mkdir -p "$E2R/scripts" "$E2R/bin" "$E2R/backend/build/libs" "$E2R/frontend/e2e"
cp scripts/e2e.sh scripts/_vm.sh scripts/_proc.sh "$E2R/scripts/"
: >"$E2R/backend/build/libs/board.jar"
for s in scripts/k8s.sh scripts/sonar.sh scripts/frontend-deps.sh backend/gradlew bin/podman bin/npx; do
  printf '#!/usr/bin/env bash\necho "%s $*" >>"%s"\n' "${s##*/}" "$E2LOG" >"$E2R/$s"
done
for s in java node; do  # ---- 85
  printf '#!/usr/bin/env bash\n{ echo "%s $*"; env | sed -n "s/^UPLOADS_API/%s-env UPLOADS_API/p"; } >>"%s"\necho "app.admin.email 의 LOCAL 계정(user=1)을 ADMIN 으로 올렸다"\nexec sleep 30\n' \
    "$s" "$s" "$E2LOG" >"$E2R/bin/$s"
done
cat >"$E2R/bin/curl" <<SH  # ---- 86
#!/usr/bin/env bash
out="" jar="" fmt="" url="" body="" code=200
while [ \$# -gt 0 ]; do
  case "\$1" in -o) out="\$2"; shift ;; -c) jar="\$2"; shift ;; -w) fmt="\$2"; shift ;; -b|-H|--data|-X|--max-time) shift ;; http*) url="\$1" ;; esac
  shift
done
echo "curl \$url" >>"$E2LOG"
case "\$url" in
  */auth/csrf) [ -z "\$jar" ] || printf 'localhost\tFALSE\t/\tFALSE\t0\tXSRF-TOKEN\tfake-xsrf\n' >"\$jar" ;;
  */auth/signup) code=201; body='{}' ;;
  */attachments/presign) body='{"attachmentId":7,"key":"uploads/1/x.png","uploadUrl":"http://localhost/x","method":"PUT","headers":{}}' ;;
  */attachments/*/confirm) code="\${FAKE_CONFIRM:-400}"
    if [ "\$code" = 400 ]; then body='{"status":400,"error":"attachment_not_uploaded"}'; else body='{"status":503,"error":"storage_unavailable"}'; fi ;;
esac
if [ -n "\$out" ]; then [ "\$out" = /dev/null ] || printf '%s' "\$body" >"\$out"; else printf '%s' "\$body"; fi
[ -z "\$fmt" ] || printf '%s' "\$code"
SH
chmod +x "$E2R/scripts/"*.sh "$E2R/backend/gradlew" "$E2R/bin/"*
e2e_run() {
  : >"$E2LOG"
  run_capture env PATH="$E2R/bin:$PATH" VM_HOST_OS=Linux E2E_STOP_TIMEOUT=2 E2E_WEB_PORT=47931 E2E_API_PORT=47932 \
    E2E_POSTGRES_PORT=47933 E2E_MINIO_PORT=47934 E2E_MINIO_CONSOLE_PORT=47935 "$@" "$E2R/scripts/e2e.sh"
}
e2e_line() { grep -nF -- "$1" "$E2LOG" | head -1 | cut -d: -f1; }
t36_e2e_warm_uploads() {
  e2e_run FAKE_CONFIRM=400
  rc_is 0 || { cat "$E2LOG"; return 1; }
  local presign confirm test
  presign="$(e2e_line "curl http://localhost:47932/api/attachments/presign")"
  confirm="$(e2e_line "curl http://localhost:47932/api/attachments/7/confirm")"
  test="$(e2e_line "npx playwright test")"
  [ -n "$presign" ] && [ -n "$confirm" ] && [ -n "$test" ] && [ "$presign" -lt "$confirm" ] && [ "$confirm" -lt "$test" ] \
    || { echo "순서: presign($presign) → confirm($confirm) → playwright test($test)"; cat "$E2LOG"; return 1; }
  grep -qE '^java-env UPLOADS_API_CALL_TIMEOUT=[0-9]+s$' "$E2LOG" && grep -qE '^java-env UPLOADS_API_CALL_ATTEMPT_TIMEOUT=[0-9]+s$' "$E2LOG" \
    || { echo "e2e 백엔드에 S3 호출 상한(UPLOADS_API_CALL_TIMEOUT·ATTEMPT)을 주지 않았다"; cat "$E2LOG"; return 1; }
  e2e_run FAKE_CONFIRM=503
  rc_is 1 && has_text "MinIO" && has_text "storage_unavailable" && ! grep -qF "npx playwright test" "$E2LOG" \
    || { echo "--- calls:"; cat "$E2LOG"; return 1; }
}
check "TASK-36#9 e2e.sh 는 Playwright 전에 백엔드의 첨부 경로(presign → confirm → MinIO HEAD)를 한 번 데우고, 저장소 오류(503)면 시나리오 전에 이유와 함께 실패한다(VM 의 느린 첫 S3 호출이 시나리오 안에서 5초 상한에 걸리지 않게, 2026-11-29 실측)" t36_e2e_warm_uploads
check "TASK-36#9 e2e.sh: compose 는 podman 우선, 포트 검사는 lsof 없이(VM 에 없다), VM 안에서 chromium 을 받는다, gradle 데몬을 남기지 않는다" sh -c '
  grep -q "vm_proxy_if_mac" scripts/e2e.sh && grep -q "podman compose" scripts/e2e.sh && ! grep -v "^ *#" scripts/e2e.sh | grep -q "lsof" \
    && grep -q "playwright install chromium" scripts/e2e.sh && grep -q "bootJar --no-daemon" scripts/e2e.sh'

echo "vm: $passes passed, $failures failed"
[ "$failures" -eq 0 ]

# ======== 노트 ========
# 1 가짜 명령
#   설명: 진짜 UTM·ssh·네트워크를 건드리지 않도록 $FAKE/bin 을 PATH 맨 앞에 두고 호출을 $FAKE_STATE/calls.log 에 남긴다.
#   테스트는 이 기록과 FAKE_* 환경 변수로 분기를 고른다.
# 2 가짜 utmctl
#   설명: status 는 $FAKE_STATE/vm 의 상태(없으면 "Virtual machine not found." + 1)를 돌려주고, start/stop 은 그 상태를 바꾼다.
#   ip-address 는 FAKE_VM_IP 가 없으면 실패해 게스트 에이전트가 없는 Apple 백엔드를 흉내 낸다.
# 3 가짜 ssh
#   설명: 원격 명령을 기록만 하고, /proc/meminfo 질의에는 FAKE_VM_MEM_KB, make 에는 FAKE_MAKE_RC 로 답해 VM 안 결과를 조절한다.
# 4 가짜 ssh -G
#   설명: ssh 가 실제로 쓸 설정(ssh -G)을 흉내 낸다. 임시 HOME 의 config.d/<별칭> 에서 IdentityAgent(따옴표를 떼고 ~ 를 HOME 으로)·IdentityFile
#   (따옴표만 뗀다 — 진짜 ssh -G 도 ~ 를 그대로 보인다)을 읽어 소문자 키로 낸다. 접속하지 않으므로 실패 흉내(FAKE_SSH_FAIL 등)보다 먼저 답한다.
#   fake_reset 은 기본 키·가짜 소켓으로 된 config.d 파일을 둔다(실제 맥에는 vm-start 가 쓴 설정이 있다).
#   관련: TASK-70#2
# 5 새 공개키가 VM 에 없는 상태
#   설명: FAKE_NEWKEY_DENIED=1 이면 옛 키(-i)를 쓰지 않는 ssh 를 Permission denied 로 거부한다. 옛 키 세션의 추가 스크립트(: vm-authorize-add)가
#   돌면 $FAKE_STATE/authorized 를 남겨 그 뒤 BatchMode 가 된다. FAKE_APPEND_NOOP=1 은 추가가 효과 없는 경우(확인 실패)를 흉내 낸다.
#   관련: TASK-70#4
# 6 가짜 osascript
#   설명: AppleScript 가 VM 을 만든 것처럼 상태를 stopped(새 VM)로 바꾸고, 호출 순서를 출력에 남겨 생성 순서 검사에 쓴다.
#   FAKE_OSA_FAIL=1 이면 실패한다.
# 7 가짜 curl
#   설명: CHECKSUM 요청에는 Rocky 형식 한 줄(FAKE_CHECKSUM_SHA)을, 그 밖에는 -o 경로에 FAKE_IMAGE_BODY 를 써서 sha256 검증 분기를 만든다.
# 8 가짜 hdiutil
#   설명: makehybrid 의 원본 디렉터리를 $FAKE_STATE/seed 로 복사해 두어, 테스트가 seed ISO 에 들어간 user-data·meta-data 를 읽을 수 있다.
# 9 가짜 ssh-add
#   설명: 진짜 agent(enclave-ssh-queue)를 건드리지 않게 호출과 SSH_AUTH_SOCK(어느 소켓에 물었는지)을 기록한다. -l 은 FAKE_AGENT_KEYS
#   (없으면 "no identities", 1)를 돌려주고, FAKE_AGENT_DOWN=1 이면 소켓에 닿지 못한 것처럼 2 로 끝난다.
#   관련: TASK-70#2
# 10 fake_reset
#   설명: 임시 HOME 에 enclave-ssh-queue 공개키(가짜 한 줄, VM_SSH_PUBKEY 기본 경로)를 둔다. 개인키는 Secure Enclave 에 있어 파일로 두지 않는다.
#   관련: TASK-70
# 11 vm_run <env...> <명령...>
#   설명: VM_HOST_OS=Darwin 으로 맥을 흉내 내고 가짜 PATH·임시 HOME·캐시를 쓴다. 이미지 sha256 은 가짜 이미지 값으로 고정한다.
#   agent 소켓(VM_SSH_AGENT)은 임시 HOME 의 경로이고, 가짜 agent 에는 공개키 지문(SHA256:FAKEFP)이 있다. 빠진 경우는 FAKE_AGENT_KEYS 로 덮는다.
#   VM_ASSUME_TTY=1 이 기본이라 make vm-authorize 는 터미널이 있다고 본다. 터미널 없음은 VM_ASSUME_TTY=0 으로 덮는다.
# 12 시작 오류인데 종료 0
#   설명: UTM 이 디스크·ISO 를 열지 못하면 utmctl start 가 오류를 찍고도 0 으로 끝난다. 이때 IP 를 오래 기다리지 않고 바로 실패하는지 본다.
# 13 cloud-init 대기 제한
#   설명: cloud-init status --wait 를 VM 안 timeout(기본 1200초 = 20분)으로 감싸고, ssh 는 keepalive 로 끊긴 연결을 알아채야 한다.
# 14 설치 스크립트를 seed 에 내장
#   설명: install.sh 를 base64 로 user-data 에 그대로 넣었는지 비교한다. 저장소 공유가 안 붙은 VM 에서도 cloud-init 이 설치를 돌릴 수 있어야 한다.
# 15 install.sh 공유 픽스처
#   설명: ROCKY_INSTALL_LIB=1 로 dev_share_setup 함수만 읽고 가짜 mount·umount·mountpoint 로 부른다.
#   가짜 mount: -t virtiofs 는 FAKE_SHARE=1 일 때만 되고, fstab 의 bind 줄이면 대상(빈 디렉터리)을 원본(\040·\134·\011 을 푼 경로)으로 가는
#   심볼릭 링크로 바꾼다. 가짜 umount 는 대상을 빈 디렉터리로 되돌린다. FAKE_UMOUNT_BUSY=1 이면 umount -R 이 아래 마운트만 내리고 EBUSY.
# 16 mk_share_repo <폴더 이름>
#   설명: Apple 백엔드 배치를 흉내 낸다. 태그 루트 아래에 Makefile·frontend·backend 가 있는 저장소 폴더 하나를 만든다.
# 17 repo_line_first
#   설명: fstab 에 /repo bind 줄이 정확히 하나이고 덮기 줄보다 앞인지 본다. 순서가 바뀌면 mount -a 때 덮기가 저장소 bind 에 가려진다.
# 18 share_rename
#   설명: 맥에서 공유 폴더 이름을 바꾼 상황이다. 실제 bind 는 디렉터리를 따라가므로 가짜 bind(심볼릭 링크)도 새 이름으로 고친다.
# 19 Apple Virtualization 백엔드
#   설명: 태그 루트 아래 고른 폴더 이름의 디렉터리 하나를 /repo 로 bind 하고, 그 아래를 VM 로컬 디렉터리로 덮는 배치를 확인한다.
# 20 마운트 지점 소유자
#   설명: /repo 를 사용자 소유로 두는지 본다. 공유가 나중에 빠져도 사용자 권한 rsync 로 작업 트리를 맞출 수 있어야 한다.
# 21 다시 돌리기
#   설명: 같은 입력으로 한 번 더 돌린 뒤 fstab·마운트 스냅숏이 그대로인지 비교해 멱등성을 확인한다.
# 22 루트 저장소 배치
#   설명: QEMU 백엔드처럼 태그 루트에 .git·Makefile 이 바로 있으면 하위 폴더를 찾지 않고 루트를 /repo 로 bind 한다.
# 23 이름의 공백·역슬래시
#   설명: fstab 에는 \040·\134 로 이스케이프해 쓰고 mount 가 풀어 같은 디렉터리를 붙이는지, 다시 돌려도 줄이 늘지 않는지 본다.
# 24 저장소를 못 고름
#   설명: 저장소 표시가 없고 하위 디렉터리가 여럿이거나, 하나뿐이어도 .git·Makefile 이 없으면 fstab·마운트를 건드리지 않고 실패해야 한다.
# 25 옛 배치 이전 중 못 고름
#   설명: share 를 /repo 에 바로 마운트한 옛 배치에서도 저장소를 고르지 못하면, 옛 fstab 줄과 마운트를 그대로 남기는지 본다.
# 26 옛 배치 이전
#   설명: 옛 fstab 줄(share /repo virtiofs)을 내리고, 옛 마운트 안에서 저장소를 고른 뒤 /mnt/share 스테이징 + bind 로 바꾸는지 본다.
# 27 /repo 를 못 내림(EBUSY)
#   설명: umount -R 이 덮기만 내리고 실패한 상황이다. 덮기를 다시 붙이고 fstab 은 그대로 둔 채 실패해야 한다.
# 28 새 배치에서 폴더 교체 중 EBUSY
#   설명: 덮기(node_modules·build)를 다시 붙여 플랫폼별 산출물이 맥 공유로 새지 않게 하는지 본다.
# 29 폴더 이름이 바뀐 뒤
#   설명: 다시 돌리면 /repo 줄을 새 폴더로 바꾸고(덮기 줄 앞 유지) 다시 붙여야 한다.
# 30 공유 없음(rsync 방식)
#   설명: /repo 는 VM 로컬 디렉터리로 사용자 소유이고 bind 가 없다. 옛 virtiofs 줄은 지운다.
# 31 IP 가 바뀐 재실행
#   설명: ssh-config 를 다시 돌리면 ~/.ssh/config 의 Include 줄은 늘지 않고 config.d 파일의 HostName 만 새 IP 로 바뀌어야 한다.
# 32 DHCP 임대에서 IP 찾기
#   설명: Apple 백엔드는 게스트 에이전트가 없어 utmctl ip-address 가 실패한다. 맥의 /var/db/dhcpd_leases 에서 이름으로 찾는지 본다.
# 33 vm-min 여유
#   설명: 5GB VM 의 실측 MemTotal 은 커널 예약 때문에 4649MiB 다. 경계가 실측에 붙으면 커널 업데이트만으로 실패하므로 100MiB 이상 낮아야 하고,
#   README 의 숫자는 budgets.txt 와 같아야 한다.
# 34 k8s 사전 검사
#   설명: up·profile·smoke 도 맥에서는 VM 검사를 먼저 지나므로, VM 이 꺼져 있으면 VM 메모리·podman 을 보기 전에 실패해야 한다.
# 35 rsync 동기화 범위
#   설명: 작업 트리를 VM 로컬 /repo 에 --delete 로 맞추되(지운 파일도 반영) 플랫폼별 산출물·.terraform·worktree 는 뺀다. make 는 그 다음이다.
# 36 rsync 도 잠금 아래
#   설명: VM 쪽 rsync 도 같은 flock 을 -n 으로 잡아(잡혀 있으면 바로 실패) 다른 실행의 make 와 겹치지 않고, make 전에 잠금을 먼저 확인한다.
# 37 VirtioFS 면 rsync 생략
#   설명: UTM 에서 공유 디렉터리를 붙여 /repo 가 VirtioFS 로 마운트돼 있으면 이미 같은 파일이므로 rsync 없이 바로 make 한다.
#   rsync 가 실패하면 make 를 돌리지 않는 것도 같이 본다.
# 38 bind 덮기 누락 경고
#   설명: 공유를 나중에 붙여 VM 로컬 bind(node_modules·backend/build·.gradle)가 없으면 install.sh 재실행 명령을 안내한다. 경고만 하고 계속 진행한다.
# 39 rsync 방식에서는 bind 검사 안 함
#   설명: 공유가 없으면 산출물이 처음부터 VM 로컬이라 덮기가 필요 없다. 같은 누락 조건이어도 WARNING 이 없어야 한다.
# 40 공유가 /mnt/share 에만 있음
#   설명: VM 을 만든 뒤 공유를 붙여 태그만 마운트되고 /repo bind 는 없는 상태다. rsync 로 계속하되 재실행 명령을 안내한다.
# 41 /repo 를 쓸 수 없음
#   설명: 공유가 빠져 root 소유 마운트 지점만 남으면 rsync 가 권한 오류로 끝난다. 그 전에 이유와 재실행 명령을 알리고 실패해야 한다.
# 42 잠금이 잡혀 있음
#   설명: 취소된 호출이 남긴 원격 make 같은 다른 실행이 잠금을 잡고 있으면 rsync 도 make 도 하지 않고 바로 실패해야 한다.
# 43 저장소 아래 worktree
#   설명: .claude/worktrees/x 에서 돌리면 VM 안에서도 /repo 기준 같은 상대 경로로 들어가야 한다.
# 44 진짜 git worktree
#   설명: .git 이 "gitdir: <맥 절대 경로>/.git/worktrees/x" 파일이라 VM 안 git 이 그 경로를 읽어야 한다.
#   (1) VM 에 맥 공유 경로 → /repo 심볼릭 링크(VM 안 sudo -n), (2) 공통 .git 을 VM /repo/.git 에 rsync, (3) worktree 를 rsync — 그 다음 make.
# 45 링크 명령 확인
#   설명: 링크 명령은 VM 안 sudo -n sh -c '…' 로 한 번 더 인용되므로 정확한 문자열 대신 ln -sfn·/repo·공유 경로가 한 줄에 있는지만 본다.
# 46 VirtioFS worktree
#   설명: 공유가 VirtioFS 면 파일이 이미 같으므로 rsync 없이 맥 경로 링크만 만들어야 한다.
# 47 공유 밖 공통 .git
#   설명: 다른 저장소의 worktree 처럼 공통 .git 이 공유 디렉터리 밖이면 VM 안 git 이 읽을 수 없으므로 분명한 메시지로 거부한다.
# 48 원격 실행 스크립트 직접 실행
#   설명: vm_remote_script 를 이 호스트에서 바로 돌려 본다. flock·setsid(util-linux)가 필요해 리눅스(VM 안·CI)에서만 돈다.
# 49 출력 분리 보존
#   설명: 원격 스크립트는 가상 터미널을 쓰지 않으므로 표준 출력·오류가 섞이지 않고 줄바꿈도 바뀌지 않아야 한다. 종료 코드도 그대로 전달된다.
# 50 연결 끊김 감시
#   설명: ssh 가 끊겨 원격 셸의 부모 sshd 가 사라지면 원격 명령의 프로세스 그룹 전체를 멈추고 잠금을 푸는지 본다.
# 51 VM_PROXY=0
#   설명: 다른 컨테이너 런타임을 쓰는 경우처럼 맥에서도 VM 으로 보내지 않는다. 여기서는 첫 단계(k3s 정지)까지만 확인하고 끊는다.
# 52 k3s 없는 환경
#   설명: k3s 바이너리가 없으면(CI ubuntu·설치 전) stop-if-running 은 멈출 것이 없다는 뜻이므로 조용히 통과해야 한다.
# 53 README 운영 안내
#   설명: 공유를 나중에 붙였을 때의 install.sh 재실행 명령, 동시 실행 잠금 경로, worktree 사용법이 README 로컬 개발 환경 절에 있어야 한다.
# 54 훅 시간 제한 안내
#   설명: 커밋 훅의 make test 는 Claude Code 훅 시간 제한을 받고, 넘으면 막지 않고 통과한다. 그래서 커밋 전에 직접 돌리라는 안내가 있어야 한다.
# 55 test.sh 머리 주석
#   설명: 진입점 주석이 rsync 기본 + 선택 공유를 말하는지 본다. VirtioFS 가 기본인 것처럼 쓴 옛 문구가 남으면 실패한다.
# 56 TASK-69 이름·신원 픽스처
#   설명: 다른 프로젝트 VM 과 DHCP 이름(rocky-dev)이 겹쳐 vm_ip 가 남의 VM 을 골랐다(2026-11-17). 이름은 _vm.sh 한 곳에서 조합하고,
#   임대는 유일한 게스트 hostname 으로 찾고, ssh 뒤 hostname 이 다르면 명령을 돌리지 않는다. 아래 상수는 기본값으로 조합된 기대 이름이다.
#   관련: TASK-69
# 57 names_of
#   설명: env -i 로 깨끗한 환경에서 _vm.sh 를 읽어 조합된 이름들을 한 줄씩 찍는다. 호출자 환경 변수가 섞이지 않게 한다.
# 58 서비스·버전 바꾸기
#   설명: VM_SERVICE·VM_OS_VERSION·VM_KERNEL_VERSION 만 바꿔도 모든 이름이 따라 바뀌어야 한다 — 조합이 한 곳에만 있다는 증거다.
# 59 기본값의 위치
#   설명: 서비스·버전 기본값은 _vm.sh 에만 두고, 조합된 이름 글자는 다른 스크립트(주석 제외)에 박지 않는다. 버전을 올릴 때 한 줄만 바꾸면 된다.
# 60 실제 사고 픽스처
#   설명: 두 VM 이 같은 DHCP 이름 rocky-dev(.13·.14, .14 가 최신)를 쓴다. 우리 hostname 임대가 더 오래됐어도 그것을 골라야 한다.
# 61 같은 hostname 임대 둘
#   설명: VM 을 다시 만들면 같은 hostname 임대가 쌓인다. 그중 가장 최신을 골라야 한다.
# 62 우리 임대가 없음
#   설명: 옛 이름(rocky-dev)이나 VM 이름으로 대신 고르지 않고 빈 값을 돌려준다. 남의 VM 을 고르는 것보다 실패가 낫다.
# 63 utmctl 이 먼저
#   설명: QEMU 백엔드처럼 utmctl ip-address 가 되면 임대 파일보다 그 값을 먼저 쓴다.
# 64 hostname 을 읽지 못함
#   설명: fail-closed. 빈 출력이나 ssh 실패면 확인되지 않은 VM 으로 보고 명령을 돌리지 않는다.
# 65 vm-start 신원 확인
#   설명: 켠 뒤 ssh 설정을 쓰고 hostname 이 다르면 실패해야 한다. "준비됐다" 를 찍으면 안 된다.
# 66 vm-ssh 신원 확인
#   설명: hostname 이 다르면 대화형 ssh 로 들어가지 않는다. 확인용 ssh 말고 다른 ssh 호출이 없어야 한다.
# 67 vm-status 신원 확인
#   설명: hostname 이 다르면 남의 VM 의 메모리·버전을 우리 것처럼 보이지 않고 실패한다.
# 68 HostKeyAlias
#   설명: 호스트 키를 IP 가 아니라 별칭에 묶는다. DHCP 로 IP 가 바뀌거나 다른 VM 이 그 IP 를 받아도 고정된 키와 비교된다.
# 69 생성 ssh 블록(TASK-70#1)
#   설명: 개인키는 enclave-ssh-queue(Secure Enclave)에 있고 파일로 나오지 않는다. IdentityFile 에는 공개키를 적어 agent 의 그 키만 쓰게 하고
#   (IdentitiesOnly), IdentityAgent 로 소켓을 박아 둔다 — 커밋 훅처럼 SSH_AUTH_SOCK 이 없는 환경에서는 ssh 가 agent 를 못 찾고
#   .pub 를 개인키로 읽으려다 실패했다(2026-11-29). 가짜 소켓 경로는 임시 HOME 아래라 ~ 로 줄여 쓰인다.
#   관련: TASK-70, TASK-69#3
# 70 소켓 덮기
#   설명: VM_SSH_AGENT·VM_SSH_PUBKEY 로 다른 agent·키(예: ai-sign-antigravity)를 쓸 수 있다. 호출자의 SSH_AUTH_SOCK 은 기본값에 쓰지 않는다 —
#   생성 설정은 SSH_AUTH_SOCK 이 다른 환경(훅·다른 터미널)에서도 같은 소켓을 가리켜야 한다.
# 71 TASK-69#5·#B2 의 규칙 변경
#   설명: TASK-69 는 파일 키 + 암호 + 맥 키체인(UseKeychain·ssh-add --apple-use-keychain)이었다. 그때 맥의 agent 는 Secretive 라 파일 키를
#   받지 않아 BatchMode ssh 가 수시로 실패했고, TASK-70 이 Secretive 공개키로 바꿨다(TASK-80 이 enclave-ssh-queue 로 옮김). 키체인·암호 입력·평문 키 거부 테스트는 없앴고,
#   여전히 맞는 부분(암호 없는 키를 만들지 않는다 → 이제 파일 개인키를 아예 만들지 않는다)만 TASK-69#5·#B2 표식으로 남긴다.
#   훅이 그 표식을 따라가므로 저장소에서 사라지면 안 된다.
#   관련: TASK-69, TASK-70#B2
# 72 Permission denied(키는 agent 에 있음)
#   설명: agent 확인은 지났는데 VM 이 거부하면 VM authorized_keys 에 enclave-ssh-queue 공개키가 없는 것이다(옛 파일 키로 만든 VM).
#   make vm-authorize 를 안내하고, 키체인 안내(ssh-add --apple-use-keychain)는 하지 않는다. 같은 실패를 되풀이할 make vm-start 로 보내지 않는다.
#   관련: TASK-70#2
# 73 연결 거부(부팅 중)
#   설명: 키 문제가 아니므로 vm-authorize 가 아니라 부팅·IP 안내를 낸다.
# 74 vm-start 의 ssh 대기 실패
#   설명: vm_connect 의 대기가 끝나지 않을 때도 같은 원인별 진단을 하고, 자기 자신(make vm-start)을 다시 권하지 않는다.
# 75 vm-status 부팅 중
#   설명: ssh 가 안 되면 신원을 확인할 수 없어 종료 1 과 부팅 안내를 낸다. 확인 뒤의 'ssh 안 됨' 분기는 없다.
# 76 sonar refuse-if-running
#   설명: scripts/e2e.sh 는 사전 검사 없이 sonar_refuse_if_running 을 부르므로, 그 안에서도 podman ps 전에 hostname 을 확인해야 한다.
#   다른 VM 의 podman ps 결과를 믿고 거부·통과하면 안 된다.
# 77 README 의 옛 이름
#   설명: rocky-dev 는 옛 VM 정리 안내("옛" 이 붙은 줄)에서만 허용하고, 다른 줄에 남으면 실패로 센다.
# 78 새 키가 이미 있다
#   설명: 지금 실제 VM 이 이 상태다(유저가 손으로 더했다). authorize 는 ssh 설정을 새 형식으로 다시 쓰고, BatchMode hostname 으로 확인만 한다.
#   옛 키·터미널이 필요 없다.
#   관련: TASK-70#4
# 79 없을 때만 더하기
#   설명: 원격 스크립트는 authorized_keys 에 그 키 본문이 있으면 더하지 않는다. 여러 번 돌려도 줄이 늘지 않는다.
# 80 새 키 줄이 남는지
#   설명: 옛 키 줄 제거는 새 키로 들어간 세션에서 하고, 지운 결과에 새 키가 없으면 바꾸지 않는다 — 잠겨 나가지 않게(B3).
#   관련: TASK-70#B3
# 81 옛 형식 설정
#   설명: vm-start 를 다시 돌리기 전의 TASK-69 설정(파일 키, IdentityAgent 없음)이다. agent 확인은 지나도 ssh 는 이 설정을 쓰므로 접속하기 전에 멈춘다.
# 82 게스트 스크립트 실행
#   설명: authorize 가 ssh 로 보내는 추가·제거 스크립트를 _vm.sh 에서 만들어 이 호스트의 bash 로 그대로 돌린다(가짜 hostname, 임시 HOME).
#   가짜 ssh 의 ADDED·DROPPED 흉내로는 끝 줄바꿈 없는 파일에 붙여 쓰는 버그를 잡지 못했다(TASK-70 리뷰).
#   관련: TASK-70#4, TASK-70#B3
# 83 본문이 다른 줄의 일부
#   설명: 새 키 본문 글자가 다른 줄(주석 등)에 들어 있어도 그 키가 있는 것은 아니다. 첫 두 필드(종류·본문)가 같은 줄만 같은 키로 본다.
# 84 e2e.sh 를 가짜로 끝까지 (TASK-36#9)
#   설명: e2e.sh·_vm.sh·_proc.sh 를 임시 루트에 복사하고 k8s.sh·sonar.sh·frontend-deps.sh·gradlew·podman·npx 는 기록만 하는 가짜로 둔다.
#   리눅스(VM 안)로 흉내 내 맥 프록시를 타지 않는다. 포트는 다른 프로세스와 겹치지 않게 높은 번호로 바꾼다.
# 85 가짜 java·node
#   설명: 백엔드는 env -i 로 뜨므로 기록 파일 경로를 가짜 안에 박아 둔다. java 는 받은 UPLOADS_API_* 환경변수를 기록하고 승격 로그 한 줄을 낸 뒤
#   잠들어 있다(e2e.sh 가 프로세스 그룹으로 끈다).
# 86 가짜 curl
#   설명: URL 로 답을 고른다. csrf 는 -c 쿠키 파일에 XSRF-TOKEN, signup 201, presign 은 attachmentId 7, confirm 은 FAKE_CONFIRM(기본 400
#   attachment_not_uploaded — MinIO 에 닿았지만 파일이 없다, 503 이면 storage_unavailable). 그 밖은 성공.
