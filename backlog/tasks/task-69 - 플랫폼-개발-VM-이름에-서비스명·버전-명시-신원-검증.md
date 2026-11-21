---
id: TASK-69
title: '[플랫폼] 개발 VM 이름에 서비스명·버전 명시 + 신원 검증'
status: In Progress
assignee: []
created_date: '2026-11-17T14:30:00Z'
updated_date: '2026-11-21T04:29:00Z'
labels:
  - vm
  - platform
  - ssh
dependencies: []
documentation:
  - /Users/flynn_macpro/.claude/plans/silly-questing-puffin.md
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 배경
유저 요청(2026-11-17): "vm 버전 명시해. 그리고 서비스 이름도 같이 적어서 헷갈리지 않게". 유저 선택: 짧은 서비스명+버전.

## 문제 (2026-11-17 확인)
- UTM 에 `rocky-dev`(우리)와 `ebpf-wire-to-code-tracer-v2.0.0-rocky9.8-5.14.0-687.10.1`(다른 프로젝트)이 함께 켜져 있다.
- /var/db/dhcpd_leases 에 둘 다 `name=rocky-dev`(.13 MAC 4a:8b:97:99:1c:3, .14 MAC 4a:8b:97:99:1c:20).
- `vm_ip()` 는 이름이 같은 최신 임대를 고른다 → `ssh rocky-dev` 는 .14 로 간다. .14 는 이 저장소를 /repo 로 마운트하고 키도 받지만 게스트 hostname 이 `ebpf-wire-to-code-tracer-v2-0-0-rocky9-8` 이다. DRAFT-24(11-05)는 .14(…1c:20)를 우리 VM 으로 기록했고, 세션 인계 메모(10-30)는 .13(…1c:3)을 우리 VM 으로 기록했다 — 이름만으로는 어느 쪽이 우리 VM 인지 확정할 수 없다. .13 은 우리 키를 거절한다.

## 이름 규칙 (`scripts/_vm.sh` 한 곳에서 조합)
- VM_SERVICE=board, VM_OS_VERSION=9.8(고정 이미지), VM_KERNEL_VERSION=5.14.0-687.10.1
- UTM VM 이름: board-rocky9.8-5.14.0-687.10.1
- 게스트 hostname·DHCP 이름: board-rocky9-8-5-14-0-687-10-1 (점→하이픈, 63자 이내)
- ssh 별칭·~/.ssh/config.d/<별칭>·known_hosts: board-rocky9.8, 키 ~/.ssh/board-rocky9.8_ed25519
- 캐시: ~/.cache/board-rocky9.8

## 범위
- vm_ip 는 임대를 게스트 hostname 으로 찾는다. vm_verify_identity: ssh 뒤 hostname 이 기대값과 다르면 실패(프록시·start 경로).
- make vm-status 가 게스트 /etc/rocky-release·uname -r 와 이름의 버전이 다르면 경고.
- DRAFT-24 흡수: 생성 ssh 블록에 IgnoreUnknown UseKeychain + UseKeychain yes, 새 키는 암호 있게(-N "" 금지), 키체인 등록 안내.
- 이전: 옛 rocky-dev 를 끄고(맥 여유 메모리 ~1GB) make vm-create 로 새 VM 을 고정 이미지에서 새로 만든다. 옛 VM 삭제·옛 키/known_hosts/config.d 정리는 유저 확인 후. ebpf VM 은 건드리지 않는다.
- README(18곳)·Makefile 도움말·deploy/k8s/budgets.txt 문구 갱신. backlog 카드 본문의 rocky-dev 언급은 기록이라 그대로.

