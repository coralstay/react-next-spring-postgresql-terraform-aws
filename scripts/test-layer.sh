#!/usr/bin/env bash
# ---
# title: test-layer
# description: 테스트 피라미드 한 층만 돌리는 진입점(make test-unit·test-slice·test-contract·test-coverage·test-mutation, 자리표시 test-nfr·test-platform) — 맥이면 개발 VM 으로 넘기고, k3s 정지·SonarQube 거부 뒤 백엔드 JUnit 태그 층과 프론트 vitest 프로젝트, 또는 변이 테스트(PIT·Stryker)를 돌린다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# task: TASK-71, TASK-73, TASK-74
# created_date: '2026-12-08'
# updated_date: '2026-12-10'
# ---
# [왜] 테스트를 층별로 돌릴 방법이 make test(전체)·test-integration 뿐이었고, 커버리지 기준(백 88·프 92)은 PR 의 Sonar 게이트에만 있어
#   make test·브랜치 push 는 기준 없이 통과했다(TASK-71, 2026-11-30 조사). 무거운 층을 커밋 훅 make test 에 더할 수는 없다(8GB 맥·5GB VM, TASK-71#B1).
# [동작] 입력: 층 이름 하나 → 자리표시 층(nfr·platform)은 "아직 없음 — 카드" 를 출력하고 0(아무것도 돌리지 않는다) →
#   실행 층은 맥이면 VM 으로 넘기고(vm_proxy_if_mac), k3s 정지·SonarQube 거부 뒤
#   unit:     gradle test -PtestLayer=unit(태그 없는 클래스) + vitest --project unit(lib·hooks)
#   slice:    gradle test -PtestLayer=slice(@Tag("slice") — 부분 컨텍스트·stub) + vitest --project slice(app·components 렌더 + MSW)
#   contract: gradle test -PtestLayer=contract(@Tag("contract") — 스펙 생성·커밋 파일 비교, 오류 코드 스캔) + vitest 전체(contract 프로젝트 +
#             모든 MSW 모의·요청의 스펙 검사가 unit·slice 테스트 안에서 돈다, TASK-73)
#   coverage: gradle -Pcoverage test jacocoTestReport jacocoTestCoverageVerification(전체) + npm run test:coverage(전체, thresholds)
#   mutation: gradle pitest(PIT — auth·security·글 서비스·첨부 서비스, 단위 층 테스트만, threads 2) + npm run test:mutation(Stryker — 프론트 핵심 lib 7개,
#             lib 단위 테스트만, concurrency 2). 둘 다 변이 점수를 출력하고 하한 미만이면 실패한다(TASK-74). 무거워서 make test 에는 없다(TASK-71#B1)
#   → 출력: 첫 실패의 종료 코드. 통합 층은 scripts/test-integration.sh, E2E 는 scripts/e2e.sh 가 맡는다(Makefile).
# [확인] scripts/test/test_layers_test.sh(가짜 gradlew·npm 으로 층별 인자·사전 검사 순서·자리표시 출력). VM 실행 결과·층별 개수·변이 점수는 TASK-71·TASK-73·TASK-74 카드 노트.
# [한계] 층 나누기는 JUnit 태그·vitest include 규칙에 기댄다 — 태그를 빠뜨린 스프링 테스트는 unit 층에 섞인다(test_layers_test 가 소스 문자열로 잡는다).
#   coverage 는 층과 무관하게 전체를 돈다(Sonar 와 같은 측정 범위) — make test 와 백엔드·프론트 테스트를 한 번 더 돌리는 셈이다.
#   mutation 은 대상을 좁혀도 수십 분 걸린다(5GB VM 실측은 TASK-74 노트) — 변이 대상 밖 코드의 단언 세기는 재지 않는다.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LAYER="${1:-}"

usage() { echo "사용법: scripts/test-layer.sh unit|slice|contract|coverage|mutation|nfr|platform (통합: make test-integration, E2E: make test-e2e)" >&2; exit 2; }

placeholder() {  # ---- 1
  echo "==> make test-$LAYER: 아직 없음 — $1. 이 층의 테스트는 그 카드가 만든다(지금은 아무것도 돌리지 않고 성공으로 끝난다, docs/test-boundaries.md)"
  exit 0
}

