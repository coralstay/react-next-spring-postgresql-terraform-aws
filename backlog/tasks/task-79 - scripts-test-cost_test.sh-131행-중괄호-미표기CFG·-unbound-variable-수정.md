---
id: TASK-79
title: scripts/test/cost_test.sh 131행 중괄호 미표기(CFG· unbound variable) 수정
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-24T03:44:00Z'
updated_date: '2026-12-24T13:59:00Z'
labels:
  - test
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-17 전체 회귀 검증 중 /opt/homebrew/bin/bash ./scripts/test/cost_test.sh 실행 시 131행 'TASK-66#2 $CFG·$USAGE·$USAGE_MAIN 존재'에서 가운데점(·)이 변수명 일부로 해석되어 'CFG·: unbound variable' 오류로 실패함. ${CFG}·${USAGE}·${USAGE_MAIN}로 중괄호 경계를 명시해 Bash 5 + UTF-8 환경에서도 안정 통과하도록 수정 필요. (담당: claude-other, 발견: antigravity)

(2026-12-24 옛 DRAFT-24 를 새 ID 로 다시 만듦 — 옛 ID 가 main 의 다른 DRAFT-24 와 겹쳤다. 내용은 그대로.)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 UTF-8 로케일 Bash 5 에서 cost_test.sh 가 unbound variable 없이 통과한다(131행은 ${CFG}·${USAGE}·${USAGE_MAIN})
- [x] #2 scripts/ 셸 파일에 '$이름' 바로 뒤 가운데점(·) 꼴이 남아 있지 않음을 검사가 확인한다(역방향 사본으로 검사가 잡는지도 확인)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 고치기 전 실패 재현 출력을 노트에 첨부
- [x] #2 make test(VM) 녹색 요약을 노트에 첨부
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
2026-12-17 회귀 검증에서 cost_test.sh 가 'CFG·: unbound variable' 로 실패했다(발견 antigravity). 유저가 2026-12-24 승격 승인.
### Objective
scripts/test/cost_test.sh 131행 check 메시지가 "$CFG·$USAGE·$USAGE_MAIN" 이다. Bash 5 + UTF-8 로케일에서 가운데점(·)이 변수 이름 글자로 읽혀 CFG· 라는 없는 변수가 되고, set -u 가 실패시킨다.
### Assessment
중괄호로 변수 경계를 명시(${CFG}·${USAGE}·${USAGE_MAIN})하는 것이 가장 작은 수정이다. 같은 꼴('$이름' 바로 뒤 가운데점)이 다른 셸 파일에도 있을 수 있어 검사로 막는다.
### Plan
1. 역방향 확인: UTF-8 로케일 Bash 5 에서 지금 131행이 실패함을 재현해 노트에 남긴다.
2. 131행을 ${CFG}·${USAGE}·${USAGE_MAIN} 로 고친다.
3. scripts/ 셸 파일에서 '$이름·' 꼴을 찾는 검사를 테스트에 더하고, 찾은 다른 곳도 같이 고친다.
4. make test(VM) 로 확인.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
### DoD #1 고치기 전 실패 재현
- 맥 Homebrew Bash 5, 2026-12-24: `LC_ALL=C` 는 'cost tests: 68 passed, 0 failed'(rc 0), `LC_ALL=en_US.UTF-8` 은 rc 1 —
  'scripts/test/cost_test.sh: line 131: CFG�: unbound variable' 에서 스크립트가 멈춘다(FAIL 줄도 요약도 없다).
- 최소 재현: `LC_ALL=en_US.UTF-8 bash -c 'set -u; CFG=a; echo "$CFG·x"'` → 'CFG�: unbound variable', `LC_ALL=C` → 'a·x'. VM(Rocky Bash, en_US.UTF-8)은 'a·x' — 맥 로케일이 · 의 첫 바이트를 이름 글자로 본다. 그래서 커밋 훅(VM)에서는 안 보이고 맥에서 직접 돌릴 때만 터졌다.
- 덧: TASK-81 맥 전후 비교에서 cost 가 'FAIL 0' 으로 보인 것은 FAIL 줄을 세는 방식 탓이었다(멈춰서 FAIL 줄이 없었다).

### 한 일
- cost_test.sh 131행을 ${CFG}·${USAGE}·${USAGE_MAIN} 로. 고친 뒤 C·en_US.UTF-8·ko_KR.UTF-8 모두 'cost tests: 68 passed, 0 failed'.
- repo_test.sh: TASK-79#2 — git ls-files '*.sh' 전체에서 '중괄호 없는 변수 바로 뒤 비ASCII 글자'(주석 줄 제외)를 찾는다. 찾은 곳은 131행 하나뿐이었다. 역방향 사본(걸 것·통과할 것) 검사 포함. 검사 사본 글자는 변수로 조립한다(그대로 쓰면 검사가 repo_test.sh 자신을 건다 — 처음에 그렇게 걸렸다). TASK-79#1 — 131행 문구.
- HEAD(고치기 전)에서 TASK-79#1·#2 가 FAIL, 고친 뒤 ok 를 확인했다.

### DoD #2 make test(VM)
make test(VM) all tests passed — 2026-12-24. 1차(239초): repo 243·source-header 20·deploy 156·tools 42·k8s 103·vm 142·platform 107·cost 68·sonar 92 passed, test-layers 90 passed·1 failed(이 노트 전이라 TASK-79#D2 만, 예상). 나머지 test.sh(terraform 부터, 287초): backend BUILD SUCCESSFUL(gradle 캐시), frontend Test Files 62 passed, '==> all tests passed'. 커밋 훅의 make test 가 전체를 다시 돈다.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
cost_test.sh 131행 check 이름의 $CFG·$USAGE· 를 ${CFG}·${USAGE}·${USAGE_MAIN} 로 고쳤다. 맥 Homebrew Bash 5 + UTF-8 로케일은 가운데점(·) 첫 바이트를 변수 이름 글자로 읽어 set -u 에서 'CFG�: unbound variable' 로 스크립트를 멈췄다(VM Bash 는 아니라 커밋 훅에서는 안 보였다). repo_test.sh 에 셸 파일 전체의 '중괄호 없는 변수 바로 뒤 비ASCII' 검사(TASK-79#2, 역방향 사본 포함)를 더했다 — 걸린 곳은 131행 하나였다. 확인: 고치기 전 en_US.UTF-8 rc 1 재현, 고친 뒤 C·en_US·ko_KR 모두 68 passed, make test(VM) all tests passed. 한계: 주석 줄은 검사하지 않는다(펼쳐지지 않음). Makefile 의 $(…) 는 다른 문법이라 대상 아님.
<!-- SECTION:FINAL_SUMMARY:END -->
