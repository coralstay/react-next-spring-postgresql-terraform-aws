---
id: TASK-94
title: '[리팩토링] S3 셸·Make — 결정: 셸 파일 모양(env bash·100줄·하이픈 이름)'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-28T06:44:00Z'
updated_date: '2026-12-31T10:54:00Z'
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
priority: high
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S3.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- SH-1: 44 파일(모두 `#!/usr/bin/env bash` — 맥 `/bin/bash` 3.2 를 피하려는 것)
- SH-2: 28 파일(100줄 넘음, 가장 긴 것 `scripts/test/vm_test.sh` 1847줄 · 테스트 아닌 것 `scripts/_vm.sh` 807줄)
- SH-4: 18 파일(하이픈 이름, 예: `scripts/dev-stack.sh`)
- SH-24: 3527 줄(80 자 넘음, 44 파일 모두 · 그중 주석 920 줄)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 S3 의 선택지를 Why·How·Verify·Limit 비교표로 유저에게 보여 주고, 유저가 고른 것을 backlog 결정 문서로 남긴다
- [x] #2 결정에 따라 docs/conventions.md 의 '저장소 결정과 부딪히는 관례' 행이나 docs/refactor-gap.md 의 후보 단위를 고치고, conventions_test 가 그 형식을 확인한다
- [x] #3 결정이 코드를 바꾸기로 하면 그 리팩토링은 이 카드에서 하지 않고 한 PR 크기 단위로 새 draft 를 연다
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
단위 S3(셸·Make): 규칙 SH-1, SH-2, SH-4, SH-24, 예상 파일 2 개, 지킬 테스트 `scripts/test/conventions_test.sh`, 위험 낮음, 우선순위 1. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
결정 카드라 코드를 바꾸지 않는다 — 유저 선택이 먼저다.
### Plan
1. 시작할 때 격차를 다시 잰다.
2. 선택지 비교표(Why·How·Verify·Limit)와 추천을 보여 주고 유저 답을 받는다.
3. 결정 문서와 관례·격차 문서를 고치고 검사를 더한다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 결정에 따른 코드 변경.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 진행 기록 (2026-12-31)
- 다시 잰 격차(88f50e4 직전): SH-1 44 파일 모두 env bash, SH-2 28 파일(테스트 12·그 밖 16), SH-4 18 파일, SH-24 80자 3799 줄(주석 974)·120자 코드 1008·주석 156·160자 255 줄(코드 218·주석 37, 29 파일). Python 글자 수로 쟀다.
- AC#1: Why·How·Verify·Limit 비교표를 보여 드렸고, 유저가 넷 모두 추천안을 골랐다 — SH-1 env bash 유지, SH-2 예외(새 실행 스크립트만 100줄 넘으면 다른 언어 검토), SH-4 하이픈 유지, SH-24 160자 상한. backlog 결정 문서 decision-12(accepted)로 남겼다.
- (1/2) 88f50e4: decision-12, conventions.md 셸 부딪힘 표에 SH-1·SH-2·SH-4·SH-24 행·"결정 문서 없이" 목록에서 제거, refactor-gap.md SH-1·2·4 격차 없음(결정)·SH-24 는 160자 기준·M-7 을 160 으로·S3 행 제거·S10-1~4 추가, conventions_test TASK-94#2 검사·역방향 사본, 망가뜨린 사본 표본을 S3/SH-4 → S4/SH-12 로.
- AC#3: 코드를 바꾸는 몫(160자 넘는 줄 나누기)은 이 카드에서 하지 않고 draft 4 장으로 열었다 — DRAFT-24(S10-1, bd3d047)·DRAFT-25(S10-2, 84d0f4b)·DRAFT-26(S10-3, 64473d2)·DRAFT-27(S10-4, 512e63b), 각각 단독 커밋. S10-4 는 S10-1~3 뒤(승격 때 --dep 로 건다).
- 첫 검사 실패 셋을 고쳤다: 관례 문서 변수 이름(DOC), 규칙 표의 '| SH-1 |' 행과 SH-2 가 SH-24 에 맞는 문제(부딪힘 표 구역만 본다), 반복문 마지막 '… && {…}' 의 1 이 함수 값이 된 것(return 0).

