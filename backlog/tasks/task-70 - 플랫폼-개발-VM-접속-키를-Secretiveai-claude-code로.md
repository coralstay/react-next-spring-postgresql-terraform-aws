---
id: TASK-70
title: '[플랫폼] 개발 VM 접속 키를 Secretive(ai-claude-code)로'
status: In Progress
assignee: []
created_date: '2026-11-29T01:36:00Z'
updated_date: '2026-11-29T11:49:00Z'
labels:
  - vm
  - platform
  - ssh
  - security
dependencies: []
documentation:
  - /Users/flynn_macpro/.claude/plans/silly-questing-puffin.md
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 배경
TASK-69 는 VM 접속 키를 "파일 키 + 암호 필수(B2) + 맥 키체인(UseKeychain)"으로 만들었다. 그런데 이 맥의 ssh-agent 는 Secretive 라 파일 키를 받지 않는다(ssh-add → agent refused). 그래서 키체인에 암호가 남지 않거나 꺼내지지 않고, 스크립트의 BatchMode ssh 가 수시로 Permission denied 로 실패한다. 2026-11-29 진단: 서버는 키를 받아들였고(Server accepts key) 실패는 맥 쪽 서명. 로그인 키체인은 no-timeout 인데 SSH 암호 항목이 없었다. 이 때문에 make test·커밋 훅·TASK-36 실행 확인이 11/18·11/21·11/26·11/29 에 반복해서 멈췄다.

## 결정 (유저, 2026-11-29)
VM 접속을 이미 agent 에 있는 Secretive 키 ai-claude-code(Secure Enclave, 암호·Touch ID 없음, 공개키 ~/.ssh/secretive_ai_claude_code.pub)로 바꾼다. 파일 개인키·암호·키체인 의존을 없앤다.

## 설계
- scripts/_vm.sh 이름 블록에 VM_SSH_PUBKEY(기본 ~/.ssh/secretive_ai_claude_code.pub). VM_SSH_KEY(파일 개인키) 제거.
- vm_write_ssh_config: IdentityFile <공개키> + IdentitiesOnly yes + IdentityAgent <$SSH_AUTH_SOCK 또는 VM_SSH_AGENT>. UseKeychain·AddKeysToAgent 제거. HostKeyAlias·accept-new 유지.
- vm_check_agent_key: 공개키 파일 없음·agent(ssh-add -l)에 지문 없음 → 이유·해결 출력하고 실패. vm_ssh_fail_hint 도 이 기준으로.
- vm-create: seed ssh_authorized_keys 에 이 공개키, vm_make_key·vm_check_existing_key 제거.
- 기존 VM 이전: make vm-authorize(맥 터미널 대화형 ssh 로 새 공개키를 authorized_keys 에 더하고 BatchMode 확인, --drop-old 는 확인 뒤에만 옛 파일 키 줄 제거). 옛 파일 키 삭제는 README 안내, 유저가 직접.
- ai-antigravity 키는 범위 밖(VM_SSH_PUBKEY 로 바꿔 쓸 수 있다고만 README).

