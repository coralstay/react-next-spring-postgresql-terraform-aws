---
id: TASK-96
title: '[리팩토링] S5 셸·Make — 빈칸 목록 변수를 배열로(SC2086)'
status: In Progress
assignee: []
created_date: '2026-12-28T06:44:00Z'
updated_date: '2026-12-31T19:08:00Z'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S5.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- SH-12: 10 곳(`# shellcheck disable=SC2086` 로 따옴표 없는 펼침을 일부러 쓴다 — 빈칸으로 이은 목록을 쪼개려고)
- SH-15: 8 곳(빈칸으로 이은 문자열을 `for x in $VAR` 로 쪼갠다, 6 파일: `PASS_VARS`·`SHARE_OVERLAYS`·`VM_OVERLAY_DIRS` 등)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 빈칸으로 이은 목록(`PASS_VARS`·`SHARE_OVERLAYS`·`MUT_CORE` 등)을 배열로 바꾸고 SC2086 지시문을 걷는다 — ssh 로 넘기는 명령 문자열은 `vm_q` 로 따옴표 친다
- [x] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 SH-12, SH-15 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [x] #3 지킬 테스트(scripts/test/vm_test.sh, scripts/test/k8s_test.sh, scripts/test/test_layers_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 S5(셸·Make): 규칙 SH-12, SH-15, 예상 파일 7 개, 지킬 테스트 `scripts/test/vm_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/test_layers_test.sh`, 위험 중간, 우선순위 2. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
S5: 배열은 ssh 로 넘길 때 다시 문자열로 펴야 한다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
격차 다시 잼(2027-01-01, 2ad9c8d): SH-12 10 곳, SH-15 8 곳 — 카드 값과 같다.
커밋: a4762f9 (1/2) 목록 8 곳을 배열로·SC2086 지시문 10 곳 걷기·VM 덮기 확인 명령 원소마다 vm_q·vm_test t96_overlay_cmd(TASK-96#1), d8b342a (2/2) repo_test 검사(TASK-96#1·#2)·격차 문서 SH-12·SH-15 격차 없음·S5 행 지움·t88 표본 SH-12/S5 → MK-3/S6, 9a00b70 (2/2+) 리뷰 반영.
다시 잼: SH-12 0, SH-15 0. 추적 *.sh 의 160 자 넘는 줄 수는 전후 같다(256) — 새로 넘은 줄 0.
make test(VM) all tests passed — 커밋 훅(VM make test)이 a4762f9·d8b342a·9a00b70 마다 녹색(rc 0). 맥 repo 249·conventions 150·k8s 104·tools 42·test_layers 118·vm 144 모두 0 failed, shellcheck 녹색.
독립 리뷰 서브에이전트 지적 반영: 꼭 고칠 것 0. 고치면 좋은 것 4 모두 반영 — SH-15 의 FAKE_* 환경 변수 목록 예외를 격차 행·노트에 적음, 워크로드 0·2 개 롤아웃 검사(t96_rollout_each), local-env.sh 키 목록을 명령 치환으로(sed·awk 실패 전파), 이미 160 자 넘던 vm_test check 두 줄을 더 늘리지 않게 나눔(install.sh:70 은 S10-1 몫).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
S5: 빈칸으로 이은 목록 8 곳(PASS_VARS 둘·SHARE_OVERLAYS 둘·VM_OVERLAY_DIRS·MUT_CORE·local-env 키·k8s 워크로드)을 배열과 "${arr[@]}" 로 바꾸고 # shellcheck disable=SC2086 10 곳을 걷었다. VM 에 보내는 덮기 확인 명령은 원소마다 vm_q 로 따옴표 친다. repo_test 가 지시문·for $VAR 재발과 격차 행을 지키고, 동작 검사(원격 명령 sh 실행·워크로드 0·2 개)를 더했다. SH-12·SH-15 격차 없음, 단위 S5 를 격차 문서에서 지웠다.
<!-- SECTION:FINAL_SUMMARY:END -->
