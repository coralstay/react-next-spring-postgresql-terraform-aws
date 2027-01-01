---
id: TASK-105
title: '[리팩토링] S8-2 셸·Make — 실행 스크립트 구조(함수·main) 뒤 9 파일'
status: To Do
assignee: []
created_date: '2026-12-28T06:44:00Z'
updated_date: '2027-01-01T05:47:00Z'
labels:
  - quality
  - refactor
dependencies: []
references:
  - >-
    backlog/decisions/decision-13 -
    셸-구조-함수-설명·main·readonly-는-실행-스크립트-몫-·-대문자-전역-·-eval-예외.md
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
priority: low
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S8-2.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).
저장소 결정 decision-13(2027-01-01): SH-7 · SH-8 · SH-10 은 실행 스크립트만 따진다. 라이브러리(`_*.sh`)와 테스트(`/test/`)는 뺀다.

재 둔 격차(TASK-95 가 2027-01-01 커밋 `d2712a2` 위에서 다시 쟀다, 시작할 때 다시 잰다):
- SH-7: 8 파일(실행 스크립트의 첫 함수와 마지막 함수 사이에 실행 코드가 끼어 있다 — 어림 검사)
- SH-8: 18 파일(실행 스크립트인데 함수가 있고 `main "$@"` 가 없다, `main` 을 쓰는 파일 0개)
- SH-10: 21 파일(실행 스크립트인데 맨 위 대문자 상수가 있고 `readonly` 가 없다 — 함수가 있는 17 은 S8-1·S8-2, 없는 4 는 S8-3)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 S8-1 과 같은 일을 실행 스크립트(함수가 있는 18 파일) 뒤 9 파일에: 함수를 상수 아래로 모으고 `main "$@"`, 바꾸지 않는 상수에 `readonly` (decision-13 — 실행 스크립트만)
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 SH-7, SH-8, SH-10 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(scripts/test/sonar_test.sh, scripts/test/cost_test.sh, scripts/test/test_layers_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 S8-2(셸·Make): 규칙 SH-7, SH-8, SH-10, 예상 파일 9 개, 지킬 테스트 `scripts/test/sonar_test.sh`, `scripts/test/cost_test.sh`, `scripts/test/test_layers_test.sh`, 위험 중간, 우선순위 3. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 모양만 바꾸고 동작은 그대로 둔다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
