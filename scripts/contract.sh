#!/usr/bin/env bash
# ---
# title: contract
# description: API 계약 파일 다시 만들기(make contract-update) — 백엔드 OpenApiContractTest 갱신 모드로 contract/openapi.json, 프론트 생성기로 src/lib/api-schema.gen.ts 를 쓰고, 맥이면 VM 에서 만든 두 파일을 맥 작업 트리로 가져온다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# task: TASK-73
# created_date: '2026-12-10'
# updated_date: '2026-12-10'
# ---
# [왜] 백엔드 API 를 바꾸면 계약 테스트(OpenApiContractTest·api-types.test.ts)가 "contract/openapi.json 이 낡았다"로 실패한다(TASK-73).
#   스펙과 생성 타입은 손으로 고치지 않으므로 한 명령으로 둘 다 다시 만들어야 한다. 맥에는 컨테이너 런타임이 없어 VM 에서 만들고, VM 저장소는
#   rsync 로 맥 → VM 한 방향만 맞추므로 결과를 맥으로 가져와야 커밋할 수 있다.
# [동작] 입력: update → 맥이면 vm_proxy_if_mac 으로 같은 명령을 VM 에서 돌린 뒤(하위 셸), VirtioFS 공유가 아니면 두 파일을 ssh cat 으로 가져온다.
#   VM·리눅스면 k3s 정지·SonarQube 거부 → gradle test -PtestLayer=contract -PcontractUpdate --tests *.OpenApiContractTest(스펙 파일 쓰기)
#   → frontend-deps → CONTRACT_UPDATE=1 vitest --project contract api-types.test.ts(타입 파일 쓰기) → 출력: 다음 할 일(git diff·make test-contract).
# [확인] scripts/test/test_layers_test.sh(가짜 gradlew·npx 로 순서·인자·환경변수). 실제 갱신 결과는 TASK-73 카드 노트.
# [한계] 스펙이 바뀐 뒤 프론트 MSW 모의가 새 계약과 맞는지는 이 명령이 아니라 make test-contract(또는 make test)가 본다.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILES=(contract/openapi.json frontend/src/lib/api-schema.gen.ts)

usage() { echo "사용법: scripts/contract.sh update   (make contract-update — contract/openapi.json 과 프론트 생성 타입을 다시 만든다)" >&2; exit 2; }

[ "${1:-}" = update ] || usage

# shellcheck source=scripts/_vm.sh
source "$ROOT/scripts/_vm.sh"

if vm_on_mac; then
  (vm_proxy_if_mac "./scripts/contract.sh update")  # ---- 1
  if ! vm_repo_is_virtiofs; then
    share="$(cd "$(vm_share_dir)" && pwd -P)"
    here="$(cd "$ROOT" && pwd -P)"
    dir="$VM_GUEST_REPO${here#"$share"}"
    for f in "${FILES[@]}"; do
      if ! vm_ssh "cat $(vm_q "$dir/$f")" >"$ROOT/$f.tmp"; then  # ---- 2
        rm -f "$ROOT/$f.tmp"
        vm_die "VM 의 $dir/$f 를 가져오지 못했다(ssh $VM_SSH_HOST) — VM 에서는 만들어졌으니 다시 make contract-update"
      fi
      mv "$ROOT/$f.tmp" "$ROOT/$f"
      echo "==> VM → 맥: $f"
    done
  fi
  exit 0
fi

"$ROOT/scripts/k8s.sh" stop-if-running "make contract-update"
"$ROOT/scripts/sonar.sh" refuse-if-running "make contract-update"

echo "==> backend: contract/openapi.json (OpenApiContractTest, 갱신 모드)"
(cd "$ROOT/backend" && ./gradlew test -PtestLayer=contract -PcontractUpdate --tests '*.OpenApiContractTest' --console=plain)

echo "==> frontend: src/lib/api-schema.gen.ts (openapi-typescript)"
"$ROOT/scripts/frontend-deps.sh"
(cd "$ROOT/frontend" && CONTRACT_UPDATE=1 npx vitest run --project contract src/contract/api-types.test.ts)

echo "==> 다시 만들었다: ${FILES[*]} — git diff 로 계약 변화를 보고, make test-contract 로 프론트 모의가 새 계약에 맞는지 본 뒤 커밋한다"

# ======== 노트 ========
# 1 VM 에서 만들고 가져오기
#   설명: vm_proxy_if_mac 은 끝에 exit 하므로 하위 셸에서 부른다(실패하면 set -e 로 여기서 멈춘다). rsync 동기화(맥 → VM)라 VM 이 쓴 파일은
#   맥에 없다 — 같은 경로 계산(공유 디렉터리 기준 상대 경로)으로 VM 저장소의 두 파일을 ssh cat 으로 받아 임시 파일 → mv 로 바꾼다.
#   VirtioFS 공유면 VM 이 맥 작업 트리에 바로 쓰므로 가져오지 않는다.
# 2 가져오기는 조건문 안에서
#   설명: vm_ssh(vm_retry_agent)는 안에서 grep 이 빈 결과로 1 을 내도 되는 줄이 있어, set -e 가 걸린 맨 문장으로 부르면 성공한 cat 뒤에도 스크립트가
#   멈췄다(TASK-73 실측: 파일이 맥으로 오지 않고 make 가 Error 1). if 조건으로 불러 set -e 를 끄고 종료 코드로만 판단한다.
