#!/usr/bin/env bash
# ---
# title: install
# description: 개발 VM 과 AWS Rocky EC2 가 함께 쓰는 Rocky Linux 9 aarch64 호스트 설치(root, 다시 돌려도 됨) — server 는 Podman 사용자 소켓·공통 패키지, dev 는 고정 버전·sha256 도구·SonarQube 커널 값·저장소 공유(VirtioFS → /repo bind)까지, SELinux 가 enforcing 이 아니면 실패
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2027-01-01'
# ---
# [설계 메모]
# Rocky Linux 9 호스트 설치 (TASK-64#2). 개발 VM(board-rocky9.8 — make vm-create 의 cloud-init 이 seed 에 넣어 돌린다)과
# AWS Rocky EC2(TASK-52, user-data)가 같은 스크립트를 쓴다. root 로 실행한다. 다시 돌려도 된다(설치된 고정 버전은 건너뛴다).
#   --profile server   Podman(사용자 소켓)·git·make·rsync·jq 등 공통 — 운영 호스트
#   --profile dev      server + 개발 도구(Java 25 Temurin·Node·clang/llvm/libbpf-devel/bpftool/kernel-devel·kubectl·kubeconform·yq·
#                      ShellCheck·actionlint·terraform·infracost·graphviz) + 저장소 공유(VirtioFS → /repo) + VM 로컬 빌드 디렉터리
#   --user <이름>      Podman 사용자 소켓·linger 를 켤 사용자(필수)
#   --share-tag/--share-path  dev 의 VirtioFS 태그(UTM 기본 share)와 저장소 위치(기본 /repo). 태그는 /mnt/share 에 마운트하고 그 안의
#                      저장소 디렉터리를 /repo 로 bind 한다(UTM Apple Virtualization 백엔드는 고른 폴더를 태그 루트의 하위 디렉터리로 내보낸다)
# SELinux 는 enforcing 그대로 둔다 — 끄지 않고, enforcing 이 아니면 실패한다. 저장소 공유는 context=container_file_t 로 마운트해서
# Podman 볼륨으로 써도 거부되지 않게 한다.
# 고정 버전은 아래 *_VERSION·*_SHA256(aarch64 — 개발 VM·t4g EC2). 버전을 올릴 때는 sha256 도 같이 바꾸고, CI(ci.yml)에도 있는
# 도구(shellcheck·kubeconform·yq)는 같은 버전으로 맞춘다(scripts/test/vm_test.sh 가 비교한다). infracost 는 CI 설치 스크립트
# (scripts/ci/install-infracost.sh)와 같은 버전·sha256 이다(scripts/test/cost_test.sh 가 비교한다).
set -euo pipefail

KUBECTL_VERSION="1.37.1"
KUBECTL_SHA256="ff749f4b78d9c4f1ec87307df9b50119ed819e2094aa9810cb9acffc3286c8c7"
KUBECONFORM_VERSION="0.8.0"
KUBECONFORM_SHA256="1f53fc8e81258197a35e8603054162a5af1de8c5af13746c71ab680d9534ed87"
YQ_VERSION="4.54.1"
YQ_SHA256="189088da0c6429ec5178dfaab1a114805f6cab0b61b165ab236efedf1d57a71b"
NODE_VERSION="24.22.1"
NODE_SHA256="dbabf7a1cbf947e6059ffad2c27b80041db97dea1e553b62afdee7f13fca336e"
SHELLCHECK_VERSION="0.11.0"
SHELLCHECK_SHA256="12b331c1d2db6b9eb13cfca64306b1b157a86eb69db83023e261eaa7e7c14588"
ACTIONLINT_VERSION="1.7.12"
ACTIONLINT_SHA256="325e971b6ba9bfa504672e29be93c24981eeb1c07576d730e9f7c8805afff0c6"
TERRAFORM_VERSION="1.16.0"
TERRAFORM_SHA256="60f86cea49a653e22a93c000f16cbfa391ce41c6f6a11d36557c35da411f684c"
INFRACOST_VERSION="0.10.47"
INFRACOST_SHA256="1db33dddcac989f39687fa9bf00ed9d8cce4268450578848e5bf6287ad8a7b44"
# TASK-67#1 podman compose 공급자(docker-compose CLI 플러그인 — Podman 사용자 소켓을 쓴다). make sonar-up(deploy/sonar/compose.yaml)
COMPOSE_VERSION="5.6.1"
COMPOSE_SHA256="42cfa75f51ad0ccf290bad37899e0038a8c10a0069e85233ecc1d53e3ff1347d"
TEMURIN_PACKAGE="temurin-25-jdk-25.0.5.0.0.8"

