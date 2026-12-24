---
id: TASK-79
title: scripts/test/cost_test.sh 131행 중괄호 미표기(CFG· unbound variable) 수정
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-24T03:44:00Z'
updated_date: '2026-12-24T13:29:00Z'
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
- [ ] #1 UTF-8 로케일 Bash 5 에서 cost_test.sh 가 unbound variable 없이 통과한다(131행은 ${CFG}·${USAGE}·${USAGE_MAIN})
- [ ] #2 scripts/ 셸 파일에 '$이름' 바로 뒤 가운데점(·) 꼴이 남아 있지 않음을 검사가 확인한다(역방향 사본으로 검사가 잡는지도 확인)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 고치기 전 실패 재현 출력을 노트에 첨부
- [ ] #2 make test(VM) 녹색 요약을 노트에 첨부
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
