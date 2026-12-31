---
id: DRAFT-24
title: '[리팩토링] S10-1 셸·Make — 160자 넘는 줄 나누기(deploy·라이브러리·c*·vm)'
status: Draft
assignee: []
created_date: '2026-12-31T10:16:00Z'
updated_date: '2026-12-31T10:29:00Z'
labels:
  - quality
  - refactor
dependencies: []
references:
  - >-
    backlog/decisions/decision-12 -
    셸-파일-모양-env-bash-·-긴-셸-파일-예외-·-하이픈-이름-·-한-줄-160자-상한.md
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S10-1.
TASK-94(단위 S3) 결정 decision-12(2026-12-31, 유저 선택): 셸 한 줄 상한은 160자(글자 수, 경로·URL 처럼 나눌 수 없는 것은 예외). 넘는 줄은 한 PR 크기 단위 S10-1~S10-4 로 나눠 고친다.

재 둔 격차(TASK-94 가 잰 커밋 기준, 시작할 때 다시 잰다):
- SH-24: `deploy/`·`scripts/_*.sh`·`scripts/c*.sh`·`scripts/vm.sh` 9 파일, 24 줄

160자 상한 검사는 마지막 단위 S10-4 가 S10-1~S10-3 뒤에 repo_test.sh 에 더한다. 단위가 끝날 때마다 격차 행 후보 칸에서 그 단위를 빼고 단위 표에서 그 행을 지운다(TASK-94 conventions_test 의 SH-24 행 검사가 남은 부분 목록을 받는다).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 `deploy/`·`scripts/_*.sh`·`scripts/c*.sh`·`scripts/vm.sh` 9 파일, 24 줄의 160자 넘는 줄을 히어독·줄 이음(\)·배열·변수로 나눈다 — 동작은 그대로 두고 경로·URL 처럼 나눌 수 없는 줄은 노트에 사유를 적는다
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법(명령 M-7)으로 다시 재어 SH-24 격차가 이 단위 몫만큼 줄었고 그 수로 격차 행을 고친다 — 격차 행 후보 칸에서 S10-1 을 빼고 단위 표에서 S10-1 행을 지운다
- [ ] #3 지킬 테스트(scripts/test/deploy_test.sh · scripts/test/k8s_test.sh · scripts/test/vm_test.sh · scripts/test/cost_test.sh · scripts/test/test_layers_test.sh)와 make test(VM)가 녹색이고 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 make test(VM) all tests passed 기록이 노트에 있다
- [ ] #2 독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저(2026-12-31) TASK-94 에서 SH-24 를 '160자 상한'으로 골랐다(decision-12). 유저는 enclave 승인 창에서 카드·코드를 보며 push 를 승인한다.
### Objective
단위 S10-1(셸·Make): 규칙 SH-24, 예상 파일 10 개(셸 파일 + 격차 문서 1), 지킬 테스트 `scripts/test/deploy_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/vm_test.sh`, `scripts/test/cost_test.sh`, `scripts/test/test_layers_test.sh`, 위험 낮음, 우선순위 2. 규칙 본문과 결정은 docs/conventions.md 셸 절 부딪힘 표·decision-12, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 줄을 나누기만 하고 동작은 그대로 둔다. 문자열 안 줄바꿈·따옴표가 바뀌지 않게 나눈 줄마다 출력이 같은지 본다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 나누고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 파일 밖의 긴 줄, 160자 이하 줄의 모양 손질.
<!-- SECTION:PLAN:END -->