PROFILE=""; TARGET_USER=""; SHARE_TAG="share"; SHARE_PATH="/repo"
STAMP_DIR="/usr/local/lib/rocky-install"

log() { echo "==> [install] $*" >&2; }
die() { echo "ERROR: [install] $*" >&2; exit 1; }

SHARE_STAGE="/mnt/share"; FSTAB="/etc/fstab"  # ---- 1
SHARE_CONTEXT="context=system_u:object_r:container_file_t:s0"
SHARE_OVERLAYS=(frontend/node_modules backend/build backend/.gradle)
fstab_write() { cat "$FSTAB.tmp" >"$FSTAB" && rm -f "$FSTAB.tmp"; }  # ---- 2
fstab_add() { grep -qF " $2 " "$FSTAB" || echo "$1 $2 $3 $4 0 0" >>"$FSTAB"; }
fstab_set_repo() {  # ---- 3
  L="$1" P="$SHARE_PATH" awk '$2 == ENVIRON["P"] { next }
    !done && index($2, ENVIRON["P"] "/") == 1 { print ENVIRON["L"]; done = 1 } { print } END { if (!done) print ENVIRON["L"] }' "$FSTAB" >"$FSTAB.tmp" && fstab_write
}
fstab_esc() { local v="${1//\\/\\134}"; v="${v// /\\040}"; printf '%s' "${v//$'\t'/\\011}"; }  # ---- 4
share_rel() {  # ---- 5
  local d n=0 only=""
  if [[ -e "$1/.git" ]] || [[ -f "$1/Makefile" ]]; then return 0; fi
  for d in "$1"/*; do [[ -d "$d" ]] && { n=$((n + 1)); only="${d##*/}"; }; done
  [[ "$n" = 1 ]] && { [[ -e "$1/$only/.git" ]] || [[ -f "$1/$only/Makefile" ]]; } && [[ "$only" = "${only//$'\n'/}" ]] && printf '/%s' "$only"
}
share_remount_overlays() { local d; for d in "${SHARE_OVERLAYS[@]}"; do grep -qF " $SHARE_PATH/$d " "$FSTAB" && ! mountpoint -q "$SHARE_PATH/$d" && mount "$SHARE_PATH/$d" 2>/dev/null; done; return 0; }  # ---- 6
dev_share_setup() {  # ---- 7
  local overlay="$1" old=0 probe="" staged=0 rel line d src
  awk -v p="$SHARE_PATH" '$2 == p && $3 == "virtiofs" { f = 1 } END { exit !f }' "$FSTAB" && old=1
  mkdir -p "$SHARE_STAGE"; mountpoint -q "$SHARE_PATH" || mkdir -p "$SHARE_PATH"
  if [[ "$old" = 1 ]] && mountpoint -q "$SHARE_PATH"; then  # ---- 8
    probe="$SHARE_PATH"
  elif mountpoint -q "$SHARE_STAGE"; then
    probe="$SHARE_STAGE"
  elif mount -t virtiofs -o "$SHARE_CONTEXT" "$SHARE_TAG" "$SHARE_STAGE" 2>/dev/null; then
    probe="$SHARE_STAGE"; staged=1
  else
    log "공유 디렉터리(VirtioFS 태그 $SHARE_TAG)가 없다 — $SHARE_PATH 는 VM 로컬(맥의 make test 가 rsync 로 맞춘다)"  # ---- 9
    [[ "$old" = 0 ]] || fstab_del_old
    fstab_add "$SHARE_TAG" "$SHARE_STAGE" virtiofs "rw,nofail,$SHARE_CONTEXT"
    systemctl daemon-reload
    mountpoint -q "$SHARE_PATH" || chown "$TARGET_USER:" "$SHARE_PATH"
    return 0
  fi
  if ! rel="$(share_rel "$probe")"; then
    d="$(cd "$probe" && printf '%s ' *)"
    [[ "$staged" = 0 ]] || umount "$SHARE_STAGE" || true
    die "공유($SHARE_TAG)에서 저장소를 고르지 못했다 — 루트에 .git·Makefile 이 없고, .git·Makefile 이 있는 하위 디렉터리 하나도 아니다: $d
  아무것도 바꾸지 않았다. 해결: UTM 창의 공유 디렉터리를 저장소 폴더 하나로 고치고 VM 을 다시 켠 뒤 다시 돌린다"
  fi
  line="$(fstab_esc "$SHARE_STAGE$rel") $SHARE_PATH none bind,nofail,x-systemd.requires-mounts-for=$SHARE_STAGE 0 0"
  if mountpoint -q "$SHARE_PATH" && ! grep -qxF "$line" "$FSTAB"; then  # ---- 10
    if ! umount -R "$SHARE_PATH"; then
      share_remount_overlays
      die "$SHARE_PATH 를 내리지 못했다(쓰는 프로세스가 있다 — sudo fuser -vm $SHARE_PATH). fstab 은 바꾸지 않았다. 끝낸 뒤 다시 돌린다"
    fi
  fi
  [[ "$staged" = 1 ]] || mountpoint -q "$SHARE_STAGE" || mount -t virtiofs -o "$SHARE_CONTEXT" "$SHARE_TAG" "$SHARE_STAGE" \
    || die "공유($SHARE_TAG)를 $SHARE_STAGE 에 마운트하지 못했다"
  fstab_add "$SHARE_TAG" "$SHARE_STAGE" virtiofs "rw,nofail,$SHARE_CONTEXT"  # ---- 11
  grep -qxF "$line" "$FSTAB" || fstab_set_repo "$line"
  systemctl daemon-reload
  if ! mountpoint -q "$SHARE_PATH"; then  # ---- 12
    chown "$TARGET_USER:" "$SHARE_PATH"
    mount "$SHARE_PATH" || die "$SHARE_STAGE$rel → $SHARE_PATH bind 마운트 실패"
  fi
  log "저장소 공유: $SHARE_TAG($SHARE_STAGE$rel) → $SHARE_PATH"
  for d in "${SHARE_OVERLAYS[@]}"; do  # ---- 13
    [[ -d "$SHARE_PATH/${d%%/*}" ]] || continue
    src="$overlay/${d//\//-}"
    runuser -u "$TARGET_USER" -- mkdir -p "$src" "$SHARE_PATH/$d"
    fstab_add "$src" "$SHARE_PATH/$d" none "bind,nofail,x-systemd.requires-mounts-for=$SHARE_PATH"
    systemctl daemon-reload
    mountpoint -q "$SHARE_PATH/$d" || mount "$SHARE_PATH/$d" || die "$src → $SHARE_PATH/$d bind 마운트 실패"
  done
}
fstab_del_old() { P="$SHARE_PATH" awk '!($2 == ENVIRON["P"] && $3 == "virtiofs")' "$FSTAB" >"$FSTAB.tmp" && fstab_write; }  # ---- 14
# ---------------------------------------------------------------- SonarQube 커널 값(dev, TASK-67#3) — vm_test·sonar_test 가 가짜 sysctl 로 부른다
# 내장 Elasticsearch 부트스트랩 검사: vm.max_map_count ≥ 262144(524288 로 둔다), fs.file-max ≥ 131072, nofile ≥ 131072.
# fs.file-max 는 커널 기본이 더 크면(Rocky 9 는 사실상 무한) 낮추지 않는다 — 한 번 131072 로 썼으면 계속 쓴다(다시 돌려도 같은 결과).
SYSCTL_DIR="/etc/sysctl.d"; LIMITS_DIR="/etc/security/limits.d"
sonar_kernel_setup() {
  local f="$SYSCTL_DIR/99-sonarqube.conf" l="$LIMITS_DIR/99-sonarqube.conf" cur keep=0
  grep -qx 'fs.file-max = 131072' "$f" 2>/dev/null && keep=1
  cur="$(sysctl -n fs.file-max)"
  {
    echo "# deploy/rocky/install.sh 가 쓴다(TASK-67#3) — SonarQube 내장 Elasticsearch 요구값. 손으로 고치지 않는다(다시 쓰인다)"
    echo "vm.max_map_count = 524288"
    if [[ "$keep" = 1 ]] || [[ "$cur" -lt 131072 ]]; then echo "fs.file-max = 131072"; fi
  } >"$f.tmp" && mv "$f.tmp" "$f"
  sysctl -p "$f" >/dev/null
  printf '# deploy/rocky/install.sh 가 쓴다(TASK-67#3)\n%s soft nofile 131072\n%s hard nofile 131072\n' "$TARGET_USER" "$TARGET_USER" >"$l"  # ---- 15
  log "SonarQube 커널 값: vm.max_map_count=$(sysctl -n vm.max_map_count), fs.file-max=$(sysctl -n fs.file-max), nofile 131072 ($TARGET_USER)"
}
[[ "${ROCKY_INSTALL_LIB:-0}" = 1 ]] && return 0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile) PROFILE="$2"; shift 2 ;;
    --user) TARGET_USER="$2"; shift 2 ;;
    --share-tag) SHARE_TAG="$2"; shift 2 ;;
    --share-path) SHARE_PATH="$2"; shift 2 ;;
    *) die "모르는 인자: $1 (사용: $0 --profile server|dev --user <이름> [--share-tag share --share-path /repo])" ;;
  esac
