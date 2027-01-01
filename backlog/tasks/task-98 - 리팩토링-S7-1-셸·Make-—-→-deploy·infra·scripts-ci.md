---
id: TASK-98
title: '[리팩토링] S7-1 셸·Make — [ ] → [[ ]] deploy·infra·scripts/ci'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-28T06:44:00Z'
updated_date: '2027-01-01T18:52:00Z'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S7-1.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- SH-14: 806 줄(40 파일이 `[ … ]` 를 쓴다 — 한 줄에 여럿이어도 1 · `[[ … ]]` 는 26 줄 · 그중 `sh -c`·ssh·원격 명령 문자열 안으로 보이는 47 줄은 POSIX `sh`(CI 의 dash)라 `[[` 로 못 바꾼다 · 명령 인자로 쓰는 `test …` 는 세지 않는다)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 `[ … ]` → `[[ … ]]`: `deploy/`·`infra/`·`scripts/ci/` (6 파일, 42 줄)
- [x] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 SH-14 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [x] #3 지킬 테스트(scripts/test/deploy_test.sh, scripts/test/k8s_test.sh, scripts/test/cost_test.sh, scripts/test/platform_test.sh, scripts/test/vm_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 S7-1(셸·Make): 규칙 SH-14, 예상 파일 6 개, 지킬 테스트 `scripts/test/deploy_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/cost_test.sh`, `scripts/test/platform_test.sh`, `scripts/test/vm_test.sh`, 위험 중간, 우선순위 3. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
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
격차 다시 잼(2027-01-02, 7078f38): SH-14 837 줄 · 40 파일(카드 값 806 뒤 테스트가 늘었다), 범위(deploy/·infra/·scripts/ci/) 6 파일 42 줄 — 카드 값과 같다.
커밋: 8e99db8 (1/1) 6 파일 42 줄 [ … ] → [[ … ]], repo_test TASK-98#1(끝낸 경로 BRACKETS_DONE 에 [ 없음+역방향)·#2(SH-14 후보·단위 표에 S7-1 없음), 지킬 테스트 동작 검사 9 곳에 TASK-98#3 표식, 격차 문서 SH-14·S7-1 행. 40324ab (1/1+) 리뷰 반영.
다시 잼: SH-14 805 줄 · 35 파일 · [[ 75(41 줄 바꿈, profile.d 조각 1 줄은 POSIX sh 라 남김, 늘어난 줄은 TASK-98 검사·표본). 추적 *.sh 의 160 자 넘는 줄 253 그대로, 새로 넘은 줄 0. 동작: 바꾼 시험의 오른쪽 값은 따옴표가 있거나 glob 없는 글자, -lt·-ge 양쪽은 숫자뿐이라 [ 와 같다.
make test(VM) all tests passed — 커밋 훅(VM make test)이 8e99db8·40324ab 마다 녹색(rc 0). 맥 repo 256·conventions 150·k8s 104·platform 107·vm 144·cost 68·tools 42·test_layers 122 모두 0 failed, deploy 167/1(맥 shellcheck 0.12 의 SH-22 — TASK-106 몫, VM 0.11 은 녹색).
독립 리뷰 서브에이전트 지적 반영: 꼭 고칠 것 0. 고치면 좋은 것 2 모두 반영 — /etc/profile.d 로 쓰는 POSIX sh 조각은 [ 로 되돌리고 '# POSIX sh' 표식(검사가 그 줄을 뺀다), 격차 문서 수를 새 검사까지 넣고 다시 잼. 작은 것 반영: 역방향 표본(do·! 뒤), 노트에 is_block·산술 풀이 한계. 안 한 것: cur·HEALTH_TIMEOUT 숫자 가드(값이 늘 숫자라 동작 같음, 노트에 적음).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
deploy/·infra/·scripts/ci/ 의 bash 시험 41 줄을 [[ … ]] 로 바꿨다(SH-14, S7-1). /etc/profile.d 로 쓰는 POSIX sh 조각 1 줄은 [ 로 두고 표식을 달았다. repo_test 가 끝낸 경로에 [ 가 다시 생기지 않게 지키고(다음 S7 단위는 BRACKETS_DONE 에 경로만 더한다), 지킬 테스트의 동작 검사에 표식을 달았다. make test(VM) 녹색, 독립 리뷰 반영.
<!-- SECTION:FINAL_SUMMARY:END -->
