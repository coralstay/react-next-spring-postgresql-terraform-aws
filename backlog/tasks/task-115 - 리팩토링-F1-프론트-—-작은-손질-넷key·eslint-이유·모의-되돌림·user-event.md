---
id: TASK-115
title: '[리팩토링] F1 프론트 — 작은 손질 넷(key·eslint 이유·모의 되돌림·user-event)'
status: To Do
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
품질 3단계(리팩토링) — docs/refactor-gap.md 프론트 절의 후보 단위 F1.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- RE-5: 1 곳(`components/board/post-editor.tsx:724` `<li key={index}>` — 폼 칸에 없는 필드 오류 목록. 서로 다른 필드가 같은 메시지를 낼 수 있어 메시지는 key 로 못 쓴다)
- ES-2: 2 곳(`@next/next/no-img-element` 를 끄는 줄에 `--` 이유가 없다 — `posts/view/post-detail-view.tsx:118`·`board/post-editor.tsx:669`, 정적 export 라 `next/image` 최적화를 못 쓰는 것이 이유)
- VT-3: 1 곳(`vi.spyOn` 을 쓰는 16 파일 중 되돌리지 않는 3 파일의 6 곳 가운데 전역을 바꾸는 것 — `app/posts/post-prg.test.tsx:214` `window.confirm`. 나머지 5 곳은 테스트마다 새로 만든 `QueryClient`·`AbortController` 에 건다. 설정에 `restoreMocks` 없음. M-4 는 파일에 되돌림이 하나라도 있으면 넘기는데, `step-up.test.tsx:149·169·189`(`window.confirm`)·`admin-edges.test.tsx:251·270`(`console.warn`)은 테스트 끝에서만 되돌려 단언이 실패하면 모의가 다음 테스트로 남는다 — 이 5 곳은 칸에만 적고 F1 의 `afterEach` 정리로 함께 덮는다)
- TL-2: 4 곳(`fireEvent` 14 곳(4 파일) 중 `user-event` 로 바꿀 수 있는 것 — `leave-guard.test.tsx:96·107·123·168` 은 링크 클릭의 반환값을 쓰지 않고 확인 창도 동기 모의다. 나머지 10 곳은 못 바꾼다: 같은 틱 연타·중복 제출(`post-prg`·`signup-session`), 막힌 버튼을 지나는 폼 제출(`step-up`·`post-prg:156`), 이벤트 반환값 확인(`leave-guard:90`))
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 작은 손질 넷: 폼 칸에 없는 필드 오류를 `[필드 키, 메시지]` 쌍으로 모아 key 를 필드 키로(RE-5), 이미지 규칙을 끄는 줄 2 곳에 `-- 정적 export 라 next/image 최적화 없음` 이유(ES-2 — 이 고침은 vitest 가 보지 않으니 M-2 와 `npx eslint --report-unused-disable-directives` 로 확인), 전역 모의(`window.confirm`·`console.warn`)를 `afterEach` 에서 되돌림(VT-3), `leave-guard` 의 반환값 안 쓰는 클릭 4 곳을 `userEvent` 로(TL-2)
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 RE-5, ES-2, VT-3, TL-2 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(frontend/src/app/posts/editor-errors.test.tsx, frontend/src/app/posts/view/post-detail.test.tsx, frontend/src/app/posts/post-prg.test.tsx, frontend/src/app/posts/leave-guard.test.tsx, frontend/src/components/step-up.test.tsx, frontend/src/app/admin/admin-edges.test.tsx)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 F1(프론트): 규칙 RE-5, ES-2, VT-3, TL-2, 예상 파일 6 개, 지킬 테스트 `frontend/src/app/posts/editor-errors.test.tsx`, `frontend/src/app/posts/view/post-detail.test.tsx`, `frontend/src/app/posts/post-prg.test.tsx`, `frontend/src/app/posts/leave-guard.test.tsx`, `frontend/src/components/step-up.test.tsx`, `frontend/src/app/admin/admin-edges.test.tsx`, 위험 낮음, 우선순위 1. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 모양만 바꾸고 동작은 그대로 둔다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
