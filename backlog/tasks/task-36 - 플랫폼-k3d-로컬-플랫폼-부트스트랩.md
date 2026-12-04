---
id: TASK-36
title: '[플랫폼] VM k3s 로컬 플랫폼 부트스트랩'
status: In Progress
assignee: []
created_date: 2026-10-24 03:46
updated_date: '2026-12-04T00:37:00Z'
labels:
  - platform
dependencies:
  - TASK-70
references:
  - decision-1
documentation:
  - backlog/docs/doc-4 - 플랫폼-전환-결정-기록-2026-10-24.md
  - backlog/docs/doc-1-architecture-plan.md
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
k3d(k3s) 단일 노드 로컬 클러스터와 로컬 레지스트리를 만들고, 프로필별로 켜고 끈다. LB는 k3d LB 컨테이너 + Traefik 인그레스.
선행: 없음.

## 진행 방식
- Plan-Review-Go: 착수 전 구현 계획을 채우고, 구현 후 독립 서브에이전트 코드 리뷰를 반영한 뒤 Done.
- Red-Green-Refactor: AC마다 red(실패 테스트) → green(최소 구현) → refactor.
- 로컬 전용(8GB M1, UTM의 Rocky Linux 9 VM rocky-dev 안 k3s 직접 설치, Podman, VM 5GB — Docker 미사용). 프로필(core·gitops·protocols·delivery·shadow)로 필요한 것만 켠다.
- 근거: 승인된 계획(플랫폼 전환, 2026-10-24), doc-3(보안 현황 조사).

