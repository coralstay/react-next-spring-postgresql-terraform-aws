---
id: DRAFT-24
title: '_vm.sh: ssh 설정 재생성 시 UseKeychain 유지, VM 키를 암호 없이 만들지 않기'
status: Draft
assignee: []
created_date: '2026-11-05T14:11:00Z'
updated_date: '2026-11-21T04:43:00Z'
labels:
  - vm
  - security
  - ssh
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 배경
2026-11-05 키 관리 강화(dev-tools/source-header TASK-19 AC #10)에서 VM 접속 키 ~/.ssh/rocky-dev_ed25519에 암호를 걸고, ~/.ssh/config.d/rocky-dev에 `UseKeychain yes`를 넣어 macOS 키체인으로 열리게 했다. 대상 VM: Rocky Linux 9.8 (Blue Onyx), 커널 5.14.0-687.10.1.el9_8.0.1.aarch64, OpenSSH 9.9p1.

## 문제
scripts/_vm.sh
- vm_write_ssh_config(298~)가 make vm-create·vm-start 때마다 ~/.ssh/config.d/rocky-dev를 통째로 다시 쓰는데 `UseKeychain yes`가 없다 → 다음 vm-start 뒤 접속마다 암호를 묻는다
- 457행: 키가 없으면 `ssh-keygen -N ""`로 암호 없는 키를 만든다 → VM을 새로 만들면 다시 평문 키가 생긴다

## 왜 다시 쓰나 (2026-11-05 확인)
UTM NAT는 macOS DHCP가 IP를 빌려 주므로 VM을 다시 켜면 IP가 바뀔 수 있다. vm-start가 vm_ip()(utmctl ip-address → /var/db/dhcpd_leases)로 현재 IP를 읽고 vm_write_ssh_config가 config.d/rocky-dev를 그 IP로 통째로 다시 쓴다(의도된 동작). 문제는 IP 한 줄이 아니라 파일 전체를 고정 내용으로 덮어써 사람이 넣은 옵션·주석이 사라지는 것.

## 해결 선택지
- A. 생성 내용에 `UseKeychain yes`(+ `IgnoreUnknown UseKeychain`) 추가 — 가장 단순
- B. 스크립트는 IP만 담은 파일(예: config.d/rocky-dev.ip)을 쓰고, 사람이 관리하는 옵션은 별도 파일에 두어 Include로 합침 — 이후 옵션이 늘어도 안전
- C. 고정 IP — NAT 설정에 따라 어려울 수 있음

## 결정 (2026-11-05, 유저)
1번(생성 내용에 추가)으로 한다. vm_write_ssh_config가 쓰는 블록에 `IgnoreUnknown UseKeychain`과 `UseKeychain yes`를 넣는다.
- 손으로 넣은 다른 옵션(LocalForward, ControlMaster/ControlPersist, ServerAliveCountMax, KexAlgorithms, 주석 등)은 여전히 vm-start 때 사라진다 — 필요한 옵션이 생기면 생성 블록에 추가한다
- 2026-11-05에 넣은 버전 주석도 사라진다. 버전은 고정 문자열로 넣지 말고, 필요하면 vm-start가 VM의 /etc/os-release·uname -r를 읽어 주석으로 쓰게 한다
- 새 VM 키 생성(457행 ssh-keygen -N "")은 암호를 묻도록 바꾸고, 생성 뒤 키체인 등록 방법을 로그로 안내한다
- 참고: IP는 보통 같은 MAC에 같은 값이 돌아와 바뀌지 않지만(임대 연장), 오래 꺼 둬 임대가 끝나거나 임대 기록이 지워지거나 MAC이 바뀌면 바뀔 수 있다. 고정 IP(Mac /etc/bootptab 예약, VM MAC 4a:8b:97:99:1c:20 → 192.168.64.14)는 이번에 하지 않는다

## 고칠 방향
- 생성 블록에 `UseKeychain yes`를 넣는다(macOS 전용 옵션이라 다른 OS를 고려하면 `IgnoreUnknown UseKeychain`도 함께)
- 키 생성은 암호를 묻게 하고(-N 생략) 생성 직후 키체인 등록 방법을 로그로 안내하거나, Secretive 키를 쓰는 선택지를 둔다
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-21 TASK-69 AC #5 로 흡수되어 보관: 생성 ssh 블록에 IgnoreUnknown UseKeychain·UseKeychain yes(+AddKeysToAgent·HostKeyAlias), 새 키는 암호 필수·기존 평문 키 거부(B2). 커밋 ec407a6.
<!-- SECTION:NOTES:END -->
