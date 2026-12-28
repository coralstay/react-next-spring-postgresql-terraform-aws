---
id: DRAFT-39
title: '[리팩토링] B1 백엔드 — 선언 메서드 저장소 트랜잭션(readOnly 기본)'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 백엔드 절의 후보 단위 B1.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- JPA-3: 38 메서드(저장소 인터페이스에 선언한 41 개(`@Query` 26 · 파생 15) 중 트랜잭션 설정이 없다, 10 파일 — 읽기 29 · 잠금 조회(`FOR UPDATE`·`FOR SHARE`) 6 · `@Modifying` 쓰기 3 · 잠금·쓰기를 부르는 곳은 모두 `@Transactional`(`MANDATORY` 포함)·`TransactionTemplate` 안이라 지금은 돈다(부르는 곳을 확인했다) — 트랜잭션 밖에서 부르면 쓰기는 `TransactionRequiredException`)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 선언 메서드의 트랜잭션: 선언 메서드가 있는 저장소 10 개에 읽기 기본 `@Transactional(readOnly = true)` 를 걸고, 잠금 조회 6·`@Modifying` 쓰기 3 에는 읽기-쓰기 `@Transactional` 을 메서드에 단다
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 JPA-3 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(backend/src/test/java/com/example/board/admin/AdminRepositoryJpaTest.java, backend/src/test/java/com/example/board/attachment/AttachmentRepositoryJpaTest.java, backend/src/test/java/com/example/board/post/PostRepositoryJpaTest.java, backend/src/test/java/com/example/board/comment/CommentRepositoryJpaTest.java, backend/src/test/java/com/example/board/category/CategoryRepositoryJpaTest.java, backend/src/test/java/com/example/board/user/AccountRepositoriesJpaTest.java, backend/src/test/java/com/example/board/auth/RefreshTest.java, backend/src/test/java/com/example/board/auth/phone/OtpChallengeLifecycleTest.java, backend/src/test/java/com/example/board/auth/LoginSuspensionRaceTest.java, backend/src/test/java/com/example/board/post/PostLikeVisibilityLockTest.java, backend/src/test/java/com/example/board/post/PostConcurrentModificationTest.java, backend/src/test/java/com/example/board/attachment/OrphanAttachmentCleanupRaceTest.java)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 B1(백엔드): 규칙 JPA-3, 예상 파일 10 개, 지킬 테스트 `backend/src/test/java/com/example/board/admin/AdminRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/attachment/AttachmentRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/post/PostRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/comment/CommentRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/category/CategoryRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/user/AccountRepositoriesJpaTest.java`, `backend/src/test/java/com/example/board/auth/RefreshTest.java`, `backend/src/test/java/com/example/board/auth/phone/OtpChallengeLifecycleTest.java`, `backend/src/test/java/com/example/board/auth/LoginSuspensionRaceTest.java`, `backend/src/test/java/com/example/board/post/PostLikeVisibilityLockTest.java`, `backend/src/test/java/com/example/board/post/PostConcurrentModificationTest.java`, `backend/src/test/java/com/example/board/attachment/OrphanAttachmentCleanupRaceTest.java`, 위험 중간, 우선순위 1. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
B1: 인터페이스에 건 `readOnly` 가 물려받은 `save`·`delete` 에도 걸리는지 먼저 확인한다(걸린다면 읽기 메서드마다 단다). 잠금 조회(`findForUpdate…`·`findForShareById`·네이티브 `lockStatusForShare`)가 `readOnly` 를 물려받으면, 트랜잭션 밖에서 불렸을 때 연결이 읽기 전용이 되고 PostgreSQL 은 읽기 전용 트랜잭션의 `SELECT … FOR UPDATE/SHARE` 를 거절한다 — 그래서 잠금 조회에는 읽기-쓰기 `@Transactional` 을 따로 단다(지금은 부르는 곳이 모두 트랜잭션 안이라 안전하다). `readOnly` 트랜잭션은 Hibernate 가 플러시하지 않으니, 읽기 메서드 안에서 엔티티를 바꾸는 곳이 있으면 저장되지 않는다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
