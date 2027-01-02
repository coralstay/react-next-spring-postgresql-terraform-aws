---
id: TASK-99
title: '[리팩토링] S7-2 셸·Make — [ ] → [[ ]] 라이브러리 scripts/_*.sh'
status: In Progress
assignee: []
created_date: '2026-12-28T06:44:00Z'
updated_date: '2027-01-02T08:31:00Z'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S7-2.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- SH-14: 806 줄(40 파일이 `[ … ]` 를 쓴다 — 한 줄에 여럿이어도 1 · `[[ … ]]` 는 26 줄 · 그중 `sh -c`·ssh·원격 명령 문자열 안으로 보이는 47 줄은 POSIX `sh`(CI 의 dash)라 `[[` 로 못 바꾼다 · 명령 인자로 쓰는 `test …` 는 세지 않는다)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 `[ … ]` → `[[ … ]]`: 라이브러리 `scripts/_*.sh` (6 파일, 120 줄)
- [x] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 SH-14 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [x] #3 지킬 테스트(scripts/test/vm_test.sh, scripts/test/k8s_test.sh, scripts/test/sonar_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 S7-2(셸·Make): 규칙 SH-14, 예상 파일 6 개, 지킬 테스트 `scripts/test/vm_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/sonar_test.sh`, 위험 중간, 우선순위 3. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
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
격차 다시 잼(2027-01-02, 5924918): SH-14 805 줄 · 35 파일, 범위(scripts/_*.sh) 6 파일 120 줄 — 카드 값과 같다.
커밋: c1c7c03 (1/1) 6 파일 [ … ] → [[ … ]], repo_test BRACKETS_DONE 을 git pathspec 으로 바꿔 scripts/_*.sh 를 더함·TASK-99#1·#2, 지킬 테스트에 TASK-99#3 표식, 격차 문서 SH-14·S7-2 행. e066db5 (1/1+) 리뷰 반영.
다시 잼: SH-14 700 줄 · 31 파일 · [[ 193(113 줄 바꿈, 라이브러리에 남은 7 줄은 VM 으로 보내는 원격 문자열·heredoc 이라 POSIX [ 로 둠, 늘어난 8 줄은 TASK-99 검사·표본). 추적 *.sh 의 160 자 넘는 줄 253 → 252, 새로 넘은 줄 0.
원격 문자열: 줄 끝이 \ 인 3 곳과 vm_check_overlays 는 문자열을 지역 변수 cmd 로 빼 '# POSIX sh' 표식을 달았다(보내는 글은 같다). heredoc 본문은 표식을 달지 않고, 검사(single_brackets)가 heredoc 본문을 넘긴다. 대신 t99_remote 가 heredoc 본문·vm_ssh·sh -c·cmd= 에 [[ 가 없는지 본다(되돌려 실패 확인).
동작: 바꾼 시험의 오른쪽 값은 따옴표가 있거나 glob 없는 글자. -lt·-gt 양쪽은 정규식으로 숫자를 본 값·wc·${#…}·date·budgets.txt(-n 확인 뒤) — 값이 비거나 숫자가 아닐 때만 [ 와 갈린다(설정이 잘못됐을 때뿐).
make test(VM) all tests passed — 커밋 훅(VM make test)이 c1c7c03·e066db5 마다 녹색(rc 0). 맥 repo 259·conventions 150·vm 144·k8s 105·platform 107·test_layers 124 모두 0 failed, deploy 167/1(맥 shellcheck 0.12 의 SH-22 — TASK-106 몫), sonar 73/19(맥에 flock 등이 없어 rc 127 — 바꾸기 전과 같고 VM 은 녹색).
독립 리뷰 서브에이전트 지적 반영: 높음 2(VM 으로 보내는 heredoc 두 줄이 [[ 로 바뀜 → 되돌림, heredoc 본문의 표식이 보내는 글을 바꿈 → 뺌) · 중간 3(격차 수 틀림 → 다시 잼, 표식으로 160 자 넘는 줄이 길어짐 → 표식 줄이고 cmd 로 뺌, 맥 분기 k3s 정지를 도는 테스트 없음 → k8s_test t99_mac_stop) · 낮음 2(표식 없는 원격 [ 줄 → _vm.sh:320 에 표식, 536 의 printf 줄은 160 자를 넘게 돼 그대로 둠 · 검사가 약함 → t99_remote) 모두 반영.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
라이브러리 scripts/_*.sh 의 bash 시험 113 줄을 [[ … ]] 로 바꿨다(SH-14, S7-2). VM 으로 보내는 원격 문자열·heredoc 7 줄은 POSIX [ 로 두고, 문자열은 '# POSIX sh' 표식(heredoc 본문은 표식 없이 검사가 넘김)을 달았다. repo_test 가 끝낸 경로에 [ 가 다시 생기지 않고 원격 문자열에 [[ 가 들어가지 않게 지키며, 맥 분기 k3s 정지 테스트를 더했다. make test(VM) 녹색, 독립 리뷰 반영.
<!-- SECTION:FINAL_SUMMARY:END -->