done
case "$PROFILE" in server | dev) ;; *) die "--profile server|dev 가 필요하다" ;; esac
[[ -n "$TARGET_USER" ]] || die "--user 가 필요하다"
[[ "$(id -u)" = 0 ]] || die "root 로 실행한다"
id "$TARGET_USER" >/dev/null 2>&1 || die "사용자가 없다: $TARGET_USER"
[[ "$(uname -m)" = aarch64 ]] || die "aarch64 만 고정했다(개발 VM·t4g EC2). 지금: $(uname -m)"
# shellcheck source=/dev/null
. /etc/os-release
[[ "${ID:-}" = rocky ]] && [[ "${VERSION_ID%%.*}" = 9 ]] || die "Rocky Linux 9 가 아니다: ${PRETTY_NAME:-?}"

[[ "$(getenforce)" = Enforcing ]] || die "SELinux 가 Enforcing 이 아니다($(getenforce)) — 끄지 않는다. /etc/selinux/config 를 enforcing 으로 되돌리고 재부팅"  # ---- 16
log "SELinux: Enforcing"

mkdir -p "$STAMP_DIR"
installed() { [[ -f "$STAMP_DIR/$1" ]]; }
mark() { : >"$STAMP_DIR/$1"; }
fetch() {  # ---- 17
  curl -fsSL --retry 3 -o "$3" "$1"
  echo "$2  $3" | sha256sum -c - >/dev/null || { rm -f "$3"; die "sha256 불일치: $1"; }
}

