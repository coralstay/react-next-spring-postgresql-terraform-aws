---
id: TASK-97
title: '[리팩토링] S6 셸·Make — Makefile 내부 변수 소문자로'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-28T06:44:00Z'
updated_date: '2027-01-01T07:19:00Z'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S6.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- MK-3: 3 변수(명령 줄에서 덮어쓰지 않는 내부 변수가 대문자: `LOCAL_ENV`·`DEV_HOST_ENV`·`TF_OUTPUTS`)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 `Makefile` 내부 변수 `LOCAL_ENV`·`DEV_HOST_ENV`·`TF_OUTPUTS` 를 소문자로 바꾼다(S4 의 `eval` 결정 뒤)
- [x] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 MK-3 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [x] #3 지킬 테스트(scripts/test/k8s_test.sh, scripts/test/repo_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 make test(VM) all tests passed 기록이 노트에 있다
- [x] #2 독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저(2026-12-28) "모두 진행": refactor-gap.md 의 후보 단위를 모두 카드로 연다. 유저는 enclave 승인 창에서 카드·코드를 보며 push 를 승인한다.
### Objective
단위 S6(셸·Make): 규칙 MK-3, 예상 파일 2 개, 지킬 테스트 `scripts/test/k8s_test.sh`, `scripts/test/repo_test.sh`, 위험 낮음, 우선순위 3. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 모양만 바꾸고 동작은 그대로 둔다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
격차 다시 잼(2027-01-01, 1f8f1d7): MK-3 3 변수 — 카드 값과 같다.
커밋: 8286f64 (1/1) Makefile 내부 변수 LOCAL_ENV·DEV_HOST_ENV·TF_OUTPUTS → local_env·dev_host_env·tf_outputs, 주석·관례 문서 SH-16 행 이름 맞춤, repo_test TASK-97#1(대문자 내부 변수 없음+역방향)·#2(MK-3 격차 없음·S6 행 없음)·#3(make -n 명령 같음·정의 안 된 변수 없음), 격차 문서 MK-3 격차 없음·S6 행 지움·SH-24 255→253, conventions_test t88·t95 표본 식을 행 이름 대신 꼴(격차가 수인 첫 행·셸 절 첫 단위 행)로 찾게 바꿈 — 단위가 끝나도 다시 옮기지 않는다. 829ec57 (1/1+) 리뷰 반영.
다시 잼: MK-3 0. make -n 출력(타깃 10 개)이 바꾸기 전과 글자까지 같다. 추적 *.sh 의 160 자 넘는 줄 255 → 253(표본 식을 변수로 묶어), 새로 넘은 줄 0.
make test(VM) all tests passed — 커밋 훅(VM make test)이 8286f64·829ec57 마다 녹색(rc 0). 맥 repo 253·conventions 150·k8s 104·tools 42·test_layers 120 모두 0 failed, shellcheck 녹색.
독립 리뷰 서브에이전트 지적 반영: 꼭 고칠 것 0. 고치면 좋은 것 2 모두 반영 — 대문자 검사 정규식을 FOO=x·BAR =·::=·!= 까지 넓힘(역방향 표본 더함), make -n 을 바꾼 변수를 펼치는 타깃 9 개 모두로 넓힘. 작은 것 반영: LC_ALL=C, 규칙 칸 기대 조각 좁힘, SC2016 지시문 자리, P_GAP_* 한계 주석, SH-24 문장. 안 한 것: 이미 160 자 넘던 줄 셋 줄이기(S10 몫).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Makefile 안에서만 쓰는 변수 셋을 소문자로 바꿨다(MK-3 격차 3 → 0, make -n 출력 같음). repo_test 가 대문자 내부 변수·정의 안 된 변수·격차 행을 지키고, conventions_test 의 격차 문서 표본 검사는 행 이름 대신 꼴로 행을 찾게 바꿔 다음 단위가 끝나도 손볼 일이 없다. make test(VM) 녹색, 독립 리뷰 반영.
<!-- SECTION:FINAL_SUMMARY:END -->