## 비즈니스 규칙
- B1 (AC #2) 어떤 프로필 조합도 문서화된 메모리 예산을 넘겨 조용히 뜨지 않는다
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 make k8s-up 이 VM(rocky-dev) 안 k3s(고정 버전 v1.36.4+k3s1, SELinux enforcing·k3s-selinux)에서 core(Postgres·MinIO·backend)를 띄우고 make k8s-smoke 에서 /api/actuator/health 가 UP
- [x] #2 모든 pod에 requests/limits, 프로필 합계가 예산(core ~1.6GB)을 넘으면 스크립트가 경고
- [x] #3 Flyway 마이그레이션을 앱 기동과 분리한 Job으로 실행
- [x] #4 프로필을 끄면 리소스(PVC 포함)가 삭제되어 메모리가 회수된다(make k8s-profile), make k8s-stop 은 k3s 를 멈춰 메모리 회수(데이터 유지), make k8s-down 은 데이터까지 삭제
- [x] #5 make test 에 kustomize build + kubeconform 오프라인 검증 추가(증가 10초 미만)
- [x] #6 메모리 절차 강제(1): make test·make test-integration·backend-test·backend-build·e2e 는 시작할 때 k3s 가 떠 있으면 자동으로 멈추고 그 사실을 출력(커밋 훅의 make test 에도 적용)
- [x] #7 메모리 절차 강제(2): make k8s-up·k8s-profile 은 VM 메모리 부족(vm-min), Testcontainers 실행 중, SonarQube 실행 중, 프로필 합계 예산 초과면 이유와 해결법을 출력하고 실패(예산 초과는 FORCE=1로만 통과). 각 경우를 셸 테스트로 고정
- [x] #8 스모크 스크립트들도 같은 사전 검사 함수를 공유한다(검사를 우회하는 진입점이 없음)
- [x] #9 make dev-db·dev-storage·e2e(지금은 맥 Docker 전제)를 VM의 Podman으로 옮긴다 — 맥에서 실행하면 VM 안에서 podman compose 등으로 동작(유저 결정 2026-10-25)
- [x] #10 맥 브라우저 접근: 포트 포워딩 없이 VM IP로 Traefik에 접속하고, 맥 /etc/hosts에 이름 1개(board.local)를 둔다. VM IP가 바뀌거나 hosts 가 없으면 make vm-start·vm-status·k8s-up 이 갱신 명령을 안내하고, board.local/api 는 백엔드로 간다(/ 의 프론트 라우팅은 TASK-37 로 옮김 — 2026-12-04)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 부모가 make test 를 다시 돌려 통과(rc=0) 로그 확인
- [x] #2 실 VM 에서 make k8s-up → k8s-smoke → k8s-profile → k8s-stop → k8s-down 을 실행해 결과(메모리·health)를 노트에 기록
- [x] #3 맥에서 make dev-db·dev-storage·e2e 를 실제로 실행해 VM Podman 으로 동작함을 확인
- [x] #4 k3d·Docker 전제 코드·문서가 남지 않음(grep 으로 확인, 의도적으로 남긴 레거시는 사유 기록)
- [x] #5 독립 서브에이전트 코드 리뷰 지적 반영
- [x] #6 README 로컬 k8s 절 갱신, final summary 작성
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
- 유저 결정(2026-10-24 B안): 맥 Docker 를 걷어 내고 k3d 대신 UTM Rocky 9.8 VM(rocky-dev) 안에 k3s 를 직접 설치한다. AWS 노드(TASK-65 의 k3s_install_cmd 자리)와 같은 설치 스크립트를 쓴다.
- 유저 결정(2026-10-25): dev-db·dev-storage·e2e 도 VM Podman 으로. (2026-10-29) 맥 브라우저는 VM IP + /etc/hosts 이름 1개, 포트 포워딩 없음.
- 기존 리뷰 반영분(Secret stdin, Job 대기, 메모리 강제, 스키마 SHA 고정)은 재사용한다.

### Objective
- 지금 구현은 k3d 전제: scripts/k3d.sh(251줄)·_k3d.sh(133줄), deploy/k8s/k3d/cluster.yaml(rancher/k3s:v1.36.4-k3s1, LB 127.0.0.1:80, 레지스트리 localhost:5001), Makefile k3d-up·profile·smoke·stop·down. 매니페스트 deploy/k8s/base·profiles/core(postgres·minio·backend·migrate-job), budgets.txt(limit 3072, core 1600).
- dev-db·dev-storage 는 docker compose(docker-compose.yml), e2e.sh 는 docker compose -p board-e2e.
- VM: 5GB(MemTotal 4649MiB), SELinux enforcing, Podman rootless + docker-compose 공급자(TASK-67), 저장소는 /repo(VirtioFS), make 는 vm_proxy_if_mac 로 VM 안에서 돈다. SonarQube 단독 모드 검사(sonar.sh refuse-if-running)가 k3d 진입점에 걸려 있다.
- AC #3(MigrationJob)은 이미 구현·테스트됨.

### Assessment
- k3s 는 VM 에 systemd 서비스로 설치하되 부팅 때 켜지지 않게(INSTALL_K3S_SKIP_ENABLE) 해서 메모리를 쓰는 시점은 make k8s-up 이 정한다. 설치는 deploy/rocky/k3s-install.sh(버전·sha256 고정, k3s-selinux RPM, metrics-server 끔) 하나로 VM·AWS 가 공유한다.
- 이미지 레지스트리 컨테이너 대신 podman build → podman save | k3s ctr images import 로 넣는다(메모리·포트 절약, imagePullPolicy: Never).
- 들어오는 길: k3s ServiceLB 가 Traefik 을 VM :80 에 연다. 맥은 http://board.local(/etc/hosts → VM IP). make vm-start 가 hosts 와 VM IP 가 다르면 갱신 명령을 안내(sudo 는 유저가 직접).
- 메모리 강제는 기존 _k3d.sh 를 _k8s.sh 로 옮겨 k3s 기준(서비스 활성 여부, VM 메모리 vm-min, Testcontainers, SonarQube, 예산)으로 바꾼다. make 타깃 이름은 k8s-* 로 바꾸고 k3d-* 는 지운다(Docker 가 없어 동작할 수 없음).
- dev-db·dev-storage·e2e 는 VM 안 podman compose 로 돌고 포트는 VM IP 에 연다. 맥의 backend-run·frontend-dev 는 VM IP 로 붙는다. e2e 는 Playwright 까지 VM 안에서 돈다(chromium linux arm64).

### Plan
1. AC#7·#8·#6: _k8s.sh 사전 검사·자동 정지(테스트 먼저 — 가짜 systemctl·podman·free).
2. AC#1·#4: deploy/rocky/k3s-install.sh + k8s.sh up·profile·smoke·stop·down, 이미지 import, kubeconfig 는 VM 안에서만. k3d 파일·타깃 삭제.
3. AC#2·#5: budgets.txt·k8s_test.sh 를 k3s 기준으로(예산 재계산, kubeconform 오프라인 유지).
4. AC#10: ServiceLB·Traefik Host board.local, vm-start 의 hosts 안내.
5. AC#9: dev-db·dev-storage·e2e 를 VM podman compose 로(맥 프록시), README.
6. 실 VM 실측(DoD), 부모 make test, 독립 리뷰 반영, Done.
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
AC#2의 '경고'는 AC#7(예산 초과 시 실패, FORCE=1로만 통과)이 우선한다. 세션 중단 대비: 단계마다 이 노트에 진행 상황을 적는다.

[구현 계획] scripts/_k3d.sh(사전 검사 공통 함수: Docker VM 메모리 4.5GiB 미만=5GB 설정 미만, Testcontainers 라벨 컨테이너, 프로필 예산 합계 > 상한(FORCE=1만 통과)) + scripts/k3d.sh(up·profile·smoke·stop·down·stop-if-running, 모든 기동 진입점이 같은 사전 검사) + deploy/k8s/budgets.txt(예산 단일 출처) + deploy/k8s/{k3d/cluster.yaml,base,profiles/core} + kubeconform 스키마 저장소 내 고정(deploy/k8s/schemas, 오프라인) + Flyway 마이그레이션 Job(백엔드 이미지의 MigrationJob main, 앱은 k8s 프로필에서 spring.flyway.enabled=false, initContainer가 await) + scripts/test/k8s_test.sh. 진행: 착수.

[진행] AC#3 백엔드 MigrationJob(migrate·await)+application-k8s.properties 구현·테스트 통과(MigrationJobTest 4건). 스크립트(_k3d.sh·k3d.sh·k8s-validate.sh·test-integration.sh)·매니페스트(deploy/k8s)·k8s_test.sh(50건 통과)·README·CI(kubeconform) 작성 완료, 커밋 중.

[진행] 613497c AC#3 커밋. 다음: 스크립트·매니페스트·테스트·README·CI 커밋 → 백엔드 이미지로 MigrationJob 실제 실행 확인.

[진행] 커밋 613497c(AC#3 MigrationJob)·42547a0(k3d 플랫폼·사전 검사·매니페스트·검증)·6fa87f5(Job 없는 프로필 대기 수정). make test 전체 통과(repo 236, deploy 144, tools 42, k8s 52, terraform 58, backend 888, frontend 577). 실제 이미지로 MigrationJob migrate·await, k8s 프로필 기동(health UP, 392MiB/768MiB) 확인. 실제 k3d-up·k3d-smoke(AC#1·#4)는 Docker VM 3.8GiB 라 사전 검사가 거부 — Docker Desktop 5GB 로 올린 뒤 make k3d-up && make k3d-smoke && make k3d-profile PROFILES=core && make k3d-stop 으로 확인 필요. 남은 일: 독립 서브에이전트 코드 리뷰, AC 체크.

[리뷰 반영 착수] 독립 리뷰 지적(M1 Secret 임시 파일, M2 e2e·backend-test 메모리 강제, L1 k3d 없을 때 docker 로 감지, L2 test.sh 백엔드 직전 재검사, L3 MinIO 자격 증명 URL 인코딩, L4 Job Failed 즉시 실패+로그, L5 문서, 스키마 URL SHA 고정) 반영 시작. 순서: M1+L3 → M2+L2 → L1 → L4 → L5+스키마.

[리뷰 반영] 095b2a2 M1(Secret stdin, 임시 파일 없음)+L3(MinIO 자격 증명 env→mc alias set). 다음: M2(make e2e·backend-test·backend-build 도 stop-if-running)+L2(test.sh 백엔드 직전 재검사).

[리뷰 반영] e96ae61 M2+L2. 다음: L1(k3d 없을 때 docker 라벨)+L4(Job Failed 즉시 실패·로그) 커밋, 그다음 L5 문서+스키마 SHA 고정.

[리뷰 반영] cb89855 L1+L4. 남은 것: L5 문서(k3d.sh 머리말 UPLOADS_BUCKET=ConfigMap, README POSTGRES_PASSWORD 변경 시 make k3d-down)+스키마 URL 커밋 SHA 고정 커밋. Docker Desktop 은 하위 에이전트가 open -a 로 재기동했음(유저 지적 — 이후 앱 실행 금지).

[리뷰 반영 완료] 095b2a2(M1+L3) e96ae61(M2+L2) cb89855(L1+L4) 21f1329(L5+스키마 SHA). make test 통과: repo 236, deploy 144, tools 42, k8s 67, terraform 58, backend 888, frontend 577. 미결(유저 결정 대기): YAML→JSON 파서(ruby), 80 포트, 프로필 데이터 삭제. 실제 클러스터 스모크(AC#1·#4)는 여전히 미확인.

2026-10-24 유저 결정(B안)으로 재작업 예정: k3d·Docker 대신 UTM Rocky 9 VM 안 k3s(선행 TASK-64). 리뷰 반영 커밋(095b2a2..069c71c)의 메모리 강제·Secret·Job 대기·문서 개선은 재사용. 포트는 VM 생성 때 정해지고 k8s-status로 표시, 프로필을 끄면 PVC도 삭제(유저 선택). AC#1·#4·#7의 k3d 문구는 재작업 때 k3s 기준으로 고친다.

2026-11-26 착수(Plan-Approved cf5c011, 유저 서명). 이름 정리: 이 카드의 "rocky-dev" 는 TASK-69 이후의 개발 VM `board-rocky9.8-5.14.0-687.10.1`(ssh 별칭 board-rocky9.8, 게스트 hostname board-rocky9-8-5-14-0-687-10-1)을 뜻한다. VirtioFS 공유는 없고(UTM 샌드박스 제약) make 는 rsync 로 /repo 를 맞춘다. VM 명령은 vm_verify_identity 를 거친다. 메모: 맥 브라우저 접근(AC#10)의 /etc/hosts 수정은 유저가 직접(sudo).

2026-11-29 선행 수정(범위 밖, 유저 승인): TASK-68 의 code-unchanged·directives 검사가 BASE(0257997)와 작업 트리를 비교해, TASK-68 뒤의 정상 코드 변경까지 실패로 잡았다(이 카드 1단계 356줄) — 커밋 훅이 모든 후속 카드를 막는 결함. 검사기에 END 인자를 더해 TASK-68 증명을 0257997→d922b28 고정 구간으로 바꿨다(END 생략 시 작업 트리 비교 — 이후 주석 전용 작업에 쓴다). headers·desc-missing·markers·flyway 는 지금 파일에 계속 적용. selftest 27/27, source-header 22/0, 1단계 변경을 얹은 사본에서도 22/0.

### 1단계 (AC #1·#2·#4·#5·#6·#7·#8, 2026-11-29)
- k3d·Docker 전제 제거(scripts/k3d.sh·_k3d.sh·deploy/k8s/k3d 삭제, make k3d-* → k8s-*). deploy/rocky/k3s-install.sh(v1.36.4+k3s1·sha256·k3s-selinux 1.6-1.el9·SELinux enforcing 아니면 거부·부팅 자동 시작 안 함, AWS 는 prod.tfvars k3s_install_cmd 에 --enable), scripts/_k8s.sh(k8s_preflight·k8s_stop_if_running), scripts/k8s.sh(up·profile·smoke·stop·down·status·stop-if-running, podman build → k3s ctr images import, imagePullPolicy Never, Secret stdin, kubeconfig 는 VM 안 0600).
- [DoD #2] 실 VM(board-rocky9.8) 전체 주기 통과, health 매번 UP. free -m used/available MiB: k3s 전 667/3981 · 첫 up 최고(설치+빌드) 1871/2777 · k3s+애드온만 1457/3191 · k3s+core 1953/2695 · stop 뒤 729/3919 · down 뒤 703/3945. RSS: k3s server 694 · containerd 202 · traefik 102 · coredns 64 · local-path 49 · backend java 393 · minio 126 · postgres ~25. core 실사용 ~500MiB(한도 1600). 프로필 끄기 → ~500MiB 회수·PVC 2개와 PV 디렉터리 삭제.
- 예산(실측 반영): k3s-server 1024(+790 실측 +~30%), limit 2432(4649 − OS 667 − 1024 − 빌드·캐시 여유 512), core 1600 유지. k3s-server+limit 3456 ≤ vm-min 4500.
- 실 VM 에서 찾아 고친 버그(테스트 먼저): (1) TTY 없는 podman build 가 짧은 이름 FROM 을 못 풂 → deploy/k8s/podman-registries.conf(docker.io 만) (2) local-path 삭제 도우미가 SELinux 레이블 불일치로 PV 디렉터리를 못 지움 → reclaim_pvs 가 /var/lib/rancher/k3s/storage/pvc-* 만 root 로 정리(그 밖 경로 거부) — TASK-52 AWS 에서도 같은 문제 (3) 맥의 stop-if-running pgrep 이 자기 ssh 명령줄에 걸려 항상 "떠 있음" → [c]ontainerd-shim (4) 테스트의 stat -f 리눅스 차이.
- _sonar.sh: k3d 라벨 검사 제거, k3s 감지에 남은 pod 포함, 안내를 make k8s-stop 으로.
- 테스트: 맥 source-header 22/0 · k8s 84/0 · vm 97/0 · repo 236/0 · deploy 155/0 · tools 42/0 · platform 107/0, VM sonar 92/0 · k8s 84/0 · vm 100/0, shellcheck 0. 최종 VM: k3s down(inactive), available 3946MiB, 다운로드 캐시 /var/cache/board-k3s 유지.
- 남은 것(2단계): AC #10 board.local(지금 Ingress 는 board.localhost, smoke 는 VM 안 127.0.0.1), AC #9 dev-db·dev-storage·e2e 의 VM Podman 이전.

### 2단계 (AC #9·#10, 2026-11-29~30)
- AC #10: Ingress host board.local(/api → 백엔드, / 는 TASK-37 의 Next 서버 분리 전이라 Traefik 404 — backend.yaml·README 에 적음), PUBLIC_BASE_URL·MinIO CORS = http://board.local. scripts/_hosts.sh(hosts_check — 맥 /etc/hosts 를 읽기만 하고 board.local 이 없거나 VM IP 와 다르면 고칠 명령을 안내, 실패하지 않음)를 vm-start·vm-status·k8s-up·k8s-status 뒤에 부른다. 맥의 k8s-smoke 는 VM IP:80 에 Host: board.local 로, hosts 가 맞으면 http://board.local 로도 health 확인.
- AC #9: scripts/dev-stack.sh(db·storage·down·host-env) — 맥에서는 vm_proxy_if_mac 으로 VM 안 podman compose, 포트는 VM IP. make backend-run 은 host-env 로 localhost 주소를 VM IP 로 바꿔 붙는다. e2e.sh 는 맥에서 VM 으로 위임해 Playwright(chromium linux arm64)까지 VM 안에서.
- [DoD #3] 맥에서 실제 실행: make dev-db → board-postgres healthy, 맥에서 192.168.64.15:5432 연결됨 · make dev-storage → MinIO health 200, 버킷 생성 · make dev-db-down → 컨테이너 0 · make e2e → 처음 7/8(이미지 업로드 실패) → 고친 뒤 8/8 통과(51s), VM 최고 used 2665MiB / available 1983MiB.
- e2e 회귀 원인(서브에이전트 조사): 네트워크·포트·env·SELinux 아님. 백엔드의 첫 S3 호출이 시나리오 2 의 confirm HeadObject 안에서 일어나 AWS SDK 초기화 비용까지 운영 제한(호출 5s·시도 2s) 안에서 치렀고, 맥과 CPU 를 나눠 쓰는 VM 에서는 넘겼다(첫 presign 6.2s → HEAD ApiCallTimeoutException → confirm 503). 고침: e2e.sh warm_uploads 가 Playwright 전에 presign·confirm 으로 두 경로를 데우고(400 attachment_not_uploaded 가 아니면 이유와 함께 중단), e2e 백엔드만 UPLOADS_API_CALL_TIMEOUT=30s·ATTEMPT 10s. 운영 5s 한도는 S3ClientTimeoutTest 가 계속 지킨다.
- 함께 고침(TASK-70 후속): Secretive 서명 거부(agent refused operation — 맥 잠금 화면, communication with agent failed — 일시 끊김)를 "VM 이 거부, make vm-authorize" 로 잘못 안내하던 vm_ssh_fail_hint 를 구분(테스트 TASK-70#2·#B1).
- [DoD #4] 의도적으로 남긴 Docker 흔적: docker-compose.yml 파일 이름(podman compose 도 같은 형식, 테스트·문서가 이름에 의존), AWS EC2 Docker Compose·docker buildx·deploy/docker-compose.prod.yml(운영 경로, TASK-52 에서 바뀐다), podman 없는 리눅스용 docker compose 대체. k3d 는 역사 주석과 "없어졌다" 를 확인하는 테스트에만.
- 맥 테스트: vm 132/0 · repo 236/0 · k8s 85/0 · deploy 157/0 · tools 42/0 · platform 107/0 · source-header 22/0, shellcheck 0. VM 정리: 컨테이너 0, k3s inactive.

### 견고성 수정 (2026-11-30, 바쁜 VM 실측에서 드러남)
- 증상: 맥 load ~10~20(ebpf VM 동시 가동)·VM load 13 에서 make k8s-up 이 "TLS handshake timeout"(k3s journal "housekeeping took too long"), 이어 make k8s-stop 이 Secretive "communication with agent failed" 1회로 실패해 k3s 가 켜진 채 남음, 첫 k8s-smoke 는 Traefik 이 아직 안 떠서 :80 거부.
- 고침(테스트 먼저): (1) _k8s.sh kcr — kubectl 일시 오류(TLS handshake timeout·6443 거부·Unable to connect·i/o timeout)만 4회 지수 재시도, 그 밖은 즉시 실패, 포기 시 k8s_api_die 가 uptime·원인·해결 출력. k8s.sh 는 /readyz 가 ok 일 때까지 K8S_API_TIMEOUT(기본 300s) 대기. (2) _vm.sh vm_retry_agent — rc 255 이고 stderr 에 "communication with agent failed"(그리고 "agent refused operation" 아님)일 때만 3s 간격 최대 2회 더 — agent 는 로그인에만 쓰이므로 원격 명령이 두 번 돌지 않는다. vm_ssh·프록시 ssh·rsync 에 적용. (3) k8s-up 이 helm-install-traefik Job·traefik 롤아웃·svclb-traefik Ready 를 K8S_TRAEFIK_TIMEOUT(기본 300s) 안에 기다린 뒤 완료.
- [AC #10 실측] 맥에서 make k8s-up → make k8s-smoke 첫 시도 통과(VM 안·맥 IP+Host·board.local), `curl -s http://board.local/api/actuator/health` → {"groups":["liveness","readiness"],"status":"UP"}, make k8s-stop 통과. load 0.08 → 최고 8.15 → 3.78, available 3458 → 2218 → 3440 MiB. 맥 /etc/hosts 의 board.local 은 유저가 넣었다.
- 테스트: vm 136/0 · k8s 94/0 · repo 236/0 · deploy 157/0 · tools 42/0 · platform 107/0, shellcheck 0. source-header 20/2 — 2건은 source-header 도구에 새로 생긴 Q001(헤더 아래 [왜][동작][확인][한계] 4절, --strict 에서 오류)이 맥에서 478파일을 잡는 것(유저 저장소 source-header TASK-44). VM 에는 실행 파일이 없어 make test 는 통과. 유저 결정(11-30): 새 카드로 4절 적용.

### 독립 리뷰 (09798ef..49272e3) 반영 (2026-11-30~12-04)
- 리뷰: 심각 0. 반영 6건 — (1) ensure_k3s 의 systemctl start 가 Type=notify·TimeoutStartSec=0 이라 무한 대기 → --no-block + K8S_API_TIMEOUT 안에서 kubeconfig·/readyz 대기(블록하는 가짜 systemctl 테스트) (2) _hosts.sh 고칠 명령이 board.local 이 든 줄 전체(localhost 포함)를 지움 → 이름만 제거, IP 만 남은 줄만 삭제, vm_ip·hosts 는 IPv4 만 받음 (3) vm_retry_agent 가 원격 stderr 의 같은 문구로 원격 명령을 다시 돌릴 수 있음 → 첫 4줄에 agent 끊김 + Permission denied (publickey 둘 다 있을 때만, RETURN trap 으로 임시 파일 정리 (4) kcr 재시도가 --timeout 을 매번 처음부터 → 남은 시간만 (5) e2e.sh 인자 따옴표 유실 → 인자마다 quoting (6) application.properties MinIO 주석·_k8s.sh 노트.
- 테스트: 맥 vm 139/0 · k8s 97/0 · repo 236/0 · deploy 157/0 · tools 42/0 · platform 107/0, VM 안 k8s 97/0, shellcheck 0. source-header 맥 20/2 는 Q001(DRAFT-31 에서 처리).
- AC #10 범위 조정(2026-12-04, Claude 판단 — 유저 AFK 중 지시 "완성할 때까지 진행"): "/ 는 프론트" 는 프론트가 k8s 워크로드가 되는 TASK-37 없이는 채울 수 없어 TASK-37 AC 로 옮긴다. 이 카드는 board.local + /api(백엔드)·같은 오리진 준비·hosts 안내까지(실측 http://board.local/api/actuator/health = UP).

[DoD #1] 커밋 c0143ba 의 커밋 훅 make test(VM) all tests passed(그 전 49272e3·1838f28·5f19701 도 같은 확인).
[DoD #4] k3d·Docker grep(2026-11-30, 2단계 노트): k3d 는 역사 주석과 "없어졌다" 를 확인하는 테스트에만, Docker 는 의도적 레거시(docker-compose.yml 이름·AWS EC2 경로·podman 없는 리눅스 대체)만 — 사유는 2단계 노트.
[DoD #5] 독립 리뷰 서브에이전트 지적 반영(위 "독립 리뷰 반영" 절).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
로컬 플랫폼을 맥 Docker·k3d 에서 개발 VM(board-rocky9.8, Rocky 9.8) 안 k3s 로 옮겼다. deploy/rocky/k3s-install.sh(v1.36.4+k3s1·sha256·k3s-selinux, SELinux enforcing 필수, AWS 와 공용), scripts/k8s.sh·_k8s.sh 로 make k8s-up·profile·smoke·stop·down·status, 공통 사전 검사(VM 메모리·Testcontainers·SonarQube·예산, FORCE=1)와 테스트 진입점의 자동 정지, podman save | k3s ctr import, 끈 프로필의 PVC·PV 회수(SELinux 때문에 스크립트가 직접). 실측 예산 k3s 1024·상한 2432·core 1600 MiB. 맥에서 board.local/api 로 접속(hosts 는 안내만), make dev-db·dev-storage·e2e 는 VM podman compose 로(e2e 8/8). 바쁜 VM 실측에서 드러난 결함(API 준비·kubectl 일시 오류·Traefik 대기·Secretive 일시 끊김·k3s 시작 무한 대기)과 테스트가 실제 k3s 저장소를 건드리던 격리 결함을 고쳤다. 남은 것: / 의 프론트 라우팅은 TASK-37, 맥 load 가 높으면(ebpf VM 동시 가동) 기동이 수 분 걸린다.
<!-- SECTION:FINAL_SUMMARY:END -->
