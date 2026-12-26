#!/usr/bin/env bash
# ---
# title: test
# description: make test 와 CI 가 쓰는 전체 테스트 진입점 — 맥이면 개발 VM 에 위임하고, 떠 있는 k3s 를 멈추고 SonarQube 가 떠 있으면 거부한 뒤 셸 스위트·Terraform·백엔드·프론트 테스트를 차례로 돌린다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2026-12-26'
# ---
# [설계 메모] 리포·Terraform·백엔드·프론트 테스트를 한 번에 실행한다. 로컬 `make test`와 CI가 같이 쓴다.
# Terraform 은 fmt 검사 + 루트 스택(infra/bootstrap, infra/main, infra/platform)과 tests/*.tftest.hcl 이 있는 모듈마다 init(-backend=false)·validate·test(mock_provider, 오프라인). terraform 이 없으면 경고 후 건너뛴다.
# 백엔드 테스트는 Testcontainers를 쓰므로 Docker(또는 Podman 소켓 — DOCKER_HOST)가 떠 있어야 한다.
# TASK-64#5 맥에는 컨테이너 런타임이 없다 — 맥에서 실행하면 사전 검사(VM 이 꺼져 있으면 켜지 않고 실패) 뒤 Rocky 개발 VM 안에서
# 같은 make test 를 돌린다(ssh board-rocky9.8, 게스트 hostname 확인 뒤). 저장소는 기본으로 rsync 로 작업 트리를 VM 로컬 /repo 에 맞추고, UTM 창에서 VirtioFS 공유를
# 직접 붙였으면(선택) 동기화 없이 그 /repo 를 쓴다(scripts/_vm.sh). VM 안·CI(ubuntu)에서는 그대로 실행한다. VM_PROXY=0 이면 맥에서도 그대로.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=scripts/_vm.sh
source "$ROOT/scripts/_vm.sh"
vm_proxy_if_mac "make test"

# TASK-36#6 VM 안 k3s 가 떠 있으면 먼저 멈춘다(Testcontainers 와 동시에 띄우지 않는다 — 5GB VM). 커밋 훅의 make test 에도 적용된다.
"$ROOT/scripts/k8s.sh" stop-if-running "make test"
# TASK-67#2 SonarQube 가 떠 있으면 거부한다(B1 — 5GB VM 에서 같이 띄우지 않는다). 커밋 훅의 make test 에도 적용된다
"$ROOT/scripts/sonar.sh" refuse-if-running "make test"

echo "==> repo"
"$ROOT/scripts/test/repo_test.sh"

echo "==> source-header"
"$ROOT/scripts/test/source_header_test.sh"

echo "==> deploy"
"$ROOT/scripts/test/deploy_test.sh"

echo "==> tools"
"$ROOT/scripts/test/tools_test.sh"

echo "==> k8s"
"$ROOT/scripts/test/k8s_test.sh"

echo "==> vm"
"$ROOT/scripts/test/vm_test.sh"

echo "==> platform"
"$ROOT/scripts/test/platform_test.sh"

echo "==> cost"
"$ROOT/scripts/test/cost_test.sh"

echo "==> sonar"
"$ROOT/scripts/test/sonar_test.sh"

echo "==> conventions"
"$ROOT/scripts/test/conventions_test.sh"

echo "==> test-layers"
"$ROOT/scripts/test/test_layers_test.sh"

echo "==> terraform"
if command -v terraform >/dev/null 2>&1; then
  export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$HOME/.terraform.d/plugin-cache}"  # ---- 1
  mkdir -p "$TF_PLUGIN_CACHE_DIR"
  terraform fmt -check -recursive "$ROOT/infra"
  while IFS= read -r dir; do  # ---- 2
    echo "--> $dir"
    terraform -chdir="$dir" init -backend=false -input=false -no-color >/dev/null
    terraform -chdir="$dir" validate -no-color
    if ls "$dir"/tests/*.tftest.hcl >/dev/null 2>&1; then
      terraform -chdir="$dir" test -no-color
    fi
  done < <({
    printf '%s\n' "$ROOT/infra/bootstrap" "$ROOT/infra/main" "$ROOT/infra/platform"
    find "$ROOT/infra" -path '*/.terraform' -prune -o -type d -name tests -print \
      | while IFS= read -r t; do ls "$t"/*.tftest.hcl >/dev/null 2>&1 && dirname "$t"; done
  } | sort -u)
else
  echo "WARNING: terraform 이 없어 infra 테스트(fmt·validate·test)를 건너뛴다" >&2
fi

echo "==> backend"
"$ROOT/scripts/k8s.sh" stop-if-running "make test (backend)"  # ---- 3
(cd "$ROOT/backend" && ./gradlew test --console=plain)

echo "==> frontend"
(
  cd "$ROOT/frontend"
  # node_modules 가 없거나 package.json·package-lock.json 이 마지막 설치와 다르면 npm ci (TASK-35#3)
  "$ROOT/scripts/frontend-deps.sh"
  npm test
)

echo "==> all tests passed"

# ======== 노트 ========
# 1 provider 캐시 공유
#   설명: 모듈마다 provider 를 다시 받지 않게 플러그인 캐시를 같이 쓴다. 테스트는 mock_provider 라 AWS 자격 증명이 필요 없다.
# 2 Terraform 대상 디렉터리
#   설명: 루트 스택(infra/bootstrap, infra/main, infra/platform)은 테스트 유무와 상관없이 init(-backend=false)·validate 한다. 모듈은 tests/*.tftest.hcl 이 있는 곳만 돈다.
# 3 백엔드 직전 k3s 재검사
#   설명: 시작 검사와 여기 사이(수 분)에 누가 k3s 를 다시 띄웠을 수 있다. Testcontainers 직전에 한 번 더 멈춘다(TOCTOU).
