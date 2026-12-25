<!-- work-order-hash: f61edaca0d5b1659907e57dd818e656782b7a941f033be53efa3e00ab0081f94 -->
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
| 1 | TASK-84 | [품질] 관례 문서 (1/4 셸·Make) — docs/conventions.md 셸·Make 절 |
| 1 | TASK-85 | [품질] 관례 문서 (2/4 백엔드) — docs/conventions.md 백엔드 절 |
| 1 | TASK-86 | [품질] 관례 문서 (3/4 프론트) — docs/conventions.md 프론트 절 |
| 1 | TASK-87 | [품질] 관례 문서 (4/4 인프라) — docs/conventions.md 인프라 절 |
| 1 | TASK-88 | [품질] 격차 측정 (1/4 셸·Make) — 관례 대비 셸·Make 코드 격차와 리팩토링 단위 |
| 1 | TASK-89 | [품질] 격차 측정 (2/4 백엔드) — 관례 대비 백엔드 코드 격차와 리팩토링 단위 |
| 1 | TASK-90 | [품질] 격차 측정 (3/4 프론트) — 관례 대비 프론트 코드 격차와 리팩토링 단위 |
| 1 | TASK-91 | [품질] 격차 측정 (4/4 인프라) — 관례 대비 인프라 코드 격차와 리팩토링 단위 |
| 2 | TASK-38 | [보안] 백엔드 하드닝: CORS·헤더·인증·세션·로그 |
| 2 | TASK-39 | [보안] 프론트 하드닝: CSP·헤더·SSR 방어 |
| 2 | TASK-40 | [보안] 공급망·CI 보안 |
| 2 | TASK-41 | [플랫폼] GitOps 매니페스트 + Argo CD core |
| 2 | TASK-45 | [배포] 섀도우: Traefik 미러링 |
| 2 | TASK-53 | [관측] eBPF 에이전트 기반 + pod별 네트워크 건강 모니터 |
| 2 | TASK-75 | [테스트] E2E 확대 — 사용자 여정·여러 브라우저·k3s 대상 |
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
