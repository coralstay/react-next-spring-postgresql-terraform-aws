---
id: DRAFT-41
title: '[리팩토링] B2-2 백엔드 — 나머지 설정 키를 @ConfigurationProperties 로'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 백엔드 절의 후보 단위 B2-2.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- SB-3: 7 곳(자기 설정 키 `app.*` 를 `@Value` 로 하나씩 받는다, 7 파일 · `@ConfigurationProperties` 타입은 이미 8 개 — `server.error.path` 는 Boot 키라 뺐고, `ProductionMode`·`ProductionSafetyCheck` 의 `Environment.getProperty("app.…")` 는 바인딩 전 단계(빈 팩토리 후처리·기동 검사)라 뺐다)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 나머지 자기 키(`app.admin.email`·`app.public-base-url`·`app.request.max-body-size`·`app.db.lock-timeout`)를 같은 방식으로
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 SB-3 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(backend/src/test/java/com/example/board/auth/AdminBootstrapTest.java, backend/src/test/java/com/example/board/common/RequestBodyLimitTest.java, backend/src/test/java/com/example/board/auth/oauth/OAuth2LoginTest.java, backend/src/test/java/com/example/board/common/MigrationJobTest.java)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 B2-2(백엔드): 규칙 SB-3, 예상 파일 6 개, 지킬 테스트 `backend/src/test/java/com/example/board/auth/AdminBootstrapTest.java`, `backend/src/test/java/com/example/board/common/RequestBodyLimitTest.java`, `backend/src/test/java/com/example/board/auth/oauth/OAuth2LoginTest.java`, `backend/src/test/java/com/example/board/common/MigrationJobTest.java`, 위험 중간, 우선순위 2. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 모양만 바꾸고 동작은 그대로 둔다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
