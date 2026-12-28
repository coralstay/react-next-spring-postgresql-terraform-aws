---
id: DRAFT-45
title: '[리팩토링] B6 백엔드 — 결정: Javadoc 요구 범위'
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
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 백엔드 절의 후보 단위 B6.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- JV-10: 207 메서드(main 의 public 메서드(재정의 뺌) 313 중, 72 파일 — 저장소 결정은 멤버 Javadoc 을 남긴다고 했다 · 그중 `get`·`is` 접근자 93 은 규칙이 빼도 된다는 "뻔한 멤버"일 수 있다 · public 생성자 70 중 69 도 없지만 규칙이 따로 말하지 않아 세지 않았다 · 최상위 타입 172/175 는 저장소 결정(YAML 머리·설계 메모, 관례 문서 JV-10 행)이라 세지 않았다)
- BV-1: 1 곳(`AuthController.logout` 의 선택 본문 `@RequestBody(required = false) RefreshRequest` 에 `@Valid` 가 없다 — 달면 빈 토큰을 보낸 로그아웃이 400 이 돼 동작이 바뀐다 · 나머지 18 개는 `@Valid`)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 B6 의 선택지를 Why·How·Verify·Limit 비교표로 유저에게 보여 주고, 유저가 고른 것을 backlog 결정 문서로 남긴다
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
단위 B6(백엔드): 규칙 JV-10, BV-1, 예상 파일 2 개, 지킬 테스트 `scripts/test/conventions_test.sh`, 위험 낮음, 우선순위 1. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
결정 카드라 코드를 바꾸지 않는다 — 유저 선택이 먼저다.
### Plan
1. 시작할 때 격차를 다시 잰다.
2. 선택지 비교표(Why·How·Verify·Limit)와 추천을 보여 주고 유저 답을 받는다.
3. 결정 문서와 관례·격차 문서를 고치고 검사를 더한다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 결정에 따른 코드 변경.
<!-- SECTION:PLAN:END -->