log "dnf: podman·git·make·rsync 등"  # ---- 18
dnf -y -q install podman container-selinux git make rsync tar unzip xz jq python3 curl dnf-plugins-core

uid="$(id -u "$TARGET_USER")"  # ---- 19
home="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
runuser -u "$TARGET_USER" -- mkdir -p "$home/.config/systemd/user/sockets.target.wants"
runuser -u "$TARGET_USER" -- ln -sfn /usr/lib/systemd/user/podman.socket "$home/.config/systemd/user/sockets.target.wants/podman.socket"
runuser -u "$TARGET_USER" -- mkdir -p "$home/.config/systemd/user/podman.service.d"  # ---- 20
runuser -u "$TARGET_USER" -- tee "$home/.config/systemd/user/podman.service.d/no-idle-exit.conf" >/dev/null <<'EOF'
# deploy/rocky/install.sh 가 쓴다(TASK-64#5)
[Service]
ExecStart=
ExecStart=/usr/bin/podman $LOGGING system service --time=0
EOF
if ! grep -q "^$TARGET_USER:" /etc/subuid 2>/dev/null; then  # ---- 21
  start=$(( $(awk -F: '{ e = $2 + $3; if (e > m) m = e } END { print m + 0 }' /etc/subuid /etc/subgid 2>/dev/null) ))
  [[ "$start" -ge 100000 ]] || start=100000
  usermod --add-subuids "$start-$((start + 65535))" --add-subgids "$start-$((start + 65535))" "$TARGET_USER"
  log "subuid·subgid: $TARGET_USER $start-$((start + 65535))"