## 독립 리뷰
독립 리뷰 서브에이전트 지적 반영 — 고쳐야 함 3, 고치면 좋음 6.
- 반영(고쳐야 함): (1) 160자 상한을 정한 커밋이 conventions_test 에 165자 줄을 더했다 → 줄 이음으로 나눠 255 줄 그대로. (2) SH-24 격차 행 검사가 후보 'S10-1, S10-2, S10-3, S10-4' 를 그대로 요구해 S10 단위가 끝날 때마다 깨진다 → 남은 S10 부분 목록이나 '격차 없음(저장소 결정 decision-12 …) | 없음' 을 받는다. 단위 예상 파일 수에 격차 문서를 세고, S10-2 가 10 을 넘지 않게 scripts/vm.sh 를 S10-1 로 옮겼다(S10-1 셸 9·24 줄, S10-2 셸 9·18 줄). (3) SH-4 유지 이유 "Make 타깃 이름과 맞춘다"가 사실과 달랐다(18 중 5 파일만 같다, dev-stack 타깃 없음) → "부르는 이름을 바꾸는 비용을 피한다(5 파일은 Make 타깃과 같다)", 예를 deploy-backend.sh 로, 4~15 곳 → 4~14 파일.
- 반영(고치면 좋음): (4) "결정 문서 없이" 목록 검사가 'SH-n(' 꼴만 잡았다 → \bSH-n\b, 괄호 없는 되살림 역방향 사본 추가. (5) S10-1·S10-2 지킬 테스트에 test_layers_test(contract.sh·test-layer.sh)·deploy_test(deploy-*.sh) 추가. (8) SH-24 행에 다시 잰 날을, conventions.md·refactor-gap.md 머리 task 에 TASK-94 를. (6)(7)(9) draft 손질(DRAFT-27 AC 합치기·경로·URL 예외 판정 방식, S10-1~3 에 S10-4 맥락, 띄어쓰기)은 draft 마다 단독 커밋으로.
- 확인됨: 다시 잰 수치가 decision-12 와 같다, t94·t88 역방향 사본마다 노리던 오류가 난다, 다른 문서에 남은 단위 S3 언급 없음.

## make test(VM)
make test(VM) all tests passed — pre-commit 훅이 88f50e4 와 draft 커밋 4 개 때 VM(board-rocky9.8)에서 make test 를 돌려 rc=0. 맥 단독: conventions 144 passed, repo 246 passed.

- (2/2) 621ab83 과 draft 손질 커밋 4 개(1f529bf·57c82de·ef8fb2a·559aa54)도 pre-commit 훅 make test(VM) rc=0. draft 손질: S10-1 에 scripts/vm.sh(9 파일·24 줄)·S10-2 는 scripts/[d-t]*.sh(9 파일·18 줄), 예상 파일 수에 격차 문서, 지킬 테스트 보강, 후보 칸에서 단위를 빼는 AC, S10-4 의 경로·URL 예외 판정·역방향 사본, 설명에 S10-4 맥락.

- (2/2+) 6bfac4d: Done 전 훅이 요구한 AC#1·#3 테스트 표식 — conventions_test TASK-94#1(decision-12 모양·네 규칙·유저 선택), TASK-94#3(S10-1~4 draft·카드가 decision-12 를 가리킨다). 이 커밋도 pre-commit 훅 make test(VM) rc=0.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
단위 S3(셸 파일 모양)을 결정했다. 유저가 Why·How·Verify·Limit 비교표에서 넷 모두 추천안을 골라 decision-12(accepted)로 남겼다: SH-1 #!/usr/bin/env bash 유지(맥 Bash 3.2 회피), SH-2 테스트·라이브러리·기존 스크립트는 100줄 예외(새 실행 스크립트만 다른 언어 검토), SH-4 하이픈 이름 유지(부르는 이름을 바꾸는 비용, 5 파일은 Make 타깃과 같다), SH-24 한 줄 160자 상한(경로·URL 예외). conventions.md 셸 부딪힘 표에 네 행, refactor-gap.md 는 SH-1·2·4 격차 없음(결정)·SH-24 160자 기준 255 줄·S3 행 제거·S10-1~4 추가. conventions_test TASK-94#2 가 이 모양을 보고(역방향 사본 6), S10 단위가 끝날 때마다 남은 부분 목록·격차 없음을 받는다. 코드 변경(160자 넘는 줄 나누기)은 DRAFT-24~27(S10-1~4)로 열었다 — 승격 때 S10-4 를 S10-1~3 에 --dep 로 건다. 확인: make test(VM) rc=0(88f50e4·621ab83·draft 커밋 8). 독립 리뷰: 고쳐야 함 3·고치면 좋음 6 반영. 한계: 160자 상한 검사는 S10-4 전까지 없다.
<!-- SECTION:FINAL_SUMMARY:END -->
