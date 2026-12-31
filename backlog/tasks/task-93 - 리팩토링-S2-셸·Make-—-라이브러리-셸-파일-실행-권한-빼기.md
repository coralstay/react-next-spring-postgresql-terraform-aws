---
id: TASK-93
title: '[리팩토링] S2 셸·Make — 라이브러리 셸 파일 실행 권한 빼기'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-28T06:44:00Z'
updated_date: '2026-12-31T07:02:00Z'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S2.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- SH-3: 3 파일(라이브러리 `_hosts.sh`·`_k8s.sh`·`_lib.sh` 에 실행 권한)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 라이브러리 `_hosts.sh`·`_k8s.sh`·`_lib.sh` 의 실행 권한을 빼고(모두 `source` 로만 읽는다 — 직접 실행하는 곳 없음), 라이브러리에 실행 권한이 없는지 보는 검사를 `repo_test.sh` 에 더한다
- [x] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 SH-3 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [x] #3 지킬 테스트(scripts/test/repo_test.sh, scripts/test/k8s_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 S2(셸·Make): 규칙 SH-3, 예상 파일 4 개, 지킬 테스트 `scripts/test/repo_test.sh`, `scripts/test/k8s_test.sh`, 위험 낮음, 우선순위 1. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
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
## 진행 기록 (2026-12-31)
- 시작할 때 다시 잰 SH-3 격차: 3 파일(`_hosts.sh`·`_k8s.sh`·`_lib.sh` 100755) — 카드와 같다.
- (1/2) bfd8404: 세 라이브러리 모드 100755 → 100644(모두 `source` 로만 읽는다). repo_test.sh TASK-93#1(git 모드로 실행 권한 0·역방향 사본)·#2(격차 행). refactor-gap.md SH-3 격차 없음·S2 단위 행 삭제, conventions.md 격차 목록에서 SH-3 제거. conventions_test 의 망가뜨린 사본 표본을 S2/SH-3 → S3/SH-4 로. k8s_test(k8s-up 흐름·사전 검사)·deploy_test(build-backend DRY_RUN)에 TASK-93#3 표식 — source 로 읽는 동작이 그대로임을 보인다.
  - 첫 커밋 시도는 source-header 표식 검사가 막았다(repo_test 노트 4 에 짝 `# ---- 4` 표식 없음) → 표식을 달아 다시 커밋.
- 다시 잰 값: `git ls-files -s 'scripts/_*.sh' | grep -c '^100755'` = 0.

## make test(VM)
make test(VM) all tests passed — pre-commit 훅이 bfd8404 커밋 때 VM(board-rocky9.8)에서 make test 를 돌려 rc=0. 맥 단독: repo 246 passed, conventions 142 passed.

## 독립 리뷰
독립 리뷰 서브에이전트 지적 반영 — 고쳐야 함 0, 고치면 좋음 2.
- 반영: (1) "직접 실행하는 곳이 없다" grep 검사는 `./`·`bash ` 뒤 꼴만 봐서 경로 실행(`scripts/_k8s.sh up`, `"$ROOT/scripts/_hosts.sh"` 등)을 놓쳤다 → 검사를 빼고, source 로 읽는 동작 검사(TASK-93#3)가 지킨다고 repo_test 노트 4 에 적었다. (2) TASK-93#2 의 `git ls-files | grep -c` 는 git 이 실패해도 0 을 내 통과 → 목록을 먼저 받아 비지 않았는지 본다.
- 확인됨(고칠 것 없음): 세 파일을 직접 실행하는 곳 없음(Makefile·.github·테스트의 cp 포함), conventions_test 표본 바꾸기마다 노리던 검사기 오류가 난다.

- (2/2) 5bad2a4: 리뷰 반영·DoD 검사 커밋 때도 pre-commit 훅 make test(VM) rc=0.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
라이브러리 셸 파일 scripts/_hosts.sh·_k8s.sh·_lib.sh 의 실행 권한을 뺐다(100755 → 100644, 관례 SH-3 — 모두 source 로만 읽는다). repo_test.sh 가 git 모드로 scripts/_*.sh 에 실행 권한이 없는지(역방향 사본 포함), 격차 문서 SH-3 행이 다시 잰 값(0 = 격차 없음)과 맞는지 본다. refactor-gap.md 의 SH-3 은 격차 없음·S2 단위 행 삭제, conventions.md 격차 목록에서 SH-3 제거, conventions_test 의 망가뜨린 사본 표본은 S3/SH-4 로 옮겼다. 확인: pre-commit 훅 make test(VM) rc=0(bfd8404·5bad2a4), source 로 읽는 동작 검사(k8s-up 흐름·사전 검사, build-backend DRY_RUN)에 TASK-93#3 표식. 독립 리뷰: 고쳐야 함 0, 고치면 좋음 2 반영(빈틈 많던 직접 실행 grep 검사 제거, #2 검사의 git 실패 통과 막기). 한계: scripts/ 밖 라이브러리는 보지 않는다(지금은 없다).
<!-- SECTION:FINAL_SUMMARY:END -->
