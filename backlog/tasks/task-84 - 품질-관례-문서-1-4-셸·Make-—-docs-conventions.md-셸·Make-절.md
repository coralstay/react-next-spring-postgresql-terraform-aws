---
id: TASK-84
title: '[품질] 관례 문서 (1/4 셸·Make) — docs/conventions.md 셸·Make 절'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-25T03:03:00Z'
updated_date: '2026-12-26T06:53:00Z'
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
- [x] #1 scripts/test/conventions_test.sh 가 make test 에서 돌고, 규칙 행의 빈 칸·없는 링크를 실패로 잡는다(뒤집기 확인 포함)
- [x] #2 docs/conventions.md 에 셸·Make 절이 있고, 빌드·설정 파일에서 뽑은 이 영역 기술마다 소절이 있는지 테스트가 확인한다
- [x] #3 셸·Make 절의 모든 규칙에 공식 출처 링크·확인 날짜·문서 버전과 검사 방법(도구 이름 또는 '사람 판단')이 있다
- [x] #4 셸·Make 절에서 저장소 결정과 부딪히는 관례가 목록으로 있고 각각 실제 있는 결정·문서를 가리킨다(없으면 '없음'으로 적는다)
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

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
### AC #1 conventions_test 가 make test 에서 돈다
scripts/test/conventions_test.sh(새 파일)를 scripts/test.sh 가 '==> conventions' 단계에서 부른다(test-layers 앞). k8s_test 의 가짜 테스트 목록에도 넣었다(TASK-36#6 검사가 test.sh 를 가짜 스크립트들로 돌린다 — 새 테스트 스크립트를 더할 때마다 함께 고쳐야 한다). 검사기는 진짜 문서를 한 군데씩 망가뜨린 사본(임시 docs/ + backlog 심볼릭 링크)으로 뒤집어 본다: 출처 링크 삭제·검사 칸 비움·없는 근거 문서·디렉터리/# 링크·근거 링크 없음·없는 규칙 ID·기술 소절 삭제·등급·확인 판·갈래·출처 주소·검사 칸 꼴·ID 중복·구분선·부딪히는 관례 소절 삭제 — 19개 모두 ok.

### AC #2 셸·Make 절과 기술 소절
기술 목록은 git ls-files 로 뽑는다(*.sh 가 있으면 Bash, Makefile 이 있으면 Makefile). docs/conventions.md '## 셸·Make' 에 '### Bash'(SH-1~24)·'### Makefile'(MK-1~6).

### AC #3 출처·확인 판·검사 방법
Google Shell Style Guide·ShellCheck 위키(준공식)는 웹판을 읽었다. gnu.org 는 2026-12-26 내내 연결 시간 초과(처음 한 번만 200)라 GNU Bash·Make 는 VM 설치본(bash 5.1 man·info Edition 5.1, make 4.3 info Edition 0.75)으로 읽고, 웹판 링크는 info 노드 이름(Node: Phony Targets·Flavors·Errors·Goals·Execution·Using Variables, The Set Builtin)과 같은 html_node 파일 이름으로 달았다 — 처음 받은 The-Set-Builtin·Phony-Targets 는 200 으로 확인. 등급별 출처 주소를 검사기가 허용 목록으로 본다.

### AC #4 저장소 결정과 부딪히는 관례
SH-6(함수 설명은 함수 위) ↔ TASK-68 AC#4(줄 끝 '---- N' 표식 + 파일 끝 번호 노트, scripts/test/source_header_check.py 가 검사). 결정 문서 없이 코드가 다른 곳(SH-1 env bash 셔뱅·SH-2 긴 스크립트·SH-3 라이브러리 실행 권한·SH-4 하이픈 이름·SH-16 eval 구조·MK-3 내부 변수 대문자)은 표에 넣지 않고 격차 측정 TASK-88 몫으로 따로 적었다.

### DoD #2 독립 리뷰 서브에이전트 지적 반영
리뷰(ce57268 대상) 15개: should-fix 11·nit 3·문제없음 1. 반영(7628f86): SH-17 이 Bash 매뉴얼에 없는 SIGPIPE 를 붙였던 것 → set -e 예외 문맥 규칙(SH-21, Bash 매뉴얼)과 SC2337 규칙(SH-22, ShellCheck 위키·VM 0.11 은 못 잡음)으로 나눔. SH-14 과장(경고 0·이유 적기) → SH-17 '모든 스크립트에 돌린다' + SH-18 지시문(위키). SH-5 세기('지금 다시 써야 한다'). MK-4(GNU 16장 SHELL)는 GNU 배포 패키지 관례라 범위 밖으로. 부딪히는 관례 근거를 .source-header.json(결정 없음) → TASK-68 AC#4·검사기로, 근거 없는 '함수 위 한 줄 요약만' 삭제. 빠진 관례 추가: 셔뱅(1.1)·확장자(2.1)·파일 이름(7.4)·Make 내부 변수 소문자(6장)·레시피 줄마다 새 셸(5.3)·기본 목표(9.2)·?=(6.2). 절 이름·eval 세기(피한다). SH-24 검사는 글자 수(python3) — 맥 BSD awk 는 바이트를 센다. 검사기 가짜 녹색(가짜 출처 주소·검사 칸 '-'·없는 규칙 ID·#·디렉터리 링크가 통과) → 허용 주소·검사 칸 꼴·규칙 ID·isfile 검사와 뒤집기 8개. make test 연결은 정확한 줄로 찾는다. 대상 문장에 infra 의 노드 스크립트도 포함.

### DoD #1 make test(VM)
make test(VM) all tests passed — 2026-12-26, 7628f86 트리, 468초. repo 243·source-header 20·deploy 157·tools 42·k8s 103·vm 146·platform 107·cost 68·sonar 92·conventions 19·test-layers 94 passed, 0 failed, 백엔드 BUILD SUCCESSFUL, 프론트 Test Files 통과, '==> all tests passed'.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
docs/conventions.md 를 새로 만들고 첫 영역 '셸·Make' 절을 채웠다: Bash 24개(SH-1~24)·Makefile 6개(MK-1~6) 규칙, 규칙마다 갈래·출처(등급별 허용 주소)·등급(공식=GNU 매뉴얼, 준공식=Google Shell Style Guide·ShellCheck 위키)·확인 날짜와 판·검사 방법. 저장소 결정과 부딪히는 관례 1개(SH-6 ↔ TASK-68 번호 노트)와, 결정 문서 없이 코드가 다른 6곳(격차 측정 TASK-88 몫)을 적었다. scripts/test/conventions_test.sh(make test 연결)가 기술 목록을 저장소에서 뽑아 절·표 형식·출처 주소·검사 칸·근거 링크를 검사하고, 망가뜨린 사본 16개로 가짜 녹색이 아님을 확인한다(19 passed). 독립 리뷰 15개 지적을 반영했다. make test(VM) all tests passed(468초). 남은 한계: gnu.org 가 접속되지 않아 GNU 규칙은 VM 설치 매뉴얼로 읽었다 — 웹판 링크 5개 중 2개만 직접 열어 확인. SH-22(pipefail+grep -q)는 VM 의 ShellCheck 0.11 이 못 잡는다(0.12 로 올리는 제안은 TASK-88). 내용 검증은 사람 판단이라 검사기는 형식만 본다. 다음 영역 카드(TASK-85~87)는 area_techs·SOURCES 허용 목록을 넓힌다.
<!-- SECTION:FINAL_SUMMARY:END -->
