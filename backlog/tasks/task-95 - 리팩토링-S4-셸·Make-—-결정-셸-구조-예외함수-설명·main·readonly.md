---
id: TASK-95
title: '[리팩토링] S4 셸·Make — 결정: 셸 구조 예외(함수 설명·main·readonly)'
status: In Progress
assignee: []
created_date: '2026-12-28T06:44:00Z'
updated_date: '2026-12-31T16:51:00Z'
labels:
  - quality
  - refactor
dependencies: []
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S4.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- SH-6: 443 함수(여러 줄 함수인데 바로 위 주석도 `# ---- N` 표식도 없다, 28 파일 · 전체 함수 794개)
- SH-7: 20 파일(첫 함수와 마지막 함수 사이에 실행 코드가 끼어 있다 — 어림 검사 · 실행 8 · 라이브러리 2 · 테스트 10)
- SH-8: 36 파일(함수가 있는데 `main "$@"` 가 없다 — 실행 18 · 라이브러리 6 · 테스트 12, `main` 을 쓰는 파일 0개)
- SH-9: 16 곳(함수 안에서 대문자 이름에 값을 넣는 문장, 15 변수 6 파일 — `PROC_LAST` 같은 바뀌는 전역과, 테스트가 스크립트에 넘길 환경 변수(`AWS_REGION` 등)를 정하는 것이 섞인 어림 값 · 함수 이름은 격차 없음 — 잰 값 2 는 `deploy_test.sh` 히어독 안 파이썬 메서드)
- SH-10: 39 파일(맨 위 대문자 상수가 있는데 `readonly` 가 하나도 없다 — 실행 21 · 라이브러리 6 · 테스트 12)
- SH-16: 5 곳(`Makefile` 의 `LOCAL_ENV`·`DEV_HOST_ENV` 가 스크립트 출력을 `eval` — 2, 테스트 안 `eval` — 3)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 S4 의 선택지를 Why·How·Verify·Limit 비교표로 유저에게 보여 주고, 유저가 고른 것을 backlog 결정 문서로 남긴다
- [ ] #2 결정에 따라 docs/conventions.md 의 '저장소 결정과 부딪히는 관례' 행이나 docs/refactor-gap.md 의 후보 단위를 고치고, conventions_test 가 그 형식을 확인한다
- [ ] #3 결정이 코드를 바꾸기로 하면 그 리팩토링은 이 카드에서 하지 않고 한 PR 크기 단위로 새 draft 를 연다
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
단위 S4(셸·Make): 규칙 SH-6, SH-7, SH-8, SH-9, SH-10, SH-16, 예상 파일 2 개, 지킬 테스트 `scripts/test/conventions_test.sh`, 위험 낮음, 우선순위 1. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
결정 카드라 코드를 바꾸지 않는다 — 유저 선택이 먼저다.
### Plan
1. 시작할 때 격차를 다시 잰다.
2. 선택지 비교표(Why·How·Verify·Limit)와 추천을 보여 주고 유저 답을 받는다.
3. 결정 문서와 관례·격차 문서를 고치고 검사를 더한다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 결정에 따른 코드 변경.
<!-- SECTION:PLAN:END -->
