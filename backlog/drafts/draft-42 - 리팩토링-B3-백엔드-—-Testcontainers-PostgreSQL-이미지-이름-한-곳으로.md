---
id: DRAFT-42
title: '[리팩토링] B3 백엔드 — Testcontainers PostgreSQL 이미지 이름 한 곳으로'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 백엔드 절의 후보 단위 B3.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- TC-1: 5 곳(모두 `DockerImageName` 생성자이고 운영 판과 같은 `postgres:18-alpine` 이지만, 그 글자를 5 파일이 따로 적는다 — 상수 하나가 아니다)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 PostgreSQL 이미지 이름을 `TestcontainersConfiguration` 의 상수 하나로 모으고 JPA 테스트 3 개와 슬라이스 설정 `BoardJpaSliceConfiguration` 이 그것을 쓴다
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 TC-1 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(backend/src/test/java/com/example/board/admin/AdminRepositoryJpaTest.java, backend/src/test/java/com/example/board/attachment/AttachmentRepositoryJpaTest.java, backend/src/test/java/com/example/board/user/AccountRepositoriesJpaTest.java, backend/src/test/java/com/example/board/post/PostRepositoryJpaTest.java, backend/src/test/java/com/example/board/category/CategoryRepositoryJpaTest.java, backend/src/test/java/com/example/board/comment/CommentRepositoryJpaTest.java, backend/src/test/java/com/example/board/support/IntegrationTestSupportTest.java)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 B3(백엔드): 규칙 TC-1, 예상 파일 5 개, 지킬 테스트 `backend/src/test/java/com/example/board/admin/AdminRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/attachment/AttachmentRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/user/AccountRepositoriesJpaTest.java`, `backend/src/test/java/com/example/board/post/PostRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/category/CategoryRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/comment/CommentRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/support/IntegrationTestSupportTest.java`, 위험 낮음, 우선순위 1. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 모양만 바꾸고 동작은 그대로 둔다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
