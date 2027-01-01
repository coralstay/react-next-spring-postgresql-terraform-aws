#!/usr/bin/env bash
# ---
# title: k3s-install
# description: 개발 VM 과 AWS Rocky 노드가 함께 쓰는 k3s 설치(root, 다시 돌려도 됨) — 고정 버전 v1.36.4+k3s1 바이너리·설치 스크립트·k3s-selinux RPM 을 sha256 으로 확인해 설치하고 metrics-server 를 끈 설정을 둔다. 개발 VM 은 부팅 때 켜지 않고(--enable 이면 켠다), SELinux 가 enforcing 이 아니면 실패
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-26'
# updated_date: '2026-11-26'
# ---
# [설계 메모] k3s 설치 (TASK-36#1). make k8s-up(scripts/k8s.sh)이 VM 안에서 k3s 가 없거나 버전이 다르면 sudo 로 부르고,
# AWS 노드(infra/platform 의 k3s_install_cmd, TASK-52)는 user_data 가 --enable 로 부른다. 같은 스크립트·같은 고정값이다.
#   (인자 없음)   개발 VM: 설치만 하고 서비스는 켜지 않는다(INSTALL_K3S_SKIP_ENABLE·SKIP_START) — 메모리를 쓰는 시점은 make k8s-up 이 정한다
#   --enable      AWS 노드: 부팅 때 켜고 지금 시작한다
# 설치: k3s-selinux RPM(고정 sha256, dnf 로 로컬 파일 설치) → k3s 바이너리(고정 sha256) → 설정 config.yaml.d/00-board.yaml
# (selinux: true, metrics-server 끔, kubeconfig 0600 — root 만 읽는다) → 공식 설치 스크립트(태그에 고정한 install.sh, 고정 sha256)를
# INSTALL_K3S_SKIP_DOWNLOAD 로 돌려 systemd 유닛·k3s-killall.sh·k3s-uninstall.sh 를 만든다.
# 다시 돌리면: 같은 버전이 설치돼 있으면(바이너리 버전 + 유닛 + 표식) 아무것도 바꾸지 않는다. 받은 파일은 캐시(K3S_CACHE_DIR)에 두어
# make k8s-down(k3s-uninstall.sh)이 지운 뒤에도 다시 받지 않는다(캐시도 sha256 을 다시 확인한다).
# 버전을 올릴 때: 세 sha256 을 같이 바꾸고(k3s 릴리스의 sha256sum-arm64.txt·태그의 install.sh·k3s-selinux 릴리스), kubeconform 스키마
# 버전(scripts/k8s-validate.sh)도 같은 마이너로 맞춘다.
# 테스트용 환경변수: K3S_BIN_DIR, K3S_CONFIG_DIR, K3S_CACHE_DIR, K3S_SYSTEMD_DIR, K3S_STAMP_DIR(경로를 임시 디렉터리로).
set -euo pipefail

K3S_VERSION="v1.36.4+k3s1"
K3S_SHA256="c920706346d5ad4e5cd3c7bf1bb09ce71ebe07fec829e513e40f1caf98aed8bb"  # ---- 1
K3S_INSTALLER_SHA256="46177d4c99440b4c0311b67233823a8e8a2fc09693f6c89af1a7161e152fbfad"
K3S_SELINUX_RPM="k3s-selinux-1.6-1.el9.noarch"
K3S_SELINUX_URL="https://github.com/k3s-io/k3s-selinux/releases/download/v1.6.stable.1/$K3S_SELINUX_RPM.rpm"
K3S_SELINUX_SHA256="23d0095a766b89317d2bdbe8773825987db7221e48743417930a994ca1096793"
K3S_URL="https://github.com/k3s-io/k3s/releases/download/${K3S_VERSION/+/%2B}/k3s-arm64"
K3S_INSTALLER_URL="https://raw.githubusercontent.com/k3s-io/k3s/${K3S_VERSION/+/%2B}/install.sh"

BIN_DIR="${K3S_BIN_DIR:-/usr/local/bin}"
CONFIG_DIR="${K3S_CONFIG_DIR:-/etc/rancher/k3s}"
CACHE_DIR="${K3S_CACHE_DIR:-/var/cache/board-k3s}"
SYSTEMD_DIR="${K3S_SYSTEMD_DIR:-/etc/systemd/system}"
STAMP_DIR="${K3S_STAMP_DIR:-/usr/local/lib/rocky-install}"
STAMP="$STAMP_DIR/k3s-$K3S_VERSION"

log() { echo "==> [k3s-install] $*" >&2; }
die() { echo "ERROR: [k3s-install] $*" >&2; exit 1; }

ENABLE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --enable) ENABLE=1; shift ;;
    *) die "모르는 인자: $1 (사용: $0 [--enable])" ;;
  esac
done

[[ "$(id -u)" = 0 ]] || die "root 로 실행한다(make k8s-up 이 sudo 로 부른다)"
[[ "$(uname -m)" = aarch64 ]] || die "aarch64 만 고정했다(개발 VM·t4g EC2). 지금: $(uname -m)"
[[ "$(getenforce)" = Enforcing ]] || die "SELinux 가 Enforcing 이 아니다($(getenforce)) — 끄지 않는다. /etc/selinux/config 를 enforcing 으로 되돌리고 재부팅"  # ---- 2

fetch() {  # ---- 3
  local url="$1" sum="$2" out="$3"
  if [[ -f "$out" ]] && echo "$sum  $out" | sha256sum -c - >/dev/null 2>&1; then return 0; fi
  log "받기: $url"
  curl -fsSL --retry 3 -o "$out.part" "$url" || { rm -f "$out.part"; die "받지 못했다: $url"; }
  echo "$sum  $out.part" | sha256sum -c - >/dev/null || { rm -f "$out.part"; die "sha256 불일치: $url (고정 $sum)"; }
  mv "$out.part" "$out"
}

