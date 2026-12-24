---
id: TASK-80
title: 플랫폼 개발 VM 접속 키를 enclave-ssh-queue(ai-sign-claude-code)로 전환
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-24T04:09:00Z'
updated_date: '2026-12-24T15:32:00Z'
labels:
  - platform
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
로컬 SSH 에이전트를 Secretive에서 enclave-ssh-queue로 완전 이전하고 Secretive를 제거함. scripts/_vm.sh 및 ~/.ssh/config.d/board-rocky9.8 의 IdentityFile(~/.ssh/enclave_ssh_queue_ai_claude_code.pub)과 IdentityAgent(~/Library/Application Support/enclave-ssh-queue/agent.sock)를 갱신하고 VM authorized_keys에 신규 공개키를 반영 필요.

(2026-12-24 커밋 안 된 옛 DRAFT-26 을 CLI 로 다시 만듦. 그날 진행된 것: VM authorized_keys 에 새 공개키 등록(키만 넣는 cloud-init seed, TASK-74 노트), 유저가 UTM VM 이름을 board-rocky9.8-5.14.0-687.10.1-claude 로 바꿈 — 스크립트 기본값(VM_NAME·VM_HOSTNAME·VM_SSH_AGENT·VM_SSH_PUBKEY)은 아직 옛 값이라 .claude/settings.local.json env 로 임시로 맞추고 있다. README 148~150행의 옛 키 rocky-dev_ed25519 삭제 안내는 틀렸다(ebpf VM 이 그 키를 쓴다) — 같이 고친다.)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 scripts/_vm.sh 의 VM_SSH_PUBKEY·VM_SSH_AGENT 기본값과 키 확인 안내가 enclave-ssh-queue(ai-sign-claude-code)를 가리킨다(vm_test.sh 가 확인)
- [x] #2 임시 env 없이 make vm-status 가 VM 에 접속한다(VM 이름은 유저가 고른 방식)
- [x] #3 README 의 Secretive 서술이 enclave-ssh-queue 로 바뀌고, rocky-dev_ed25519 삭제 안내가 고쳐진다(ebpf VM 이 그 키를 씀)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 make vm-status 출력과 make test(VM) 녹색 요약을 노트에 첨부
- [x] #2 독립 리뷰 서브에이전트 지적 반영
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
2026-12-24 유저가 Secretive 를 지우고 SSH agent 를 enclave-ssh-queue 로 옮겼다. 유저가 승격 승인.
### Objective
scripts/_vm.sh 기본값은 아직 Secretive: VM_SSH_PUBKEY=~/.ssh/secretive_ai_claude_code.pub(56행), VM_SSH_AGENT=Secretive 소켓(58행), 키 확인 안내 문구(148~165행)도 Secretive. README 74·92·99·116~138행도 Secretive 기준이고, 148~150행의 옛 키 ~/.ssh/rocky-dev_ed25519* 삭제 안내는 틀렸다(ebpf VM 이 그 키를 쓴다). VM authorized_keys 에는 새 enclave 공개키가 이미 들어 있다(TASK-74 노트). 유저가 UTM VM 이름을 board-rocky9.8-5.14.0-687.10.1-claude 로 바꿔, 지금은 프로젝트 로컬 Claude 설정의 env 4개(VM_NAME·VM_HOSTNAME·VM_SSH_AGENT·VM_SSH_PUBKEY)로 임시로 맞춘다.
### Assessment
기본값과 안내를 enclave-ssh-queue 로 바꿔 env 없이도 돌게 한다. VM 이름은 착수 전에 유저가 고른다: (가) 스크립트 기본 이름에 -claude 를 붙인다 (나) UTM VM 이름을 원래대로 되돌린다. 고른 쪽만 반영한다.
### Plan
1. 유저에게 VM 이름 (가)/(나) 확인.
2. 검사(vm_test.sh)부터 고친 뒤 _vm.sh 기본값(VM_SSH_PUBKEY·VM_SSH_AGENT, 필요하면 VM_NAME)과 키 확인 안내 문구를 enclave-ssh-queue 로 바꾼다.
3. README 의 Secretive 서술과 rocky-dev 정리 안내(옛 키는 ebpf VM 이 쓰므로 지우지 않는다)를 고친다.
4. 임시 env 없이 make vm-status·make test(VM) 가 되는지 확인(env 삭제는 유저가 한다).

