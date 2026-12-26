---
id: TASK-84
title: '[품질] 관례 문서 (1/4 셸·Make) — docs/conventions.md 셸·Make 절'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-25T03:03:00Z'
updated_date: '2026-12-26T05:46:00Z'
labels:
  - quality
dependencies: []
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 왜
유저(2026-12-25): 사용 기술의 공식 관례를 문서로 모으고(1단계) → 지금 코드와의 격차를 재고(2단계) → 영역별로 리팩토링(3단계)한다. 유저는 enclave-ssh-queue 승인 창에서 카드·코드(P4Merge)를 보며 AC 단위로 push 를 승인하려 한다(2026-12-25 결정). push 훅(pre_push_check)은 task/<ID> 카드가 Done 일 때만 push 를 허용하므로, 원래 TASK-82·TASK-83 을 영역별 카드 4개씩으로 나눠 카드 하나 = push 승인 하나가 되게 했다(유저 승인 2026-12-25).

이 카드는 1단계(관례 문서)의 1/4: 셸·Make. 영역: scripts/·deploy/ 의 Bash 스크립트 43개, Makefile.
도구 후보: shellcheck, bash -n.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 scripts/test/conventions_test.sh 가 make test 에서 돌고, 규칙 행의 빈 칸·없는 링크를 실패로 잡는다(뒤집기 확인 포함)
- [ ] #2 docs/conventions.md 에 셸·Make 절이 있고, 빌드·설정 파일에서 뽑은 이 영역 기술마다 소절이 있는지 테스트가 확인한다
- [ ] #3 셸·Make 절의 모든 규칙에 공식 출처 링크·확인 날짜·문서 버전과 검사 방법(도구 이름 또는 '사람 판단')이 있다
- [ ] #4 셸·Make 절에서 저장소 결정과 부딪히는 관례가 목록으로 있고 각각 실제 있는 결정·문서를 가리킨다(없으면 '없음'으로 적는다)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 make test(VM) all tests passed 기록이 노트에 있다
- [ ] #2 독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저(2026-12-25): 사용 기술의 공식 관례를 문서로 모으고(1단계) → 지금 코드와의 격차를 재고(2단계) → 영역별로 리팩토링(3단계)한다. 유저는 enclave-ssh-queue 승인 창에서 카드·코드(P4Merge)를 보며 AC 단위로 push 를 승인하려 한다(2026-12-25 결정). push 훅(pre_push_check)은 task/<ID> 카드가 Done 일 때만 push 를 허용하므로, 원래 TASK-82·TASK-83 을 영역별 카드 4개씩으로 나눠 카드 하나 = push 승인 하나가 되게 했다(유저 승인 2026-12-25).
### Objective
관례의 뜻·갈래·볼 출처는 doc-5(관례 범위 정의)를 따른다. 영역: scripts/·deploy/ 의 Bash 스크립트 43개, Makefile. 대상 기술: Bash(GNU Bash 레퍼런스, Google Shell Style Guide 같은 널리 쓰는 공식·준공식 가이드), shellcheck 규칙, GNU make 매뉴얼. 저장소에 코드 모양 기준 문서가 없고, 이미 정한 것은 backlog/decisions(1~11)·source-header 주석 규칙(TASK-68·78)·docs/test-boundaries.md 다.
### Assessment
공식 출처만 근거로, 이 저장소가 실제로 쓰는 것에 대한 규칙만 담는다. 규칙마다 기계 검사 가능 여부를 적어 두면 격차 측정 카드가 바로 명령이 된다. 저장소 결정과 부딪히면 저장소 결정 우선.
### Plan
1. 검사부터: scripts/test/conventions_test.sh 를 새로 만들어 make test 에 넣는다 — docs/conventions.md 의 절 목록·규칙 행의 칸(출처 URL·확인 날짜/버전·검사 방법)·'저장소 결정 우선' 링크가 실제 파일을 가리키는지 본다. 영역 목록은 빌드·설정 파일에서 뽑는다.
2. docs/conventions.md 뼈대(source-header 머리, 영역 절, 규칙 표 형식)를 만든다.
3. 기술마다 공식 출처를 웹에서 확인해 이름 짓기·구조·오류 처리·테스트 모양·포맷 규칙을 모으고 확인 날짜·버전을 적는다.
4. make test(VM) 녹색, 독립 리뷰 서브에이전트(출처·규칙 정확성) 반영.
범위 밖: 코드 변경, 새 도구 도입, 다른 영역.
<!-- SECTION:PLAN:END -->