installed_version() { "$BIN_DIR/k3s" --version 2>/dev/null | awk 'NR == 1 { print $3 }'; }

if [[ -f "$STAMP" ]] && [[ "$(installed_version)" = "$K3S_VERSION" ]] && [[ -f "$SYSTEMD_DIR/k3s.service" ]] \
  && rpm -q "$K3S_SELINUX_RPM" >/dev/null 2>&1 && [[ "$ENABLE" = 0 ]]; then  # ---- 4
  log "k3s $K3S_VERSION 이 이미 설치돼 있다 — 바꾸지 않는다"
  exit 0
fi

mkdir -p "$CACHE_DIR" "$STAMP_DIR" "$CONFIG_DIR/config.yaml.d" "$BIN_DIR"

if ! rpm -q "$K3S_SELINUX_RPM" >/dev/null 2>&1; then
  log "k3s-selinux: $K3S_SELINUX_RPM"
  fetch "$K3S_SELINUX_URL" "$K3S_SELINUX_SHA256" "$CACHE_DIR/$K3S_SELINUX_RPM.rpm"
  dnf -y -q install "$CACHE_DIR/$K3S_SELINUX_RPM.rpm"
fi

if [[ "$(installed_version)" != "$K3S_VERSION" ]]; then
  log "k3s $K3S_VERSION 바이너리"
  fetch "$K3S_URL" "$K3S_SHA256" "$CACHE_DIR/k3s-arm64-$K3S_VERSION"
  install -m 0755 "$CACHE_DIR/k3s-arm64-$K3S_VERSION" "$BIN_DIR/k3s"
fi

cat >"$CONFIG_DIR/config.yaml.d/00-board.yaml.tmp" <<'YAML'  # ---- 5
# deploy/rocky/k3s-install.sh 가 쓴다(TASK-36) — 손으로 고치지 않는다(다시 쓰인다)
selinux: true
disable:
  - metrics-server
write-kubeconfig-mode: "0600"
YAML
mv "$CONFIG_DIR/config.yaml.d/00-board.yaml.tmp" "$CONFIG_DIR/config.yaml.d/00-board.yaml"

fetch "$K3S_INSTALLER_URL" "$K3S_INSTALLER_SHA256" "$CACHE_DIR/install-$K3S_VERSION.sh"
installer_env=(INSTALL_K3S_SKIP_DOWNLOAD=true INSTALL_K3S_VERSION="$K3S_VERSION" INSTALL_K3S_SKIP_SELINUX_RPM=true INSTALL_K3S_BIN_DIR="$BIN_DIR")
if [[ "$ENABLE" = 1 ]]; then
  log "systemd 유닛 + 부팅 때 켜기 + 지금 시작(--enable)"
else
  installer_env+=(INSTALL_K3S_SKIP_ENABLE=true INSTALL_K3S_SKIP_START=true)  # ---- 6
  log "systemd 유닛만(부팅 때 켜지 않는다 — make k8s-up 이 시작한다)"
fi
env "${installer_env[@]}" sh "$CACHE_DIR/install-$K3S_VERSION.sh" server

[[ "$(installed_version)" = "$K3S_VERSION" ]] || die "설치 뒤 k3s 버전이 $K3S_VERSION 이 아니다: $(installed_version)"
: >"$STAMP"
log "완료: k3s $K3S_VERSION (SELinux Enforcing, $K3S_SELINUX_RPM, metrics-server 끔)"

# ======== 노트 ========
# 1 고정값 세 개
#   설명: k3s-arm64 는 릴리스의 sha256sum-arm64.txt 값, 설치 스크립트는 같은 태그의 install.sh(get.k3s.io 는 움직이므로 쓰지 않는다),
#   k3s-selinux 는 v1.6.stable.1 릴리스의 el9 RPM 이다. 2026-11-26 에 받아 확인했다.
# 2 SELinux 확인
#   설명: deploy/rocky/install.sh 와 같다. enforcing 을 유지하고 k3s 는 k3s-selinux 정책(container-selinux 위)과 selinux: true 로 돈다.
# 3 fetch <url> <sha256> <파일>
#   설명: 캐시에 있고 sha256 이 맞으면 다시 받지 않는다. 받은 파일이 고정값과 다르면 지우고 실패한다.
# 4 다시 돌리기
#   설명: 같은 버전의 바이너리·유닛·표식·RPM 이 모두 있으면 아무것도 하지 않는다(서비스를 재시작하지 않는다). --enable 은 매번
#   설치 스크립트를 돌려 enable·start 를 보장한다(공식 스크립트도 다시 돌려도 된다).
# 5 k3s 설정
#   설명: config.yaml.d 드롭인이다. AWS user_data 가 같은 디렉터리에 10-data.yaml(data-dir·node-name)을 따로 둔다 — 서로 덮지 않는다.
#   metrics-server 는 메모리 예산 때문에 끈다(예산·kubectl top 이 필요해지면 그때 켠다). kubeconfig 는 root 만 읽고, make k8s-up 이
#   VM 사용자의 ~/.kube/board-k3s.yaml 로 복사한다(VM 밖으로 나가지 않는다).
# 6 부팅 때 켜지 않기
#   설명: 개발 VM 은 5GB 라 k3s 가 부팅 때 켜지면 make test(Testcontainers)·SonarQube 와 메모리가 겹친다. 유닛만 만들고, 켜고 끄는 것은
#   make k8s-up·k8s-stop 이 한다.
