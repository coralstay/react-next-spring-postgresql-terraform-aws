---
id: TASK-81
title: '[테스트] test_layers_test 카드 노트 검사(t71·t72·t73_card_notes) 간헐 실패(SIGPIPE) 수정'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-24T04:15:00Z'
updated_date: '2026-12-24T13:01:00Z'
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
- [x] #1 t71·t72·t73_card_notes 가 파이프 없이 찾고, VM 에서 test_layers_test.sh 20번 연속 실행이 모두 통과한다
- [x] #2 고친 도우미가 노트에 문자열이 없으면 여전히 실패한다(역방향 사본 검사)
- [x] #3 다른 *_test.sh 에 '큰 출력 | grep -q' + pipefail 위험 꼴이 남아 있지 않다(찾은 목록·판단을 노트에)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 SIGPIPE(141) 재현 출력과 20번 실행 기록을 노트에 첨부
- [x] #2 make test(VM) 녹색 요약을 노트에 첨부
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

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
### DoD #1 SIGPIPE 재현·20번 실행 기록
- 원인 재현(VM, 2026-12-24): task-73 카드로 'awk 노트 | grep -qF "### DoD #1 필드 변이 출력"' 을 pipefail 로 300번 → 실패 2번, PIPESTATUS '141 0'(awk 가 SIGPIPE 로 죽고 grep 은 찾음). 같은 300번을 awk 하나(index)로 → 실패 0. 맥에서는 200번 0 실패(노트 13,885바이트, 타이밍 차).
- 고친 뒤 VM 에서 test_layers_test.sh 20번 연속: 'test-layers: 86 passed, 0 failed | 20회: 통과 20, 실패 0'.

### 한 일
- test_layers_test.sh: t71~t74_card_notes 넷을 card_notes <번호> <문자열> 하나로 합쳤다(찾기는 awk 하나, 문자열은 ENVIRON — awk -v 는 역슬래시를 푼다, 카드가 여럿이면 실패). 검사 이름·표식은 그대로.
- AC #2 역방향: t_card_notes_bites — 노트 위에만 있는 문자열·없는 문자열·없는 카드에서 실패, 노트 안 문자열·역슬래시 문자열은 통과.
- AC #3: 같은 꼴을 shellcheck 0.12 의 SC2337(pipefail 에서 grep -q 경쟁)로 전수 조사 — scripts/test 28곳(cost 1·k8s 9·platform 3·smoke 1·sonar 4·vm 10) + 카드 노트 복사본 4곳(k8s t36·source_header card_notes·vm t69·t70)·vm README 절 1곳·vm user-data tr 1곳·make help 1곳. 모두 grep -q P <<<"$(X)" 로 바꿨다. 입력이 비면 결과가 달라지는 두 곳(! grep -qv, 배열 printf)은 < <(X). 바꾼 뒤 SC2337 0.
  - 판단: sh -c '…' 안은 pipefail 이 넘어가지 않아 안전(그대로 둠). 실제로 터질 수 있던 것은 출력이 4KB 넘게 여러 번 쓰이는 것(카드 노트·README 절·make help·user-data)이고, 나머지(head -n1·make -n 한 줄·작은 파일)는 위험이 낮지만 같은 꼴로 맞췄다.
  - 재발 막기: TASK-81#3 검사가 'awk 절 자르기 | grep -q' 꼴을 scripts/test/*.sh 에서 찾는다(HEAD 의 vm_test.sh 에서 3곳을 잡음 확인). VM 의 shellcheck 는 0.11 이라 SC2337 을 모른다 — 맥 0.12 에서만 SC2337 이 잡힌다.
- 범위 밖(남김): scripts/k8s.sh 148행 'ctr images ls -q | grep -q .'(SKIP_BUILD 일 때 이미지 있는지) 도 SC2337 — 테스트가 아니라 고치지 않았다. 틀리면 이미지를 다시 빌드할 뿐(실패 아님).
- 맥 전후 비교(HEAD 사본 vs 변경): 모든 스위트 결과 같음, 나아진 것만 — vm_test 의 TASK-69#D1·TASK-70#D1(shellcheck 경고 0)이 맥 0.12 에서 FAIL → ok. 맥에서 원래 실패하던 sonar 23·vm 43·source_header 2(TASK-78 Q001)는 그대로(맥 환경).

### DoD #2 make test(VM)
make test(VM) all tests passed — 2026-12-24, 465초. repo 240·source-header 20·deploy 156·tools 42·k8s 103·vm 142·platform 107·cost 68·sonar 92·test-layers 86 passed, 0 failed, '==> all tests passed'.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
test_layers_test 카드 노트 검사의 간헐 실패 원인을 VM 에서 재현했다(pipefail 아래 'awk | grep -qF' 300번 중 2번, PIPESTATUS 141 0 = awk SIGPIPE). t71~t74_card_notes 를 파이프 없는 card_notes <번호> <문자열> 하나로 합치고(ENVIRON 으로 문자열 전달, 역방향 사본 검사 추가), 같은 위험을 shellcheck 0.12 SC2337 로 전수 조사해 scripts/test 의 28곳과 카드 노트 복사본 4곳을 grep -q P <<<"$(X)"(빈 입력이 결과를 바꾸는 두 곳은 < <(X)) 로 바꿨다. 재발 방지 검사 TASK-81#3 추가. 확인: VM 20번 연속 통과(86/86), make test(VM) all tests passed(465초), 맥 전후 비교에서 결과 변화는 나아진 것뿐. 남은 것: scripts/k8s.sh 148행(테스트 아님, 범위 밖)도 SC2337 — 틀리면 이미지를 다시 빌드할 뿐. VM shellcheck 0.11 은 SC2337 을 몰라 맥에서만 잡힌다.
<!-- SECTION:FINAL_SUMMARY:END -->
