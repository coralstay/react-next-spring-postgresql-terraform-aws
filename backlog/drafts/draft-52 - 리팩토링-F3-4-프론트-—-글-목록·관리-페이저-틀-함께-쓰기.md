---
id: DRAFT-52
title: '[리팩토링] F3-4 프론트 — 글 목록·관리 페이저 틀 함께 쓰기'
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
priority: low
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 프론트 절의 후보 단위 F3-4.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- TW-2: 11 묶음(M-3 이 찾은 15 묶음 — 클래스 넷 이상의 같은 `className` 이 두 파일 이상 — 가운데 모양이 같은 것: 화면 바깥 틀 3 꼴(`page.tsx` 9 개), 오류 화면 3 개의 틀·링크 2, 배너 3 개의 안쪽 틀 1, 관리 탭의 빈 목록 글 1·날짜 칸 1, 네이티브 `<select>` 모양 1(`post-list-view.tsx`·`users-tab.tsx`), 글 목록 페이저가 `admin/pager.tsx` 의 틀을 되풀이하는 2. 뺀 4 묶음은 배치만 같은 `flex …` 조합)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 글 목록 페이저(`post-list-view.tsx`, 링크로 쪽을 옮긴다)와 관리 페이저(`admin/pager.tsx`, `onChange`)의 같은 틀을 함께 쓰는 컴포넌트로 — 쪽 옮기는 방식은 각자 둔다
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 TW-2 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(frontend/src/app/post-list.test.tsx, frontend/src/app/post-list-edges.test.tsx, frontend/src/app/admin/admin.test.tsx, frontend/src/components/a11y-axe.test.tsx)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 F3-4(프론트): 규칙 TW-2, 예상 파일 3 개, 지킬 테스트 `frontend/src/app/post-list.test.tsx`, `frontend/src/app/post-list-edges.test.tsx`, `frontend/src/app/admin/admin.test.tsx`, `frontend/src/components/a11y-axe.test.tsx`, 위험 낮음, 우선순위 3. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 모양만 바꾸고 동작은 그대로 둔다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
