#!/usr/bin/env bash
# ---
# title: install-infracost
# description: CI 에서 infracost CLI 를 고정 버전·sha256 검증으로 설치하는 스크립트 — 같은 버전이 있으면 건너뛰고, sha256 이 다르거나 고정하지 않은 아키텍처면 설치하지 않고 실패
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2026-11-06'
# ---
# [설계 메모]
# infracost CLI 고정 버전 설치 (TASK-66#1). CI(.github/workflows/cost.yml)가 쓴다.
# 개발 VM 은 deploy/rocky/install.sh dev 프로필이 같은 버전·arm64 sha256 으로 설치한다(scripts/test/cost_test.sh 가 두 값을 비교한다).
# 버전을 올릴 때는 릴리스의 infracost-linux-<arch>.tar.gz.sha256 값으로 여기와 install.sh 를 같이 바꾼다.
#   scripts/ci/install-infracost.sh <설치 디렉터리>   같은 버전이 이미 있으면 건너뛴다
set -euo pipefail

INFRACOST_VERSION="0.10.47"
INFRACOST_SHA256_ARM64="1db33dddcac989f39687fa9bf00ed9d8cce4268450578848e5bf6287ad8a7b44"
INFRACOST_SHA256_AMD64="df098d5565b78cc23de57e1dac9f2a02491691322cbd690dca9b197e3e02fe93"

log() { echo "==> [infracost] $*" >&2; }
die() { echo "ERROR: [infracost] $*" >&2; exit 1; }

dest="${1:-}"
[[ -n "$dest" ]] || die "사용: $0 <설치 디렉터리>"
case "$(uname -m)" in
  aarch64 | arm64) arch=arm64; sha="$INFRACOST_SHA256_ARM64" ;;
  x86_64 | amd64) arch=amd64; sha="$INFRACOST_SHA256_AMD64" ;;
  *) die "고정하지 않은 아키텍처: $(uname -m) (linux arm64·amd64 만)" ;;
esac

if [[ -x "$dest/infracost" ]] && [[ "$("$dest/infracost" --version 2>/dev/null | head -n1)" = "Infracost v$INFRACOST_VERSION" ]]; then  # ---- 1
  log "v$INFRACOST_VERSION 이 이미 있다 — 건너뛴다"
  exit 0
fi

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
log "v$INFRACOST_VERSION (linux-$arch) 받기"
curl -fsSL --retry 3 -o "$tmp/infracost.tar.gz" \
  "https://github.com/infracost/infracost/releases/download/v$INFRACOST_VERSION/infracost-linux-$arch.tar.gz"
echo "$sha  $tmp/infracost.tar.gz" | sha256sum -c - >/dev/null || die "sha256 불일치: infracost-linux-$arch.tar.gz"
tar -xzf "$tmp/infracost.tar.gz" -C "$tmp" "infracost-linux-$arch"
mkdir -p "$dest"
install -m 0755 "$tmp/infracost-linux-$arch" "$dest/infracost"
log "설치: $dest/infracost"

# ======== 노트 ========
# 1 버전 정확히 비교
#   설명: --version 첫 줄이 "Infracost v<버전>" 과 정확히 같을 때만 건너뛴다. 부분 일치로 비교하면 v0.10.470 이 설치돼 있어도 건너뛰게 된다.
