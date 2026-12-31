---
id: TASK-95
title: '[리팩토링] S4 셸·Make — 결정: 셸 구조 예외(함수 설명·main·readonly)'
status: In Progress
assignee: []
created_date: '2026-12-28T06:44:00Z'
updated_date: '2026-12-31T17:29:00Z'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S4.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- SH-6: 443 함수(여러 줄 함수인데 바로 위 주석도 `# ---- N` 표식도 없다, 28 파일 · 전체 함수 794개)
- SH-7: 20 파일(첫 함수와 마지막 함수 사이에 실행 코드가 끼어 있다 — 어림 검사 · 실행 8 · 라이브러리 2 · 테스트 10)
- SH-8: 36 파일(함수가 있는데 `main "$@"` 가 없다 — 실행 18 · 라이브러리 6 · 테스트 12, `main` 을 쓰는 파일 0개)
- SH-9: 16 곳(함수 안에서 대문자 이름에 값을 넣는 문장, 15 변수 6 파일 — `PROC_LAST` 같은 바뀌는 전역과, 테스트가 스크립트에 넘길 환경 변수(`AWS_REGION` 등)를 정하는 것이 섞인 어림 값 · 함수 이름은 격차 없음 — 잰 값 2 는 `deploy_test.sh` 히어독 안 파이썬 메서드)
- SH-10: 39 파일(맨 위 대문자 상수가 있는데 `readonly` 가 하나도 없다 — 실행 21 · 라이브러리 6 · 테스트 12)
- SH-16: 5 곳(`Makefile` 의 `LOCAL_ENV`·`DEV_HOST_ENV` 가 스크립트 출력을 `eval` — 2, 테스트 안 `eval` — 3)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 S4 의 선택지를 Why·How·Verify·Limit 비교표로 유저에게 보여 주고, 유저가 고른 것을 backlog 결정 문서로 남긴다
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
단위 S4(셸·Make): 규칙 SH-6, SH-7, SH-8, SH-9, SH-10, SH-16, 예상 파일 2 개, 지킬 테스트 `scripts/test/conventions_test.sh`, 위험 낮음, 우선순위 1. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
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
격차 다시 잼(2027-01-01, d2712a2): SH-6 462/851(테스트 397·실행 33·라이브러리 32), SH-7 20, SH-8 36, SH-9 16(진짜 5 곳 4 이름), SH-10 39, SH-16 5.
유저가 Why·How·Verify·Limit 비교표에서 넷 모두 추천안을 골랐다: SH-6 실행·라이브러리만, SH-7·8·10 실행 스크립트만, SH-9 예외, SH-16 예외 → decision-13.
커밋: 78646d2 (1/2) 결정·관례·격차 문서·s4_decision 검사, 34f735f·7555ae0·ce46373·53d09bb DRAFT-28~31(S8-3·S11-1~3), 06b50f9 (2/2) draft 검사, 3171058 (2/2+) 리뷰 반영, 2a42e16·ea63072·0b88c84 draft 손질.
make test(VM) all tests passed — 커밋 훅(VM make test)이 78646d2·06b50f9·3171058 마다 녹색(rc 0). 맥 conventions_test 150 passed, shellcheck 녹색.
독립 리뷰 서브에이전트 지적 반영: 꼭 고칠 것 3(역방향 사본 글의 eval 이 M-5 수를 바꿈 → 낱말 바꿈, SH-16 테스트 eval 3 줄·4 번과 허용 범위, SH-6 851(여러 줄 614)·설명 없는 테스트 함수 397) 모두 반영. 고치면 좋은 것: 잰 커밋 적기, S11-1 지킬 테스트 tools_test, t95_bites 첫 칸 검사·사본 3 개 더함, SH-9 설명, DEV_HOST_ENV 안전망(t36_host_env), DRAFT-30 조사·DRAFT-31 AC 순서 반영. 반영 안 함: TASK-104·105 카드 수·decision-13 참조 손질(다른 카드라 범위 밖 — 유저에게 후속으로 알림), S6 표본 기준 바꾸기(그때 옮김).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
S4 결정 카드. 유저 선택으로 decision-13(셸 구조): 함수 설명은 실행 스크립트·라이브러리만(테스트 예외), 함수 위치·main·readonly 는 실행 스크립트만, 대문자 전역·eval 은 예외. 관례 문서 부딪힘 표·격차 문서(결정 범위로 다시 잰 SH-6 65·SH-7 8·SH-8 18·SH-10 21, SH-9·SH-16 격차 없음, S4 행 지움, S8-3·S11-1~3 더함)를 고치고 conventions_test(s4_decision·역방향 사본 11)가 지킨다. 코드 변경 몫은 DRAFT-28~31 로 열었다. 후속: TASK-104·105 설명의 격차 수를 결정 범위로 고칠지 유저 판단.
<!-- SECTION:FINAL_SUMMARY:END -->