## 비즈니스 규칙
- B1 (AC #2) 키를 확인하지 못하면 VM 명령을 돌리지 않는다(fail-closed)
- B2 (AC #3) VM 접속용 파일 개인키를 만들지 않는다
- B3 (AC #4) 옛 키 제거는 새 키 BatchMode 성공 확인 뒤에만

## 계획 문서
~/.claude/plans/silly-questing-puffin.md
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 생성 ssh 블록이 Secretive 공개키(IdentityFile <pub>)·IdentitiesOnly·IdentityAgent 를 쓰고, UseKeychain·AddKeysToAgent·파일 개인키 참조가 없다
- [x] #2 공개키 파일이 없거나 agent 에 그 지문이 없으면 VM 명령(프록시·start·status·ssh) 전에 이유·해결을 출력하고 실패한다
- [x] #3 make vm-create 가 그 공개키를 seed 에 넣어 VM 을 만들고, 파일 개인키를 만들지 않는다
- [x] #4 make vm-authorize 가 기존 VM 에 새 공개키를 넣고 BatchMode 접속을 확인한다. --drop-old 는 확인 성공 뒤에만 옛 키 줄을 지운다
- [x] #5 README(이름 표·키 절·옛 파일 키 정리 안내)와 TASK-69 #5 관련 테스트를 새 규칙으로 바꾼다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 scripts/test/vm_test.sh 의 <ID>#1~#5·#B1~#B3 테스트 통과, shellcheck 0
- [x] #2 실 VM 에서 ssh -o BatchMode=yes board-rocky9.8 hostname 이 키체인 없이 성공한 출력을 노트에 첨부
- [x] #3 make test(VM) 녹색 요약을 노트에 첨부
- [x] #4 독립 리뷰 서브에이전트 지적 반영
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저가 VM 접속을 Secretive ai-claude-code 키로 바꾸기로 했다(2026-11-29).

### Objective
파일 키+암호+키체인 방식이 Secretive agent 와 맞지 않아 BatchMode ssh 가 반복해서 실패한다(설명 참고).

### Assessment
개인키를 Secure Enclave 에 두면 파일 키·암호·키체인 의존이 모두 사라진다. 기존 VM 에는 한 번만 대화형으로 새 공개키를 넣는다.

### Plan
1. vm_test.sh 에 AC 테스트 먼저(가짜 ssh-add -l·ssh)
2. _vm.sh 이름 블록·ssh 블록·vm_check_agent_key·vm_create 정리
3. vm.sh authorize + Makefile vm-authorize
4. README
5. 유저가 make vm-authorize 1회 → 실 VM BatchMode 확인 → make test → 독립 리뷰 → Done
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-29 다리 조치(카드 착수 전, 유저 지시 "그냥 클로드가 해"): 유저가 VM authorized_keys 에 ~/.ssh/secretive_ai_claude_code.pub 를 더했고, Claude 가 ~/.ssh/config.d/board-rocky9.8 의 IdentityFile 을 그 공개키로 임시 교체(백업 board-rocky9.8.bak-task70). BatchMode ssh hostname 성공 — 커밋 훅 make test 를 살리기 위한 임시 상태이고, 정식 생성은 이 카드의 vm_write_ssh_config 가 한다.

### 검증 (2026-11-29~30)
- 구현 7411265, 리뷰 반영 7ffa2b3 — 둘 다 커밋 훅 make test(VM) all tests passed.
- [D1] 맥 vm 114/0 · repo 236/0 · k8s 84/0 · deploy 155/0 · tools 42/0 · platform 107/0 · source-header 22/0, shellcheck -x 0.
- [D2] 실 VM: 재생성된 ~/.ssh/config.d/board-rocky9.8 = IdentityFile "~/.ssh/secretive_ai_claude_code.pub" · IdentitiesOnly yes · IdentityAgent "<Secretive 소켓>"(UseKeychain·AddKeysToAgent 없음). `env -u SSH_AUTH_SOCK ssh -o BatchMode=yes board-rocky9.8 hostname` → board-rocky9-8-5-14-0-687-10-1 (키체인 없이 성공). make vm-authorize: 새 키가 이미 있어 옛 키 없이 건너뜀 → BatchMode 확인. make vm-authorize DROP_OLD=1(유저 실행) 뒤 VM authorized_keys 에 옛 파일 키(SHA256:ljJZ…) 없음, Secretive 키(SHA256:ve62…)만 남음(수동 추가 때 생긴 중복 1줄은 무해해 그대로).
- [D4] 독립 리뷰 서브에이전트 지적 반영: 심각 0 · 중 1(줄바꿈 없는 authorized_keys 에 새 키가 붙던 버그) · 하 6 → 1~5·7 반영(테스트가 VM 쪽 add·drop 스크립트를 실제로 돌림, Permission denied 일 때만 옛 키로, ssh -G 로 설정 일치 확인, README $HOME, 경로 따옴표). 6(bash 3.2 의 "${tty[@]}")은 이 변경 전부터의 문제라 범위 밖.
- 유저 몫: 맥의 옛 키 파일 ~/.ssh/board-rocky9.8_ed25519* 와 ~/.ssh/config.d/board-rocky9.8.bak-task70 삭제.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
개발 VM 접속을 파일 키+암호+맥 키체인 방식에서 Secretive agent 키 ai-claude-code(Secure Enclave)로 바꿨다. 원인: 이 맥의 ssh-agent 는 Secretive 라 파일 키를 받지 않아(ssh-add 거부) 키 암호가 키체인에 남지 않거나 꺼내지지 않았고, 스크립트의 BatchMode ssh 가 11/18~11/29 동안 반복해서 Permission denied 로 실패해 make test·커밋 훅이 멈췄다. 이제 생성 ssh 블록은 공개키·IdentitiesOnly·IdentityAgent(명시 — 커밋 훅 환경에 SSH_AUTH_SOCK 이 없어도 됨)를 쓰고, 공개키·agent 키·실제 ssh 설정이 기대와 다르면 VM 명령 전에 fail-closed(B1), vm-create 는 파일 개인키를 만들지 않는다(B2), make vm-authorize [DROP_OLD=1] 는 새 키 BatchMode 확인 뒤에만 옛 키를 지운다(B3). 실 VM 에서 키체인 없이 접속, 옛 파일 키는 VM 에서 제거(유저 실행). 남은 일: 맥의 옛 키 파일·.bak-task70 은 유저가 지운다, bash 3.2 의 "${tty[@]}" 는 기존 문제로 남김.
<!-- SECTION:FINAL_SUMMARY:END -->