결정(2026-12-24 유저): (나) — UTM VM 이름을 원래(board-rocky9.8-5.14.0-687.10.1)로 되돌린다(유저가 직접). 스크립트 이름 기본값은 그대로, 키·agent 기본값과 안내만 enclave-ssh-queue 로.

결정 변경(2026-12-25 유저): (나) 대신 (가) — UTM VM 이름에 -claude 를 붙인다(쓰는 에이전트 표시). 새 변수 VM_OWNER(기본 claude, 빈 값이면 접미사 없음)로 VM_NAME=<서비스>-rocky<OS>-<커널>-<VM_OWNER>. 게스트 hostname·ssh 별칭은 그대로(접미사 없음 — VM 안 hostname 이 이미 그렇고 신원 확인 기준이다). 유저의 VM 이름 되돌리기는 하지 않는다.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
### DoD #2 독립 리뷰 서브에이전트 지적 반영
리뷰(커밋 e0afbc8, 읽기 전용 서브에이전트): 치명 없음. 빈칸 든 소켓 경로는 실제 코드(설정 쓰기 따옴표·ssh -G 파싱 sub·SSH_AUTH_SOCK 따옴표)에서 맞게 다뤄진다 — 진짜 OpenSSH 10.3p1 ssh -G 로 확인.
1. (고칠 것) 가짜 ssh -G 가 $2 만 읽어 빈칸 경로를 잘랐고, 빈칸 경로를 끝까지 돌리는 테스트가 없었다 → 가짜는 값 전체를 읽게 고치고 t80_agent_path_space(TASK-80#1) 추가: ssh-config 의 IdentityAgent 줄(따옴표)·preflight rc 0·ssh-add SOCK=<빈칸 경로>·진짜 /usr/bin/ssh -G 로 읽기. 역방향: _vm.sh 의 IdentityAgent 따옴표를 빼면 TASK-70#1·TASK-80#1 이 FAIL 함을 확인하고 되돌렸다.
2. (고칠 것, 원래 있던 것) vm_run(vm_test)·mac_run(sonar_test)이 호출자 환경의 VM_NAME·VM_HOSTNAME·VM_SSH_PUBKEY 등을 물려받아, 이 세션(임시 env)에서 약 42개가 실패했다 → env -u VM_NAME -u VM_HOSTNAME -u VM_SSH_HOST -u VM_SSH_PUBKEY -u VM_SSH_OLD_KEY. 맥에서 세션 env 를 그대로 둔 채 vm_test 142 passed, 0 failed(전에는 42 FAIL).
3. (작은 것) TASK-80#1 검사 범위가 _vm.sh·vm.sh·Makefile 뿐 → git ls-files 'scripts/*.sh' 'deploy/*' Makefile(scripts/test 제외)로 넓혔다. heredoc 안 주석은 생성 파일을 보는 t70_ssh_block 에 'secretive|maxgoedjen 없음'을 더했다.
4. (작은 것) TASK-80#3 이 옛 삭제 안내가 같이 돌아와도 통과할 수 있었다 → '옛 이름에서 옮기기' 문단(**지우지 않는다** 앞까지)에 rocky-dev_ed25519 가 없음을 본다. 역방향: 정리 목록에 다시 넣으면 FAIL 확인 후 되돌림.
5. (작은 것) 안내가 VM_SSH_AGENT=<소켓> 을 따옴표 없이 보여 빈칸 경로를 그대로 붙이면 깨진다 → 안내·오류에 따옴표, README 에 '빈칸이 있으면 따옴표'.
6. (작은 것) 서명 거부 안내의 '맥 잠금 화면'은 Secretive 동작이었고 enclave-ssh-queue 에서는 확인 안 됨 → 안내는 '승인 창에서 거절·시간 초과', 테스트는 '잠금' 대신 '승인'. 참고(이 변경 밖): enclave-ssh-queue 가 사람 승인을 기다리는 동안 BatchMode ssh 는 ConnectTimeout 과 무관하게 기다린다 — 유저가 본 '행'(Plan-Approved 서명 대기)과 같은 꼴.
7. (겉모양) 가짜 agent 목록의 키 이름을 ai-sign-claude-code@enclave-ssh-queue 로.
8. (카드) 제목·AC #1 의 키 이름을 ai-sign-claude-code 로 고쳤다. 맥에 남은 ~/.ssh/secretive_*.pub 4개는 스크립트가 읽지 않는다 — 지우는 것은 유저 몫(README 에는 Secretive 경로를 두지 않는다는 TASK-80#3 때문에 적지 않음).

### AC #2 임시 env 없이 make vm-status
결정이 (나)→(가)로 바뀌었다(2026-12-25 유저): UTM 이름에 -claude 를 붙이는 쪽. VM_OWNER(기본 claude)를 더해 VM_NAME=board-rocky9.8-5.14.0-687.10.1-claude, hostname·ssh 별칭은 그대로(TASK-80#2 검사). 기본값만으로 네 임시 값(VM_NAME·VM_HOSTNAME·VM_SSH_AGENT·VM_SSH_PUBKEY)과 같아졌다.
'env -u VM_NAME -u VM_HOSTNAME -u VM_SSH_AGENT -u VM_SSH_PUBKEY make vm-start' 뒤 같은 env 로 make vm-status:
```
./scripts/vm.sh status
VM 'board-rocky9.8-5.14.0-687.10.1-claude': started (설정 5120 MiB, CPU 4)
  IP: 192.168.64.15 (게스트 hostname board-rocky9-8-5-14-0-687-10-1)
  VM 메모리: 전체 4649 MiB, 사용 가능 4174 MiB
  게스트: Rocky 9.8 · 커널 5.14.0-687.10.1.el9_8.0.1.aarch64 (이름: Rocky 9.8 · 커널 5.14.0-687.10.1)
==> 맥 브라우저: http://board.local (/etc/hosts: board.local → 192.168.64.15)
  맥 여유 메모리: 1618 MiB
```
처음 표식 35(# ---- 35)를 이름 줄에 달았다가 source-header TASK-68#4(표식은 파일 순서대로 1..k)에 걸려, 번호 노트 대신 그 줄 위 짧은 주석으로 바꿨다.

### DoD #1 make vm-status·make test(VM)
make test(VM) all tests passed — 2026-12-25, 임시 env 를 뺀 채(env -u 넷), 323초. repo 243·source-header 20·deploy 156·tools 42·k8s 103·vm 146·platform 107·cost 68·sonar 92·test-layers 91 passed, 0 failed, backend BUILD SUCCESSFUL, frontend Test Files 62 passed, '==> all tests passed'. vm-status 출력은 위 AC #2.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
개발 VM 접속 키·agent 기본값과 모든 안내를 Secretive 에서 enclave-ssh-queue 로 옮겼다(VM_SSH_PUBKEY=~/.ssh/enclave_ssh_queue_ai_claude_code.pub, VM_SSH_AGENT=~/Library/Application Support/enclave-ssh-queue/agent.sock — 빈칸 경로라 설정·안내에 따옴표). 유저 결정(2026-12-25)대로 UTM VM 이름 끝에 VM_OWNER(기본 claude)를 붙여 board-rocky9.8-5.14.0-687.10.1-claude 가 기본이 됐고, 게스트 hostname·ssh 별칭은 그대로(신원 확인 기준). 이제 임시 env 없이 기본값만으로 접속된다. README 의 Secretive 서술과 '옛 rocky-dev_ed25519 삭제' 안내(ebpf VM 이 쓴다)를 고쳤다. 독립 리뷰(e0afbc8) 지적 8개 반영 — 빈칸 경로를 끝까지 돌리는 테스트, 테스트가 호출자 VM_* env 를 끊음(맥 42 FAIL → 0) 등. 확인: env -u 로 make vm-status 접속, make test(VM) all tests passed(323초). 남은 것: 프로젝트 로컬 Claude 설정의 env 4개는 이제 기본값과 같아 지워도 된다(유저 몫). 맥의 ~/.ssh/secretive_*.pub 4개는 쓰지 않는다(지우기는 유저 몫). VM_OWNER 변경(25d0cf3)은 리뷰 뒤에 더한 작은 변경이라 리뷰 대상이 아니었다.
<!-- SECTION:FINAL_SUMMARY:END -->