fi
loginctl enable-linger "$TARGET_USER"
for _ in $(seq 1 30); do [[ -S "/run/user/$uid/bus" ]] && break; sleep 1; done  # ---- 22
runuser -u "$TARGET_USER" -- env XDG_RUNTIME_DIR="/run/user/$uid" podman system migrate >/dev/null 2>&1 || true
runuser -u "$TARGET_USER" -- env XDG_RUNTIME_DIR="/run/user/$uid" systemctl --user daemon-reload || true
runuser -u "$TARGET_USER" -- env XDG_RUNTIME_DIR="/run/user/$uid" systemctl --user stop podman.service >/dev/null 2>&1 || true
runuser -u "$TARGET_USER" -- env XDG_RUNTIME_DIR="/run/user/$uid" systemctl --user enable --now podman.socket \
  || log "WARNING: 지금 podman.socket 을 켜지 못했다(사용자 매니저 기동 중) — linger 로 다음 부팅 때 켜진다"
log "podman.socket 사용자 소켓: /run/user/$uid/podman/podman.sock ($TARGET_USER, linger)"

cat >/etc/profile.d/rocky-podman.sh <<'EOF'  # ---- 23
# deploy/rocky/install.sh 가 쓴다(TASK-64#5). root 가 아닌 사용자는 rootless Podman 사용자 소켓을 Docker API 로 쓴다.
if [ "$(id -u)" != 0 ]; then  # POSIX sh — /etc/profile 을 읽는 모든 셸이 읽는다, [[ 를 쓰지 않는다
  export DOCKER_HOST=unix:///run/user/$(id -u)/podman/podman.sock
  export TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE=/run/user/$(id -u)/podman/podman.sock
  export TESTCONTAINERS_RYUK_CONTAINER_PRIVILEGED=true
fi
# 맥과 같이 쓰는 저장소(.git/index)를 git status 가 몰래 다시 쓰지 않게
export GIT_OPTIONAL_LOCKS=0
export PATH="/usr/local/bin:$PATH"
EOF

if [[ "$PROFILE" = server ]]; then log "완료(server)"; exit 0; fi

log "dnf: clang·llvm·libbpf-devel·bpftool·kernel-devel·graphviz (CRB 사용)"  # ---- 24
dnf config-manager --set-enabled crb
dnf -y -q install clang llvm libbpf-devel bpftool graphviz
dnf -y -q install "kernel-devel-$(uname -r)" || { log "kernel-devel-$(uname -r) 이 저장소에 없어 최신 kernel-devel 을 설치한다(eBPF CO-RE 는 BTF 를 쓴다)"; dnf -y -q install kernel-devel; }

if ! rpm -q "$TEMURIN_PACKAGE" >/dev/null 2>&1; then
  log "Java: $TEMURIN_PACKAGE (Adoptium RPM)"
  cat >/etc/yum.repos.d/adoptium.repo <<'EOF'
[Adoptium]
name=Adoptium
baseurl=https://packages.adoptium.net/artifactory/rpm/rhel/9/$basearch
enabled=1
gpgcheck=1
gpgkey=https://packages.adoptium.net/artifactory/api/gpg/key/public
EOF
  dnf -y -q install "$TEMURIN_PACKAGE"
fi

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

if ! installed "node-$NODE_VERSION"; then
  log "Node v$NODE_VERSION"
  fetch "https://nodejs.org/dist/v$NODE_VERSION/node-v$NODE_VERSION-linux-arm64.tar.xz" "$NODE_SHA256" "$tmp/node.tar.xz"
  rm -rf "/usr/local/lib/node-v$NODE_VERSION-linux-arm64"
  tar -xJf "$tmp/node.tar.xz" -C /usr/local/lib
  for b in node npm npx corepack; do ln -sfn "/usr/local/lib/node-v$NODE_VERSION-linux-arm64/bin/$b" "/usr/local/bin/$b"; done
  mark "node-$NODE_VERSION"
fi
if ! installed "kubectl-$KUBECTL_VERSION"; then
  log "kubectl v$KUBECTL_VERSION"
  fetch "https://dl.k8s.io/release/v$KUBECTL_VERSION/bin/linux/arm64/kubectl" "$KUBECTL_SHA256" "$tmp/kubectl"
  install -m 0755 "$tmp/kubectl" /usr/local/bin/kubectl
  mark "kubectl-$KUBECTL_VERSION"
fi
if ! installed "kubeconform-$KUBECONFORM_VERSION"; then
  log "kubeconform v$KUBECONFORM_VERSION"
  fetch "https://github.com/yannh/kubeconform/releases/download/v$KUBECONFORM_VERSION/kubeconform-linux-arm64.tar.gz" "$KUBECONFORM_SHA256" "$tmp/kubeconform.tar.gz"
  tar -xzf "$tmp/kubeconform.tar.gz" -C "$tmp" kubeconform
  install -m 0755 "$tmp/kubeconform" /usr/local/bin/kubeconform
  mark "kubeconform-$KUBECONFORM_VERSION"
