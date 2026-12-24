---
id: DRAFT-26
title: 플랫폼 개발 VM 접속 키를 enclave-ssh-queue(ai-claude-code)로 전환
status: Draft
assignee: []
created_date: '2026-12-24T04:09:00Z'
labels: []
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
로컬 SSH 에이전트를 Secretive에서 enclave-ssh-queue로 완전 이전하고 Secretive를 제거함. scripts/_vm.sh 및 ~/.ssh/config.d/board-rocky9.8 의 IdentityFile(~/.ssh/enclave_ssh_queue_ai_claude_code.pub)과 IdentityAgent(~/Library/Application Support/enclave-ssh-queue/agent.sock)를 갱신하고 VM authorized_keys에 신규 공개키를 반영 필요.

(2026-12-24 커밋 안 된 옛 DRAFT-26 을 CLI 로 다시 만듦. 그날 진행된 것: VM authorized_keys 에 새 공개키 등록(키만 넣는 cloud-init seed, TASK-74 노트), 유저가 UTM VM 이름을 board-rocky9.8-5.14.0-687.10.1-claude 로 바꿈 — 스크립트 기본값(VM_NAME·VM_HOSTNAME·VM_SSH_AGENT·VM_SSH_PUBKEY)은 아직 옛 값이라 .claude/settings.local.json env 로 임시로 맞추고 있다. README 148~150행의 옛 키 rocky-dev_ed25519 삭제 안내는 틀렸다(ebpf VM 이 그 키를 쓴다) — 같이 고친다.)
<!-- SECTION:DESCRIPTION:END -->
