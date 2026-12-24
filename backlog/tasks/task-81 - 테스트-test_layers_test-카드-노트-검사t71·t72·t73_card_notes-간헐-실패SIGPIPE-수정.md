---
id: TASK-81
title: '[테스트] test_layers_test 카드 노트 검사(t71·t72·t73_card_notes) 간헐 실패(SIGPIPE) 수정'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-24T04:15:00Z'
updated_date: '2026-12-24T12:14:00Z'
labels:
  - test
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 왜
make test(커밋 훅)가 가끔 이유 없이 실패한다. 2026-12-24 VM 에서 scripts/test/test_layers_test.sh 를 7번 돌려 TASK-73#D1(필드 변경 변이 출력이 노트에 있다)이 2번 실패했다(나머지 5번 통과, 카드 내용은 그대로). 실패하면 커밋이 거절돼 약 10분 재시도가 든다. 세션 인계 메모의 '간헐 make test 실패 원인 미확인'도 이것일 가능성이 크다.

## 추정 원인
t71_card_notes·t72_card_notes·t73_card_notes 가 awk '/^## Implementation Notes/{f=1} f' 카드 | grep -qF 문자열 형태다. 스크립트는 set -uo pipefail 이라, grep -q 가 앞부분에서 찾고 먼저 끝나면 아직 쓰던 awk 가 SIGPIPE(141)로 죽고 pipefail 이 그 실패를 검사 실패로 센다. 찾는 문자열이 노트 앞쪽일수록(D1) 잘 터진다.

## 할 일(범위)
- 세 도우미의 찾기를 파이프 없이 awk 안에서 끝낸다: awk -v s="$1" '/^## Implementation Notes/{f=1} f&&index($0,s){ok=1} END{exit !ok}' (TASK-74 의 t74_card_notes 가 이미 이 형태).
- 같은 파일·다른 셸 테스트에서 '출력이 큰 명령 | grep -q' + pipefail 패턴이 더 있는지 찾아 같이 고친다(리뷰: first_line 은 작아서 위험 낮음).
- 범위 밖: 테스트 내용·표식 의미는 바꾸지 않는다.

## 받아들임 조건 제안
1. test_layers_test.sh 를 VM 에서 20번 연속 돌려 모두 통과한다(실행 기록을 노트에 남긴다).
2. 고친 도우미가 노트에 문자열이 없을 때는 여전히 실패한다(역방향 사본 검사).
3. 같은 위험 패턴이 다른 *_test.sh 에 남아 있지 않다(찾은 목록·판단을 노트에).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 t71·t72·t73_card_notes 가 파이프 없이 찾고, VM 에서 test_layers_test.sh 20번 연속 실행이 모두 통과한다
- [ ] #2 고친 도우미가 노트에 문자열이 없으면 여전히 실패한다(역방향 사본 검사)
- [ ] #3 다른 *_test.sh 에 '큰 출력 | grep -q' + pipefail 위험 꼴이 남아 있지 않다(찾은 목록·판단을 노트에)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 SIGPIPE(141) 재현 출력과 20번 실행 기록을 노트에 첨부
- [ ] #2 make test(VM) 녹색 요약을 노트에 첨부
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
make test(커밋 훅)가 가끔 이유 없이 실패해 커밋마다 약 10분 재시도가 든다. 유저가 2026-12-24 별도 카드로 승인.
### Objective
2026-12-24 VM 에서 test_layers_test.sh 7번 중 TASK-73#D1 이 2번 실패(카드 내용은 그대로). t71·t72·t73_card_notes 가 awk … | grep -qF 꼴이고 스크립트는 set -uo pipefail 이다.
### Assessment
grep -q 가 먼저 끝나면 awk 가 SIGPIPE(141)로 죽고 pipefail 이 그걸 실패로 센다고 본다. 파이프 없이 awk 안에서 찾는 형태(t74_card_notes 와 같음)로 바꾼다. 테스트 내용·표식 뜻은 바꾸지 않는다.
### Plan
1. 원인 재현: 큰 입력 + grep -q + pipefail 로 141 이 나오는지 확인해 노트에 남긴다.
2. 세 도우미를 awk -v s=… index() END{exit !ok} 형태로 바꾼다.
3. 역방향 사본 검사: 노트에 문자열이 없으면 여전히 실패.
4. 다른 *_test.sh 에서 '큰 출력 | grep -q' + pipefail 꼴을 찾아 목록·판단을 노트에 남기고 위험한 것은 같이 고친다.
5. VM 에서 20번 연속 실행 기록, make test(VM).
<!-- SECTION:PLAN:END -->