fi
if ! installed "yq-$YQ_VERSION"; then
  log "yq v$YQ_VERSION"
  fetch "https://github.com/mikefarah/yq/releases/download/v$YQ_VERSION/yq_linux_arm64" "$YQ_SHA256" "$tmp/yq"
  install -m 0755 "$tmp/yq" /usr/local/bin/yq
  mark "yq-$YQ_VERSION"
fi
if ! installed "shellcheck-$SHELLCHECK_VERSION"; then
  log "shellcheck v$SHELLCHECK_VERSION"
  fetch "https://github.com/koalaman/shellcheck/releases/download/v$SHELLCHECK_VERSION/shellcheck-v$SHELLCHECK_VERSION.linux.aarch64.tar.xz" "$SHELLCHECK_SHA256" "$tmp/shellcheck.tar.xz"
  tar -xJf "$tmp/shellcheck.tar.xz" -C "$tmp"
  install -m 0755 "$tmp/shellcheck-v$SHELLCHECK_VERSION/shellcheck" /usr/local/bin/shellcheck
  mark "shellcheck-$SHELLCHECK_VERSION"
fi
if ! installed "actionlint-$ACTIONLINT_VERSION"; then
  log "actionlint v$ACTIONLINT_VERSION"
  fetch "https://github.com/rhysd/actionlint/releases/download/v$ACTIONLINT_VERSION/actionlint_${ACTIONLINT_VERSION}_linux_arm64.tar.gz" "$ACTIONLINT_SHA256" "$tmp/actionlint.tar.gz"
  tar -xzf "$tmp/actionlint.tar.gz" -C "$tmp" actionlint
  install -m 0755 "$tmp/actionlint" /usr/local/bin/actionlint
  mark "actionlint-$ACTIONLINT_VERSION"
fi
if ! installed "terraform-$TERRAFORM_VERSION"; then
  log "terraform v$TERRAFORM_VERSION"
  fetch "https://releases.hashicorp.com/terraform/$TERRAFORM_VERSION/terraform_${TERRAFORM_VERSION}_linux_arm64.zip" "$TERRAFORM_SHA256" "$tmp/terraform.zip"
  unzip -o -q "$tmp/terraform.zip" terraform -d "$tmp"
  install -m 0755 "$tmp/terraform" /usr/local/bin/terraform
  mark "terraform-$TERRAFORM_VERSION"
fi
# TASK-66#1 비용 추정(make cost). 가격 API 키는 VM 안에서 infracost configure set api_key 로 따로 넣는다(README 비용 추정)
if ! installed "infracost-$INFRACOST_VERSION"; then
  log "infracost v$INFRACOST_VERSION"
  fetch "https://github.com/infracost/infracost/releases/download/v$INFRACOST_VERSION/infracost-linux-arm64.tar.gz" "$INFRACOST_SHA256" "$tmp/infracost.tar.gz"
  tar -xzf "$tmp/infracost.tar.gz" -C "$tmp" infracost-linux-arm64
  install -m 0755 "$tmp/infracost-linux-arm64" /usr/local/bin/infracost
  mark "infracost-$INFRACOST_VERSION"
fi

# TASK-67#3 SonarQube(make sonar-up) 커널 값 — 위 sonar_kernel_setup
sonar_kernel_setup

# TASK-67#1 podman compose 는 이 경로의 docker-compose 플러그인을 찾는다(DOCKER_HOST 를 Podman 소켓으로 맞춰 부른다)
if ! installed "compose-$COMPOSE_VERSION"; then
  log "docker-compose v$COMPOSE_VERSION (podman compose 공급자)"
  fetch "https://github.com/docker/compose/releases/download/v$COMPOSE_VERSION/docker-compose-linux-aarch64" "$COMPOSE_SHA256" "$tmp/docker-compose"
  install -D -m 0755 "$tmp/docker-compose" /usr/local/lib/docker/cli-plugins/docker-compose
  mark "compose-$COMPOSE_VERSION"
fi

