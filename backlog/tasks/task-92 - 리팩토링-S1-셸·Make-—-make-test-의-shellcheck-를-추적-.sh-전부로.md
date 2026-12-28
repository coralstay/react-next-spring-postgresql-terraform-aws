---
id: TASK-92
title: '[리팩토링] S1 셸·Make — make test 의 shellcheck 를 추적 *.sh 전부로'
status: In Progress
assignee: []
created_date: '2026-12-28T06:31:00Z'
updated_date: '2026-12-28T09:08:00Z'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S1.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- SH-17: 5 파일(make test 의 shellcheck 가 돌지 않는다: `deploy/rocky/*.sh` 2 · `scripts/ci/*.sh` 1 · `infra/platform/modules/k3s_node/files/*.sh` 2 — `deploy_test.sh` 의 glob 이 `scripts/*.sh deploy/*.sh scripts/test/*.sh` 뿐)
- SH-22: 1 곳(`scripts/k8s.sh:148` — ShellCheck 0.12 에서만 잡힌다)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 make test 의 shellcheck 를 추적 `*.sh` 전부로 넓히고(`git ls-files` 로 — 새로 들어오는 5 파일은 0.12 경고 0), `k8s.sh:148` 의 SC2337 을 `<<<` 로 고친다
- [x] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 SH-17, SH-22 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [x] #3 지킬 테스트(scripts/test/deploy_test.sh, scripts/test/k8s_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 S1(셸·Make): 규칙 SH-17, SH-22, 예상 파일 2 개, 지킬 테스트 `scripts/test/deploy_test.sh`, `scripts/test/k8s_test.sh`, 위험 낮음, 우선순위 1. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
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
## 진행 기록 (2026-12-28)
- (1/3) aeee510: deploy_test.sh 의 shellcheck 대상을 glob 에서 git ls-files '*.sh' 로(44 파일, 새로 도는 5 파일 모두 경고 0), scripts/k8s.sh import_image 의 SC2337 을 `grep -q . <<<"$(…)"` 로. refactor-gap.md SH-17 격차 없음·SH-22 는 0.12 의 tools_test SC2115 7 곳만 남음(S9), S1 단위 행 삭제. conventions_test 의 S1 행 망가뜨린 사본 5개를 S2 행으로.
  - 첫 커밋 시도는 VM 의 ShellCheck 0.11 이 새 검사 줄의 SC2016(info)을 잡아 막혔다 → disable 주석(이유 포함)을 달아 다시 커밋.
- (2/3) 9e90cf9: 독립 리뷰 반영.
- 맥(ShellCheck 0.12)에서는 tools_test.sh SC2115 7 곳이 실패로 보인다 — VM·CI 고정판 0.11 에서는 녹색, 0.12 올리기는 S9(TASK-106).

## make test(VM)
make test(VM) all tests passed — pre-commit 훅이 aeee510·9e90cf9 커밋 때 VM(board-rocky9.8)에서 make test 를 돌려 rc=0. deploy_test 단독 VM 실행 163 passed, conventions 142 passed, k8s 103 passed.

## 독립 리뷰
독립 리뷰 서브에이전트 지적 반영 — 고쳐야 함 0, 고치면 좋음 2, 사소 3.
- 반영: (1) refactor-gap.md 도구 제안의 낡은 문구(k8s.sh:148 아직 있음, S9 경고 8 곳) → TASK-92 가 고침, 7 곳. (2) SH-17 잰 명령이 격차 없음인데도 늘 5 를 내던 것 → deploy_test 가 git ls-files 로 대상을 뽑는지 보는 명령. (3) add 하지 않은 새 *.sh 를 못 보고 git rm 없이 지운 파일에서 실패 → --others --exclude-standard, 없는 파일은 건너뜀. (4) 개수 비교 검사가 옛 glob 정규식에 묶임 → git 저장소 안·목록이 비지 않음·deploy/rocky/install.sh 포함으로.
- 반영 안 함: k8s.sh 에서 ctr 이 출력 뒤 0 아닌 값으로 끝나면 예전엔 다시 import, 이제는 건너뜀 — `ctr images ls -q` 에서는 일어나기 어렵고 오히려 맞는 동작이라 그대로 둔다.

- (3/3+) AC#2·#3 테스트 표식: deploy_test TASK-92#2(격차 행·k8s.sh 파이프 0, VM GNU grep 의 UTF-8 .* 불일치로 LC_ALL=C), k8s_test 의 SKIP_BUILD 검사 둘에 TASK-92#3. 이 커밋도 pre-commit 훅 make test(VM) rc=0.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
S1 단위: make test 의 shellcheck 를 추적·새 *.sh 전부(git ls-files, 44 파일)로 넓혀 deploy/rocky·scripts/ci·infra user-data 조각 5 개가 새로 검사된다(경고 0). scripts/k8s.sh:148 의 pipefail 경합(SC2337)을 here-string 으로 고쳤다. refactor-gap.md 의 SH-17 은 격차 없음, SH-22 는 ShellCheck 0.12 에서만 나는 tools_test SC2115 7 곳만 남아 S9(TASK-106) 몫. 지킬 테스트 deploy_test·k8s_test 와 make test(VM) 녹색, 독립 리뷰 반영.
<!-- SECTION:FINAL_SUMMARY:END -->
