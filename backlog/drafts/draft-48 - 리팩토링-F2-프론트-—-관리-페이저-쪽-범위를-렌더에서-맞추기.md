---
id: DRAFT-48
title: '[리팩토링] F2 프론트 — 관리 페이저 쪽 범위를 렌더에서 맞추기'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 프론트 절의 후보 단위 F2.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- RE-6: 1 곳(화면 코드 Effect 17 개(12 파일)를 모두 읽었다 — `pager.tsx:41` 만 렌더에서 아는 '쪽 범위 밖' 을 Effect 에서 부모 `onChange(last)` 로 알린다. 나머지 16 개는 URL 바꾸기·정리, 캐시 세기, 업로드 끊기, 포커스, `fetchMe`·`sessionStorage`, `console` 기록, 타이머·`pagehide`·`beforeunload`·문서 클릭처럼 바깥 시스템과 맞추는 것이다. `react-hooks/set-state-in-effect` 위반 0)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 관리 페이저의 '쪽 범위 밖' 을 Effect 대신 렌더에서 맞춘다 — 쪽 상태(`useState`)를 가진 탭 셋이 렌더 중 `if (outOfRange) setPage(last)`(prop 이 바뀔 때 상태 맞추기)로 고치거나 페이저가 자른 쪽을 그린다
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 RE-6 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(frontend/src/app/admin/admin.test.tsx, frontend/src/app/admin/admin-edges.test.tsx, frontend/src/components/a11y-axe.test.tsx)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 F2(프론트): 규칙 RE-6, 예상 파일 4 개, 지킬 테스트 `frontend/src/app/admin/admin.test.tsx`, `frontend/src/app/admin/admin-edges.test.tsx`, `frontend/src/components/a11y-axe.test.tsx`, 위험 중간, 우선순위 2. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
F2: 처리·재조회로 결과가 줄어 지금 쪽이 범위 밖이 되면 마지막 쪽으로 옮기는 동작(TASK-33#3·#4, FE-33)과, `keepPreviousData` 로 이전 쪽 데이터를 보이는 동안은 옮기지 않는 조건을 그대로 지켜야 한다 — 탭의 쪽 값은 URL 이 아니라 `useState`(`actions-tab`·`posts-tab`·`users-tab`)라, 렌더 중에 맞추면 쿼리 키가 같은 렌더에서 따라가는지, 빈 목록(0건)에서 첫 쪽으로 가는지 테스트로 본다. 페이저 props 를 바꾸면 페이저를 직접 그리는 `a11y-axe.test.tsx` 가 먼저 깨진다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
