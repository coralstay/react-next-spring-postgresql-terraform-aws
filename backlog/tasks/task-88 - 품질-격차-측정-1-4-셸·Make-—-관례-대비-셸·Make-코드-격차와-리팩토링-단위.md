---
id: TASK-88
title: '[품질] 격차 측정 (1/4 셸·Make) — 관례 대비 셸·Make 코드 격차와 리팩토링 단위'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-25T03:03:00Z'
updated_date: '2026-12-26T10:10:00Z'
labels:
  - quality
dependencies:
  - TASK-84
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 왜
유저(2026-12-25): 사용 기술의 공식 관례를 문서로 모으고(1단계) → 지금 코드와의 격차를 재고(2단계) → 영역별로 리팩토링(3단계)한다. 유저는 enclave-ssh-queue 승인 창에서 카드·코드(P4Merge)를 보며 AC 단위로 push 를 승인하려 한다(2026-12-25 결정). push 훅(pre_push_check)은 task/<ID> 카드가 Done 일 때만 push 를 허용하므로, 원래 TASK-82·TASK-83 을 영역별 카드 4개씩으로 나눠 카드 하나 = push 승인 하나가 되게 했다(유저 승인 2026-12-25).

이 카드는 2단계(격차 측정)의 1/4: 셸·Make. 영역: scripts/·deploy/ 의 Bash 스크립트 43개, Makefile.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 docs/refactor-gap.md 셸·Make 절의 행이 conventions.md 셸·Make 규칙과 1:1이고, 행마다 격차 수(또는 격차 없음)와 다시 돌릴 수 있는 명령 또는 표본 목록이 있다(테스트가 확인)
- [x] #2 셸·Make 리팩토링 후보가 한 PR 크기 단위로 나뉘고 단위마다 예상 파일 수·지킬 테스트·위험·우선순위가 있다
- [x] #3 새 도구 제안이 있으면 Why·How·Verify·Limit 비교가 있고, 저장소에 도구 설정 파일이 추가되지 않았다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 make test(VM) all tests passed 기록이 노트에 있다
- [x] #2 독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저(2026-12-25): 사용 기술의 공식 관례를 문서로 모으고(1단계) → 지금 코드와의 격차를 재고(2단계) → 영역별로 리팩토링(3단계)한다. 유저는 enclave-ssh-queue 승인 창에서 카드·코드(P4Merge)를 보며 AC 단위로 push 를 승인하려 한다(2026-12-25 결정). push 훅(pre_push_check)은 task/<ID> 카드가 Done 일 때만 push 를 허용하므로, 원래 TASK-82·TASK-83 을 영역별 카드 4개씩으로 나눠 카드 하나 = push 승인 하나가 되게 했다(유저 승인 2026-12-25).
### Objective
관례의 뜻·갈래·볼 출처는 doc-5(관례 범위 정의)를 따른다. 영역: scripts/·deploy/ 의 Bash 스크립트 43개, Makefile. 이 영역 관례는 docs/conventions.md 셸·Make 절(앞 카드). 커밋마다 make test(VM, 약 5~10분), push 는 3~5파일 버킷 예산. 쓸 수 있는 도구: shellcheck, bash -n.
### Assessment
규칙마다 '어디서 몇 번 어긋나는지'를 다시 돌릴 수 있는 명령으로 재야 3단계 리팩토링을 한 PR 크기로 나눌 수 있다. 파일을 하나씩 읽지 않고 도구로 영역 전체를 한 번에 재고, 도구가 없는 규칙만 표본(영역마다 3~5파일)을 읽는다. 새 도구는 제안만.
### Plan
1. 검사부터: docs/refactor-gap.md 와 검사(conventions_test.sh 에 추가)를 만든다 — 격차 행이 conventions.md 규칙과 1:1인지, 행마다 격차 수·잰 명령(또는 표본 목록)·후보 단위(예상 파일 수·지킬 테스트·위험·우선순위)가 있는지.
2. 도구로 잴 수 있는 규칙은 저장소를 바꾸지 않고 VM 에서 돌려 센다(설치가 필요한 도구는 임시 실행만, 설정 파일을 남기지 않는다).
3. 사람 판단 규칙은 표본을 읽어 기록한다.
4. 리팩토링 후보 단위와 우선순위, 새 도구 제안(Why·How·Verify·Limit)을 쓴다.
5. make test(VM) 녹색, 독립 리뷰 반영. 리팩토링 카드는 유저 승인 뒤 따로.
범위 밖: 코드 변경, 도구 설정 파일 추가.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## AC 증거
- AC #1: docs/refactor-gap.md '### 격차' 표가 conventions.md 셸·Make 규칙 30개(SH-1~24, MK-1~6)와 같은 ID·같은 순서로 1:1. 행마다 격차 수 또는 '격차 없음' + 백틱 명령·'명령 M-n'(M-1~8 bash 블록)·'표본:'. 수는 잰 커밋 3b4b6a2 의 git worktree 에서 bash 로 모든 명령을 다시 돌려 문서 수와 같음을 확인. 검사: conventions_test.sh gap_lint + 뒤집기(TASK-88#1).
- AC #2: 후보 단위 15개(S1~S6, S7-1~6, S8-1~2, S9), 단위마다 예상 파일 수(1~10)·지킬 테스트(scripts/test/*_test.sh, 있는 파일)·위험·우선순위. 격차 행 후보 칸 ↔ 단위 규칙 칸이 서로 가리키는지 검사(TASK-88#2).
- AC #3: 새 도구 제안 2개(ShellCheck 0.12 고정판, shfmt)를 Why·How·Verify·Limit 표로. 셸 도구 설정 파일(.shellcheckrc·.editorconfig) 추적 0 을 검사(TASK-88#3). 측정은 맥 shellcheck 0.12·shfmt 3.14 를 설정 없이 임시 실행.
## DoD 증거
- make test(VM) all tests passed — 45fc655 트리, rc=0, 1348s: repo 243, source-header 20, deploy 157, tools 42, k8s 103, vm 146, platform 107, cost 68, sonar 92, conventions 44, test-layers 96 passed·0 failed, BUILD SUCCESSFUL, Test Files 62 passed.
- 독립 리뷰 서브에이전트 지적 반영 — 13건(중간 6·낮음 7)을 45fc655 에 반영: SH-23 가짜 격차(히어독·문자열·이은 줄)를 빼 격차 없음으로, MK-5 정규식, SH-9 변수 쪽 격차, SH-7 단위 누락(S4 에 넣음), S7 위험에 sh -c·원격 문자열, gap_lint 가짜 녹색 6가지(0 격차·빈 명령·테스트 아닌 파일·'없음' 건너뛰기·가리키지 않는 M-n 등), 잰 커밋 고정, PIPESTATUS·카드 번호 사실 오류, ShellCheck 0.12 를 S9 로 분리, 지킬 테스트 보강. 리뷰의 SH-7 분포(실행 6·라이브러리 2·테스트 12)는 다시 세 보니 8·2·10 이라 그 값으로 적음.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
셸·Make 관례(conventions.md SH-1~24·MK-1~6) 대비 지금 코드의 격차를 docs/refactor-gap.md 에 쟀다. 규칙 30개 중 16개 격차 없음, 14개 격차(큰 것: SH-14 [ ] 806줄, SH-24 80자 초과 3527줄, SH-6 설명 없는 함수 443, SH-8 main 없는 파일 36). 각 행은 잰 커밋 3b4b6a2 에서 다시 돌릴 수 있는 명령·표본을 가진다. 리팩토링 후보 15단위(파일 10개 이하): 우선순위 1 = S1 shellcheck 범위 넓히기·S2 라이브러리 실행 권한·S3/S4 저장소 결정. 도구 제안: ShellCheck 0.12(S9로 도입 추천), shfmt(지금은 들이지 않음). conventions_test.sh 에 gap_lint 와 뒤집기 25개(합계 44). 검증: make test(VM) rc=0, 독립 리뷰 13건 반영. 한계: 검사기는 형식만 보고 수가 맞는지는 리뷰 몫. 다음: 단위별 리팩토링 카드는 유저 승인 뒤.
<!-- SECTION:FINAL_SUMMARY:END -->