case "$LAYER" in
  nfr) placeholder "TASK-77(부하 k6·DAST ZAP·배포 후 자동 확인)" ;;
  platform) placeholder "TASK-76(이미지 기동·k3s 스모크 자동)" ;;
  unit | slice | contract | coverage | mutation) ;;
  *) usage ;;
esac

# TASK-64#5 맥에는 컨테이너 런타임이 없다 — 맥이면 사전 검사 후 Rocky 개발 VM 안에서 같은 명령을 돌린다(scripts/_vm.sh)
# shellcheck source=scripts/_vm.sh
source "$ROOT/scripts/_vm.sh"
vm_proxy_if_mac "./scripts/test-layer.sh $LAYER"

# TASK-36#6·TASK-67#2 gradle 데몬·Testcontainers 와 k3s·SonarQube 를 5GB VM 에 같이 띄우지 않는다(make test 와 같은 순서)
"$ROOT/scripts/k8s.sh" stop-if-running "make test-$LAYER"
"$ROOT/scripts/sonar.sh" refuse-if-running "make test-$LAYER"

echo "==> backend ($LAYER)"
if [ "$LAYER" = coverage ]; then
  (cd "$ROOT/backend" && ./gradlew -Pcoverage test jacocoTestReport jacocoTestCoverageVerification --console=plain)  # ---- 2
elif [ "$LAYER" = mutation ]; then
  (cd "$ROOT/backend" && ./gradlew pitest --console=plain)  # ---- 3
else
  (cd "$ROOT/backend" && ./gradlew test -PtestLayer="$LAYER" --console=plain)
fi

echo "==> frontend ($LAYER)"
"$ROOT/scripts/frontend-deps.sh"
if [ "$LAYER" = coverage ]; then
  (cd "$ROOT/frontend" && npm run test:coverage)
elif [ "$LAYER" = contract ]; then
  (cd "$ROOT/frontend" && npm test)  # ---- 4
elif [ "$LAYER" = mutation ]; then
  (cd "$ROOT/frontend" && npm run test:mutation)
else
  (cd "$ROOT/frontend" && npm test -- --project "$LAYER")
fi

echo "==> make test-$LAYER passed"

# ======== 노트 ========
# 1 자리표시 층
#   설명: 아직 테스트가 없는 층은 가짜 테스트를 돌리지 않고 담당 카드를 알린 뒤 0 으로 끝난다. 맥에서도 VM 에 넘기지 않는다(돌릴 것이 없다).
#   그 카드가 테스트를 만들면 이 case 를 실행 층으로 옮긴다.
# 2 커버리지는 전체 테스트로
#   설명: Sonar 게이트(scripts/_sonar.sh)가 재는 커버리지는 모든 테스트(단위·슬라이스·통합)의 합이라 층 필터 없이 돈다. 하한 값은 build.gradle.kts(JaCoCo)와
#   frontend/vitest.config.mts(thresholds)에 있고 test_layers_test 가 Sonar 게이트와 같은지 본다.
# 3 변이 테스트
#   설명: PIT(build.gradle.kts 의 pitest 블록)와 Stryker(frontend/stryker.config.mjs)는 하한(mutationThreshold·thresholds.break) 미만이면 실패한다.
#   하한 값과 실측은 docs/test-boundaries.md '변이 테스트' 절, test_layers_test 가 둘이 같은지 본다. 백엔드가 실패하면 프론트는 돌지 않는다(set -e).
#   관련: TASK-74#3
# 4 계약 층의 프론트는 전체
#   설명: MSW 모의 응답·api.ts 요청의 스펙 검사(src/test/contract.ts)는 vitest.setup.ts 가 모든 테스트에 건다 — 핸들러는 unit·slice 테스트 안에 있으므로
#   contract 프로젝트(타입 신선도·오류 코드 매핑·검사기 자체)만 돌면 모의 대부분을 보지 못한다. 그래서 vitest 는 프로젝트를 고르지 않고 전체를 돈다(TASK-73).