dev_share_setup "$home/.local/share/repo-overlay"  # ---- 25
log "완료(dev): 저장소 $SHARE_PATH, Podman 소켓 /run/user/$uid/podman/podman.sock"

# ======== 노트 ========
# 1 저장소 공유 함수(dev)
#   설명: dev_share_setup 과 그 도우미를 인자 처리보다 위에 둔다. vm_test.sh 가 ROCKY_INSTALL_LIB=1 로 함수만 읽어 가짜 mount 로 부르기 때문이다.
# 2 fstab 편집 방식
#   설명: awk -v 는 \040 같은 이스케이프를 풀어 버려서 값은 ENVIRON 으로 넘긴다. 결과는 임시 파일에 쓴 뒤 cat 으로 덮어 원래 파일의 inode·권한을 지킨다.
# 3 fstab_set_repo
#   설명: 마운트 위치가 SHARE_PATH 인 줄(옛 virtiofs 줄 포함)을 $1 로 바꾸고, 그 아래 덮기 줄보다 앞에 둔다. 손으로 mount -a 해도 저장소 bind 가 먼저 붙는다.
# 4 fstab_esc
#   설명: fstab 필드 구분자와 겹치는 글자를 8진 이스케이프로 바꾼다(\ → \134, 공백 → \040, 탭 → \011). mount 가 다시 풀어 같은 경로를 붙인다.
# 5 share_rel
#   설명: 공유 안의 저장소 위치를 공유 루트 기준 상대 경로로 낸다(루트면 빈 문자열). 루트에 .git·Makefile 이 있으면 루트(QEMU 백엔드), 아니면
#   하위 디렉터리가 하나뿐이고 그 안에 .git·Makefile 이 있을 때 그것(Apple Virtualization 백엔드 — 디렉터리 공유를 "여러 디렉터리 공유"로
#   내보내 태그 루트 아래에 고른 맥 폴더 이름의 디렉터리가 하나 생긴다, 2026-10-29 실측). 이름에 줄바꿈이 있으면 거부한다(fstab 에 못 쓴다).
# 6 share_remount_overlays
#   설명: umount -R 이 일부만 내리고 실패했을 때 덮기 bind 를 fstab 대로 다시 붙인다. 그러지 않으면 VM 산출물이 맥 공유로 새어 나간다.
# 7 dev_share_setup
#   설명: VirtioFS 태그를 SHARE_STAGE 에 마운트하고 저장소 디렉터리를 SHARE_PATH 로 bind, 그 아래 플랫폼별 산출물은 VM 로컬 디렉터리($1)로 덮는다.
#   context=container_file_t: SELinux 레이블이 없는 공유 파일을 Podman 볼륨으로 써도 거부되지 않게. 다시 돌려도 된다.
#   순서: 공유 안을 먼저 보고(저장소를 못 고르면 아무것도 바꾸지 않고 실패) → SHARE_PATH 를 내리고(실패하면 fstab 그대로 두고 실패) → fstab → 마운트.
# 8 1) 공유 안 보기
#   설명: 옛 배치(태그를 SHARE_PATH 에 바로 마운트)로 붙어 있으면 거기서 보고, 아니면 SHARE_STAGE 에 마운트해서 본다.
# 9 공유가 없을 때
#   설명: 공유는 선택이다. UTM 창에서 디렉터리를 직접 붙였을 때만 마운트된다. 없으면 SHARE_PATH 는 VM 로컬 디렉터리이고, 맥의 make test 가
#   rsync 로 작업 트리를 맞춘다(scripts/_vm.sh vm_sync_repo) — 그래서 사용자 소유로 둔다. 태그 줄은 남겨 나중에 붙인 공유가
#   부팅 때 SHARE_STAGE 에 마운트되게 한다(맥의 make test 가 보고 이 스크립트 재실행을 안내한다).
# 10 2) 옛 마운트 내리기
#   설명: SHARE_PATH 가 옛 마운트이거나 다른 폴더의 bind 면 내린다. 일부만 내려가면(EBUSY) 덮기를 다시 붙이고 fstab 은 그대로 둔 채 실패한다.
# 11 3) fstab
#   설명: 태그 → SHARE_STAGE 줄을 더하고, 저장소 bind 는 덮기 줄 앞에 둔다(옛 virtiofs 줄·다른 폴더 줄은 바꾼다). 바꾼 뒤 daemon-reload 로 systemd 에 알린다.
# 12 4) 마운트
#   설명: 아래 마운트 지점 디렉터리는 사용자 소유로 둔다. 공유가 나중에 빠져도 사용자 권한 rsync 로 맞출 수 있어야 한다.
# 13 VM 로컬 덮기
#   설명: 플랫폼이 다른 산출물은 맥과 섞이지 않게 VM 로컬 디렉터리를 bind 로 덮는다: frontend/node_modules(네이티브 모듈 darwin ↔ linux),
#   backend/build·backend/.gradle(맥 IDE 빌드와 동시 실행 충돌). 맥 쪽에는 빈 마운트 지점 디렉터리만 생긴다(gitignore 대상).
# 14 fstab_del_old
#   설명: 공유가 없을 때 옛 배치의 virtiofs 줄(SHARE_PATH)만 지운다. 그 줄은 마운트돼 있지 않으므로 내릴 것은 없다.
# 15 로그인 세션의 열린 파일 수
#   설명: make sonar-* 는 ssh 로그인 세션에서 돌므로 limits.d 로 그 사용자의 nofile 을 131072 로 올려 둔다. 컨테이너는 이 값을 물려받지 않아 compose 의 ulimits 로 따로 준다.
# 16 SELinux 확인
#   설명: enforcing 을 유지한다. 끄지 않고, enforcing 이 아니면 설치를 멈추고 되돌리는 법을 알린다(운영 EC2 와 같은 보안 조건으로 개발한다).
# 17 fetch <url> <sha256> <파일>
#   설명: 받은 파일의 sha256 이 고정값과 다르면 실패한다. 고정 버전 도구는 모두 이것으로 받는다.
# 18 공통 패키지
#   설명: server·dev 가 모두 쓰는 패키지다. container-selinux 는 enforcing 에서 Podman 볼륨 레이블에 필요하다.
# 19 Podman 사용자 소켓
#   설명: Testcontainers·compose 가 DOCKER_HOST 로 쓴다. 사용자 유닛 활성화는 심볼릭 링크로 한다(cloud-init 도중 사용자 매니저를 기다리지 않게).
#   linger 라 부팅 때 사용자 매니저가 뜨며 소켓을 연다.
# 20 유휴 종료 끄기
#   설명: 소켓이 깨우는 API 서비스는 기본으로 5초 유휴면 끝난다. Testcontainers 가 붙잡은 연결이 끊겨 "Broken pipe" 로 컨테이너 시작이
#   실패했다(2026-10-24 실측). 드롭인으로 --time=0 을 준다.
# 21 subuid·subgid
#   설명: rootless Podman 은 이 범위가 있어야 이미지 레이어의 여러 uid 를 풀 수 있다. useradd 는 uid < 1000(개발 VM 은 맥과 같은 uid,
#   예: 501)이면 범위를 주지 않는다 — 없으면 기존 범위와 겹치지 않는 범위를 준다.
# 22 사용자 버스 대기
#   설명: linger 로 뜬 사용자 매니저의 버스가 생길 때까지 최대 30초 기다린 뒤 podman 을 맞춘다. 버스 없이 부르면 사용자 유닛 조작이 실패한다.
# 23 로그인 셸 환경
#   설명: Testcontainers 가 Podman 사용자 소켓을 쓰게 DOCKER_HOST 를 둔다. rootless 라 Ryuk 는 privileged 로 띄운다(소켓을 마운트해야 한다).
# 24 개발 도구(dev)
#   설명: server 프로필은 여기 앞에서 끝난다. eBPF 빌드에 쓰는 clang·llvm·libbpf-devel·bpftool·kernel-devel 은 CRB 저장소가 필요해 켠다.
# 25 저장소 공유 설정(dev)
#   설명: 위 dev_share_setup 을 VM 로컬 덮기 디렉터리와 함께 부른다.
#   공유가 마운트돼 있을 때만 bind 가 설정된다 — VM 을 만든 뒤(cloud-init 이 이미 돈 뒤) UTM 창에서 공유를 붙였다면 VM 을 다시 켜고 한 번 다시 돌린다:
#     ssh board-rocky9.8 sudo /usr/local/sbin/rocky-install.sh --profile dev --user rocky --share-tag share --share-path /repo
#   (맥의 make test 가 bind 가 빠진 것을 알아보고 이 명령을 안내한다 — scripts/_vm.sh vm_check_overlays·vm_check_share_unbound)
