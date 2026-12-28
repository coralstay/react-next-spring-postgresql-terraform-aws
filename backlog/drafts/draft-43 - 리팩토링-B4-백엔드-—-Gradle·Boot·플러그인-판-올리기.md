---
id: DRAFT-43
title: '[리팩토링] B4 백엔드 — Gradle·Boot·플러그인 판 올리기'
status: Draft
assignee: []
created_date: '2026-12-28T06:44:00Z'
updated_date: '2026-12-28T06:44:00Z'
labels:
  - quality
  - refactor
dependencies: []
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 백엔드 절의 후보 단위 B4.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- GR-3: 3 개(2026-12-27 기준 — Gradle 9.7.1 → 9.x 최신 9.9.4 · Boot 플러그인 4.1.1 → 4.1 줄 최신 4.1.4 · sonarqube 7.5.0.8588 → 7.6.0.18749, dependency-management 1.1.7·pitest 1.19.0 은 최신 · Boot 4.2 는 메이저 판 결정이라 세지 않았다)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Gradle 9.7.1 → 9.9.x(래퍼 4 파일), Boot 플러그인 4.1.1 → 4.1 줄 최신, sonarqube 플러그인 7.5 → 7.6, 관례 문서의 판 목록·`docs.gradle.org/9.7.1` 링크
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 GR-3 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(scripts/test/sonar_test.sh, scripts/test/repo_test.sh, scripts/test/conventions_test.sh, backend/src/test/java/com/example/board/HealthEndpointTest.java)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 make test(VM) all tests passed 기록이 노트에 있다
- [ ] #2 독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저(2026-12-28) "모두 진행": refactor-gap.md 의 후보 단위를 모두 카드로 연다. 유저는 enclave 승인 창에서 카드·코드를 보며 push 를 승인한다.
### Objective
단위 B4(백엔드): 규칙 GR-3, 예상 파일 6 개, 지킬 테스트 `scripts/test/sonar_test.sh`, `scripts/test/repo_test.sh`, `scripts/test/conventions_test.sh`, `backend/src/test/java/com/example/board/HealthEndpointTest.java`, 위험 중간, 우선순위 2. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
B4: Gradle 마이너 판은 폐기 경고가 오류로 바뀔 수 있고 래퍼 jar 가 바뀐다. make test 에 걸리지 않는 pitest(`make test-mutation`)·jacoco(`make test-coverage`) 플러그인 호환도 따로 돌려 본다. Boot 패치 판은 의존성 판 묶음(BOM)이 같이 오른다 — 계약 테스트(`contract/openapi.json`)와 springdoc 3.2.0 의 Boot 4.1 줄 맞춤(`build.gradle.kts` 주석)을 다시 본다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