## 비즈니스 규칙
- B1 (AC #3) 신원이 확인되지 않은 VM 에서는 테스트·명령을 돌리지 않는다(fail-closed).
- B2 (AC #5) VM 접속 키를 암호 없이 만들지 않는다.

## 계획 문서
~/.claude/plans/silly-questing-puffin.md
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 VM 이름·게스트 hostname·ssh 별칭·키·known_hosts·캐시 이름이 VM_SERVICE·VM_OS_VERSION·VM_KERNEL_VERSION 에서 scripts/_vm.sh 한 곳으로 조합된다(규칙은 설명 참고)
- [x] #2 vm_ip 가 DHCP 임대를 게스트 hostname 으로 찾는다 — 같은 DHCP 이름이 둘인 임대 픽스처에서 올바른 IP 를 고른다
- [x] #3 ssh 대상의 hostname 이 기대값과 다르면 VM 프록시(make test 등)·vm-start 가 명령을 돌리지 않고 실패한다
- [x] #4 make vm-status 가 게스트 OS·커널 버전이 이름의 버전과 다르면 경고한다
- [x] #5 생성 ssh 설정에 IgnoreUnknown UseKeychain·UseKeychain yes 가 들어가고, 새 VM 키는 암호 없이 만들지 않는다(DRAFT-24 흡수)
- [x] #6 새 이름의 VM 을 make vm-create 로 만들어 make test 가 녹색이고, README·Makefile·deploy/k8s/budgets.txt 문구가 새 이름을 쓴다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 scripts/test/vm_test.sh 의 AC 표식(<ID>#1~#6, #B1·#B2) 테스트가 통과하고 shellcheck 경고 0
- [x] #2 ebpf VM 을 켠 채 make vm-start·make vm-status 가 우리 VM 을 고른다는 출력을 Implementation Notes 에 첨부
- [x] #3 make test 녹색 로그 요약을 Implementation Notes 에 첨부
- [x] #4 독립 리뷰 서브에이전트 지적을 반영했다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저가 VM 이름에 서비스명·버전을 넣어 혼동을 없애라고 했다(짧은 서비스명+버전 선택).

### Objective
두 VM 이 같은 DHCP 이름 rocky-dev 로 임대를 받아 vm_ip 가 잘못된 VM 을 고를 수 있다. 이름 규칙·근본 원인은 설명 참고.

### Assessment
이름만 바꾸면 다음에 같은 사고가 또 난다 → 임대 조회 키를 유일한 hostname 으로 바꾸고 ssh 뒤 신원 검증(fail-closed)을 더한다. 키 생성 경로를 건드리므로 DRAFT-24 를 흡수한다.

### Plan
1. vm_test.sh 에 AC 테스트 먼저(임대 픽스처, 이름 조합, 신원 불일치)
2. _vm.sh 이름 변수·vm_ip·vm_verify_identity·ssh 블록·seed·키 생성
3. vm.sh status 버전 경고
4. 문서·Makefile·budgets 문구
5. 옛 VM 끄고 새 VM 생성 → make test 녹색
6. 독립 리뷰 → 반영 → Done. 옛 VM·옛 키 정리는 유저 확인 후
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-17 유저 확인: ebpf VM 에서는 ebpf 테스트 프로젝트가 진행 중이고, ebpf 가 아닌 UTM `rocky-dev` 가 우리 VM 이다. 따라서 지금 `ssh rocky-dev`(→ .14, hostname ebpf-wire-to-code-tracer…)는 **남의 VM** 이고, 그 VM 이 이 저장소를 /repo 로 마운트하고 있어 커밋 훅 make test 가 ebpf VM 에서 돌 수 있는 상태였다. 우리 VM(.13, MAC 4a:8b:97:99:1c:3)은 현재 키를 거절한다. 착수 전까지 이 저장소의 VM 명령(make test 등)을 .14 로 보내지 않는다.

2026-11-18 검증 (커밋 ec407a6):
- make vm-create(유저, 별도 터미널) → UTM `board-rocky9.8-5.14.0-687.10.1` 생성, cloud-init status: done, IP 192.168.64.15.
- [D2] ebpf VM(`ebpf-wire-to-code-tracer-v2.0.0-rocky9.8-5.14.0-687.10.1`)이 켜진 채로 `make vm-status` exit 0:
  `IP: 192.168.64.15 (게스트 hostname board-rocky9-8-5-14-0-687-10-1)` / `게스트: Rocky 9.8 · 커널 5.14.0-687.10.1.el9_8.0.1.aarch64 (이름: Rocky 9.8 · 커널 5.14.0-687.10.1)` — 버전 경고 없음. vm-create 의 vm_connect(=vm-start 경로)도 같은 신원 확인을 통과해 ssh 설정을 192.168.64.15 로 썼다.
- [D3] make test(VM) all tests passed: repo 236 · deploy 150 · tools 42 · k8s 67 · vm 96 · platform 107 · cost 68 · sonar 92 · backend BUILD SUCCESSFUL · frontend vitest 577/577. 커밋 훅 make test 도 통과(ec407a6).
- [D1] 맥 단독: vm_test.sh 93/93, shellcheck 경고 0 (_vm.sh·vm.sh·_sonar.sh·test.sh·vm_test.sh·sonar_test.sh·cost_test.sh).
- [D4] 독립 리뷰 서브에이전트 지적 7건 중 5건 반영(AddKeysToAgent·ssh-add 실패 치명·기존 평문 키 거부·HostKeyAlias·status 죽은 분기·sonar_refuse_if_running 신원 확인). 2건은 문제 없음(임대 시각 비교)/범위 밖(bash 3.2).
- 부모 검증 중 발견: 가짜 ssh-keygen 이 -f 없이 불리면 저장소 루트에 .pub 를 남김 → -f 없으면 쓰지 않도록 수정.
- 공유 디렉터리(VirtioFS)는 설계대로 안 붙음(README: UTM 샌드박스 제약) — make test 는 rsync 경로로 동작.

범위 밖(손대지 않음): vm_proxy_if_mac 의 `ssh "${tty[@]}"` 가 /bin/bash 3.2 + set -u 에서 빈 배열로 실패(Homebrew bash 5.3 에선 무관). 맥에서 cost_test.sh 124행 `CFG…: unbound variable`, sonar_test.sh 19건 실패 — VM 에서는 통과, 이번 변경 전부터.

유저 몫: 옛 UTM VM `rocky-dev`(꺼 둠) 삭제, ~/.ssh/rocky-dev_ed25519*, known_hosts.rocky-dev, config.d/rocky-dev, ~/.ssh/config 의 `Include config.d/rocky-dev`, ~/.cache/rocky-dev.

2026-11-18~21 키 거절 사건: 커밋 훅 make test 가 `rocky@192.168.64.15: Permission denied (publickey)` 로 실패 → vm_verify_identity 가 VM 명령을 막고 ssh-add 안내를 냈다(B1 동작 확인). 2026-11-21 유저가 접속을 복구한 뒤 확인: VM ~/.ssh/authorized_keys 는 생성 시각(11-18 01:18) 그대로, 권한 700/600 정상 — VM 쪽 변화 없음. 원인은 맥 쪽: SSH_AUTH_SOCK 이 Secretive 에이전트라 파일 키를 담지 않고, 키체인에서 암호를 못 꺼내면 BatchMode ssh 가 서명하지 못해 Permission denied 로 끝난다(서버는 키를 받아들였는데 클라이언트가 서명 불가). 옛 rocky-dev·ebpf VM 의 "키 거절"도 같은 원인이었을 가능성이 크다. 복구 뒤 커밋 2ec2015 훅 make test 통과.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
개발 VM 이름을 서비스명·버전으로 바꾸고(board-rocky9.8-5.14.0-687.10.1, hostname board-rocky9-8-5-14-0-687-10-1, ssh board-rocky9.8) 신원 검증을 넣었다. 원인: 두 VM 이 같은 DHCP 이름 rocky-dev 를 써서 vm_ip 가 다른 프로젝트(ebpf) VM 을 골랐고 이 저장소의 make test 가 그 VM 에서 돌 수 있었다. 이제 임대를 유일한 hostname 으로 찾고, 모든 VM 명령 전에 hostname 을 확인해 다르거나 못 읽으면 실패한다(B1), HostKeyAlias 로 호스트 키도 고정. 키는 암호 필수(B2, DRAFT-24 흡수). 새 VM 에서 make test 전체 녹색. 남은 위험: SSH_AUTH_SOCK 이 Secretive 라 키 암호를 키체인에서 못 꺼내면 BatchMode ssh 가 Permission denied — 안내 메시지가 ssh-add --apple-use-keychain 을 가리킨다. 후속: 옛 rocky-dev VM·키 정리는 유저가 직접.
<!-- SECTION:FINAL_SUMMARY:END -->
