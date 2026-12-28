---
id: DRAFT-67
title: '[리팩토링] I11 인프라 — 결정: variables.tf·outputs.tf 블록 순서'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 인프라 절의 후보 단위 I11.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- TF-3: 36 파일(파일 이름 12 — `terraform` 블록이 `terraform.tf` 가 아니라 `versions.tf` 에 있다, 루트 3·자식 모듈 9. `git ls-files 'infra/*.tf'` 에서 관례 이름이 아닌 14 개 중 나머지 둘(`infra/platform` 의 `budgets.tf`·`snapshots.tf`)은 관례가 허용하는 논리 묶음 파일이다. 블록 순서 24 — `variables.tf`·`outputs.tf` 24 개가 모두 알파벳 순이 아니라 쓰임새 묶음 순이다)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 I11 의 선택지를 Why·How·Verify·Limit 비교표로 유저에게 보여 주고, 유저가 고른 것을 backlog 결정 문서로 남긴다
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
단위 I11(인프라): 규칙 TF-3, 예상 파일 2 개, 지킬 테스트 `scripts/test/conventions_test.sh`, 위험 낮음, 우선순위 3. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
결정 카드라 코드를 바꾸지 않는다 — 유저 선택이 먼저다.
### Plan
1. 시작할 때 격차를 다시 잰다.
2. 선택지 비교표(Why·How·Verify·Limit)와 추천을 보여 주고 유저 답을 받는다.
3. 결정 문서와 관례·격차 문서를 고치고 검사를 더한다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 결정에 따른 코드 변경.
<!-- SECTION:PLAN:END -->
