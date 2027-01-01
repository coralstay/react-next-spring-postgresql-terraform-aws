<!-- work-order-hash: a21dcc67635c9f08d5c1f894f19ef77249b71db8917d5c6719288158008a314f -->
# 작업 순서

`work_order.py`가 backlog/tasks의 의존(`dependencies`)으로 만든 파일이다 — 직접 고치지 말고 다시 생성한다. 같은 단계의 태스크는 병렬로, 단계는 위에서 아래로 순차로 진행한다. Done 태스크와 없는 태스크에 대한 의존은 충족된 것으로 본다.

| 단계 | ID | 제목 |
|---|---|---|
| 1 | TASK-37 | [플랫폼] 프론트 Next 서버 분리 |
| 1 | TASK-43 | [플랫폼] 관측성: Prometheus |
| 1 | TASK-46 | [프로토콜] 이벤트 백본: outbox + Kafka |
| 1 | TASK-66 | [비용] Infracost 로컬·CI |
| 1 | TASK-76 | [테스트] 빌드·이미지·플랫폼 실측 테스트(이미지 기동·k3s 스모크 자동) |
| 1 | TASK-77 | [테스트] 비기능 — 부하(k6)·DAST(ZAP)·배포 후 자동 확인 |
| 1 | TASK-78 | [품질] source-header Q001 4절([왜][동작][확인][한계]) 적용 |
| 1 | TASK-97 | [리팩토링] S6 셸·Make — Makefile 내부 변수 소문자로 |
| 1 | TASK-98 | [리팩토링] S7-1 셸·Make — [ ] → [[ ]] deploy·infra·scripts/ci |
| 1 | TASK-99 | [리팩토링] S7-2 셸·Make — [ ] → [[ ]] 라이브러리 scripts/_*.sh |
| 1 | TASK-100 | [리팩토링] S7-3 셸·Make — [ ] → [[ ]] scripts/[a-k]*.sh |
| 1 | TASK-101 | [리팩토링] S7-4 셸·Make — [ ] → [[ ]] scripts/[l-z]*.sh |
| 1 | TASK-102 | [리팩토링] S7-5 셸·Make — [ ] → [[ ]] 테스트 앞 6 파일 |
| 1 | TASK-103 | [리팩토링] S7-6 셸·Make — [ ] → [[ ]] 테스트 뒤 6 파일 |
| 1 | TASK-104 | [리팩토링] S8-1 셸·Make — 실행 스크립트 구조(함수·main) 앞 9 파일 |
| 1 | TASK-105 | [리팩토링] S8-2 셸·Make — 실행 스크립트 구조(함수·main) 뒤 9 파일 |
| 1 | TASK-106 | [리팩토링] S9 셸·Make — ShellCheck 0.11 → 0.12 |
| 1 | TASK-107 | [리팩토링] B1 백엔드 — 선언 메서드 저장소 트랜잭션(readOnly 기본) |
| 1 | TASK-108 | [리팩토링] B2-1 백엔드 — 보안 쪽 설정 키를 @ConfigurationProperties 로 |
| 1 | TASK-109 | [리팩토링] B2-2 백엔드 — 나머지 설정 키를 @ConfigurationProperties 로 |
| 1 | TASK-110 | [리팩토링] B3 백엔드 — Testcontainers PostgreSQL 이미지 이름 한 곳으로 |
| 1 | TASK-111 | [리팩토링] B4 백엔드 — Gradle·Boot·플러그인 판 올리기 |
| 1 | TASK-112 | [리팩토링] B5 백엔드 — 결정: Java 포맷(들여쓰기·import·줄 길이) |
| 1 | TASK-113 | [리팩토링] B6 백엔드 — 결정: Javadoc 요구 범위 |
| 1 | TASK-114 | [리팩토링] B7 백엔드 — 결정: 빌드 구성(버전 카탈로그·repositories) |
| 1 | TASK-115 | [리팩토링] F1 프론트 — 작은 손질 넷(key·eslint 이유·모의 되돌림·user-event) |
| 1 | TASK-116 | [리팩토링] F2 프론트 — 관리 페이저 쪽 범위를 렌더에서 맞추기 |
| 1 | TASK-117 | [리팩토링] F3-1 프론트 — 화면 바깥 틀 컴포넌트(page.tsx 9) |
| 1 | TASK-118 | [리팩토링] F3-2 프론트 — 오류 화면·배너 틀 컴포넌트 |
| 1 | TASK-119 | [리팩토링] F3-3 프론트 — 관리 탭 빈 목록·날짜 칸·select 컴포넌트 |
| 1 | TASK-120 | [리팩토링] F3-4 프론트 — 글 목록·관리 페이저 틀 함께 쓰기 |
| 1 | TASK-121 | [리팩토링] F4 프론트 — 결정: shadcn 생성 파일의 'use client' |
| 1 | TASK-122 | [리팩토링] F5 프론트 — 결정: 화면 테스트 찾기(data-testid 대 getByRole) |
| 1 | TASK-123 | [리팩토링] F6 프론트 — 결정: Tailwind 클래스 순서 |
| 1 | TASK-124 | [리팩토링] I1 인프라 — Terraform 모듈 count 순서·cost.yml 권한 |
| 1 | TASK-125 | [리팩토링] I2-1 인프라 — locals 를 locals.tf 로(main·ci_oidc·cognito·uploads) |
| 1 | TASK-126 | [리팩토링] I2-2 인프라 — locals 를 locals.tf 로(dns_cert·platform·k3s_node) |
| 1 | TASK-127 | [리팩토링] I3 인프라 — k8s 공통 레이블·description 주석 |
| 1 | TASK-128 | [리팩토링] I4 인프라 — 결정: Terraform 최소 판과 출력 type |
| 1 | TASK-129 | [리팩토링] I5 인프라 — 결정: versions.tf 이름 |
| 1 | TASK-130 | [리팩토링] I6 인프라 — 결정: 루트 사이 공유 모듈 위치 |
| 1 | TASK-131 | [리팩토링] I7 인프라 — 결정: Compose 파일 이름·운영 파일 꼴 |
| 1 | TASK-132 | [리팩토링] I8 인프라 — 결정: 운영 비밀 전달 방식 |
| 1 | TASK-133 | [리팩토링] I9 인프라 — backend 기반 이미지 다이제스트 고정 |
| 1 | TASK-134 | [리팩토링] I10 인프라 — Sonar 스캐너 이미지 비루트 사용자 |
| 1 | TASK-135 | [리팩토링] I11 인프라 — 결정: variables.tf·outputs.tf 블록 순서 |
| 1 | TASK-136 | [리팩토링] S10-1 셸·Make — 160자 넘는 줄 나누기(deploy·라이브러리·c*·vm) |
| 1 | TASK-137 | [리팩토링] S10-2 셸·Make — 160자 넘는 줄 나누기(나머지 실행 스크립트) |
| 1 | TASK-138 | [리팩토링] S10-3 셸·Make — 160자 넘는 줄 나누기(테스트 앞 5 파일) |
| 1 | TASK-140 | [리팩토링] S8-3 셸·Make — 함수 없는 실행 스크립트 readonly |
| 1 | TASK-141 | [리팩토링] S11-1 셸·Make — 라이브러리 함수 설명 |
| 1 | TASK-142 | [리팩토링] S11-2 셸·Make — 실행 스크립트 함수 설명(deploy·infra·d-f) |
| 2 | TASK-38 | [보안] 백엔드 하드닝: CORS·헤더·인증·세션·로그 |
| 2 | TASK-39 | [보안] 프론트 하드닝: CSP·헤더·SSR 방어 |
| 2 | TASK-40 | [보안] 공급망·CI 보안 |
| 2 | TASK-41 | [플랫폼] GitOps 매니페스트 + Argo CD core |
| 2 | TASK-45 | [배포] 섀도우: Traefik 미러링 |
| 2 | TASK-53 | [관측] eBPF 에이전트 기반 + pod별 네트워크 건강 모니터 |
| 2 | TASK-75 | [테스트] E2E 확대 — 사용자 여정·여러 브라우저·k3s 대상 |
| 2 | TASK-139 | [리팩토링] S10-4 셸·Make — 160자 넘는 줄 나누기(테스트 뒤 6 파일·상한 검사) |
| 2 | TASK-143 | [리팩토링] S11-3 셸·Make — 실행 스크립트 함수 설명(k-v)·설명 검사 |
| 3 | TASK-42 | [플랫폼] CI/CD 파이프라인 |
| 3 | TASK-44 | [배포] 카나리: Argo Rollouts + Traefik |
| 3 | TASK-47 | [프로토콜] gRPC + Connect(gRPC-Web) |
| 3 | TASK-48 | [프로토콜] GraphQL + JSON-RPC |
| 3 | TASK-49 | [프로토콜] WebSocket(STOMP) + SSE |
| 3 | TASK-50 | [프로토콜] Webhook + MQTT |
| 3 | TASK-54 | [관측] eBPF 런타임 보안 감시 모듈 |
| 3 | TASK-55 | [관측] eBPF 지연 프로파일러 모듈 |
| 3 | TASK-60 | [운영] 백업·복구·무중단 |
| 3 | TASK-63 | [운영] 개인정보·법규 |
| 4 | TASK-56 | [검진센터] 기반 서비스 + 종합 건강 점검 |
| 4 | TASK-62 | [운영] 배포 안전장치 |
| 5 | TASK-57 | [검진센터] 자동 진단 스냅샷 |
| 5 | TASK-61 | [운영] SLO·알림·런북 |
| 6 | TASK-58 | [검진센터] 인시던트 관리 + 런북 |
| 7 | TASK-51 | [보안] 전체 보안 점검 |
| 8 | TASK-52 | [AWS] k3s 스팟 노드 실배포(나중 단계) |
