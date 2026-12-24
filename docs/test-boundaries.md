---
title: docs/test-boundaries
description: 테스트 경계 지도 — 백엔드 도메인 코드에서 사용자 화면까지 13개 시스템 경계마다 건너는 것·테스트 종류·위치·make 타깃·빈틈, 테스트 피라미드 층(단위·슬라이스·통합·계약·E2E·비기능)과 층 나누기 규칙, 커버리지 하한, 사용자 여정 목록
authors: [coralstay]
license: AGPL-3.0-only
status: draft
task: TASK-71
created_date: '2026-12-08'
updated_date: '2026-12-10'
---
# 테스트 경계 지도

코드에서 사용자 화면까지를 13개 경계로 나누고, 경계마다 어떤 테스트가 어디에 있고 어떤 `make` 타깃이 그것을 돌리는지 적는다(TASK-71).
다른 테스트 카드(TASK-72~77)는 이 지도에서 자기 경계의 빈틈을 메운다. 개요와 실행 방법은 [README](../README.md#테스트)에 있다.

<!--dot:test-boundaries-->
<p align="center"><img src="diagrams/test-boundaries.svg" alt="테스트 경계 지도 — 백엔드 도메인 코드에서 사용자 화면까지 13개 경계(B1~B13)와 경계별 테스트 층·make 타깃. 초록은 테스트가 두텁고, 파랑은 일부만, 빨강은 아직 없는 경계(담당 카드)"></p>
<!--/dot:test-boundaries-->

- 원본은 [`diagrams/test-boundaries.dot`](../diagrams/test-boundaries.dot)이다. 그림은 `make diagrams`로 다시 만든다.
- 지도와 실제 테스트가 어긋나지 않게 `make test`(repo_test, `TASK-71#4`)가 경계마다 `- 위치:` 줄의 glob이 실제 파일에 맞는지 본다.
  테스트가 아직 없는 경계는 `없음(카드 TASK-N)`으로 적는다. 테스트를 옮기거나 지우면 이 문서도 같이 고친다.

## 층(피라미드)과 make 타깃

| 층 | 백엔드(JUnit) | 프론트(vitest) | 타깃 | `make test`에 있나 |
|---|---|---|---|---|
| 단위 | 태그 없는 클래스(스프링·컨테이너 없음 — 서비스는 Mockito 가짜) 52클래스·639개 | 프로젝트 `unit`(lib·hooks·설정) 24파일 | `make test-unit` | 있다 |
| 슬라이스 | `@Tag("slice")` — `@WebMvcTest` 컨트롤러 슬라이스·`ApplicationContextRunner` 부분 컨텍스트·stub 서버 16클래스·168개 | 프로젝트 `slice`(페이지·컴포넌트 렌더 + MSW, 파일마다 axe 접근성 단언) 33파일 | `make test-slice` | 있다 |
| 통합 | `@Tag("integration")` = `@IntegrationTest`(전체 기동 + Testcontainers PostgreSQL·MinIO) 89클래스 + `@DataJpaTest` 저장소 슬라이스(컨테이너) 6클래스 = 95클래스·739개 | — | `make test-integration` | 있다 |
| 계약 | `@Tag("contract")` — 스펙 생성·`contract/openapi.json` 비교(`@IntegrationTest` 공유 컨텍스트) 4개 + 스펙 다듬기·오류 코드 스캔 규칙(단위) 10개 | 프로젝트 `contract`(생성 타입 신선도·오류 매핑·MSW 검사기) 3파일·14개 + 모든 MSW 응답·요청의 스펙 검사(`vitest.setup.ts`, unit·slice 안) | `make test-contract` | 있다(가볍다 — 아래) |
| E2E | Playwright chromium 8시나리오(로컬 스택) | | `make test-e2e` = `make e2e` | 없다(느리다) |
| 비기능 | 없음(TASK-77) | | `make test-nfr`(안내 후 0) | 없다 |
| 플랫폼 실측 | 없음(TASK-76) | | `make test-platform`(안내 후 0) | 없다 |
| 변이 | PIT — auth·security·글 서비스·첨부 서비스, 단위 층 테스트로(TASK-74) | Stryker — 핵심 lib 7개, lib 단위 테스트로(TASK-74) | `make test-mutation` | 없다(무겁다 — 아래 '변이 테스트') |
| 커버리지 하한 | JaCoCo LINE·BRANCH | vitest `coverage.thresholds` | `make test-coverage`(CI `coverage` job) | 없다 |

개수는 2026-12-09 VM 실행 기준이다(백엔드 전체 1546 = 639 + 168 + 739, TASK-72 전 888 = 127 + 65 + 696). 단위 + 슬라이스(807)가 통합(739)보다 많다(TASK-72#4). 셸·인프라 스위트(`scripts/test/*_test.sh`, Terraform test)는 층 타깃이 아니라 `make test`가 돌린다.

**`make test`는 그대로다(TASK-71#B1).** 커밋 훅이 부르는 `make test`는 지금까지의 전체 집합(셸 스위트·Terraform·백엔드 전체·프론트 전체)을 그대로 돌리고,
층 필터·커버리지·E2E·비기능 같은 무거운 층을 더하지 않는다(8GB 맥·5GB VM). 무거운 층은 위의 별도 타깃으로만 돈다.
층 타깃은 맥에서 실행하면 다른 테스트 타깃처럼 개발 VM 안에서 돈다(`vm_proxy_if_mac`). 돌릴 것이 없는 자리표시 층은 VM 으로 넘기지 않는다.
계약 층(TASK-73)은 무거운 층이 아니라 `make test`에 이미 들어 있다: 스펙 테스트는 다른 통합 테스트와 같은 `@IntegrationTest` 컨텍스트를 쓰고(새로 띄우지 않는다),
프론트 검사는 원래 돌던 vitest 전체 안에서 MSW 이벤트로 돈다. 그래서 커밋 때 백엔드·프론트 계약 어긋남이 잡힌다. `make test-contract`는 그 부분만 따로 돈다.

## 층 나누기 규칙

- **백엔드 — JUnit 5 `@Tag`.** `@IntegrationTest` 메타 애너테이션이 `@Tag("integration")`을 달아, 통합 테스트 89클래스는 파일을 고치지 않고 통합 층이 된다.
  부분 컨텍스트(`ApplicationContextRunner`)나 stub 서버(WireMock)만 쓰는 클래스에는 `@Tag("slice")`를 직접 단다. 둘 다 아니면 단위다.
  `./gradlew test -PtestLayer=unit|slice|integration|contract`가 태그를 고른다(`unit` = slice·integration 제외). 속성이 없으면 전체다.
  - `@Tag("contract")`는 층 태그에 덧붙이는 표시다(TASK-73): `OpenApiContractTest`는 `@IntegrationTest`라 통합 층에도, `OpenApiContractRulesTest`는 스프링 없는 단위라 단위 층에도 든다.
  - 이름 규칙(`*IT`·패키지) 대신 태그를 고른 이유: 통합 테스트가 이미 `@IntegrationTest` 하나로 모여 있어 한 줄로 끝나고, 클래스 이름·위치를 바꾸지 않는다.
  - 태그를 빠뜨린 스프링 테스트가 단위 층에 섞이지 않게 `test_layers_test`(TASK-71#2)가 소스를 본다: `@IntegrationTest`·`@SpringBootTest`면 통합,
    `ApplicationContextRunner`·WireMock·`@WebMvcTest`를 쓰면 `@Tag("slice")`, 나머지는 층 태그 없음.
  - `@DataJpaTest` 저장소 슬라이스는 전체 기동은 아니지만 PostgreSQL 컨테이너를 띄우므로 지킴이 규칙대로 `@Tag("integration")`이다(통합 층에서 센다).
    클래스마다 `@DirtiesContext(AFTER_CLASS)`로 컨텍스트와 컨테이너를 닫는다 — 컨텍스트 캐시에 남으면 5GB VM 에서 시간 민감 통합 테스트가 흔들렸다(TASK-72 실측).
- **프론트 — vitest `projects`.** `frontend/vitest.config.mts`의 `unit`(`src/lib/**`·`src/hooks/**`·`src/*.test.*`), `slice`(`src/app/**`·`src/components/**`), `contract`(`src/contract/**`, TASK-73).
  `npm test`는 모두 돌고, `npm test -- --project unit`이 하나만 고른다. `test_layers_test`가 모든 테스트 파일이 한 프로젝트에만 드는지 본다.
  - 루트에 `include`를 두지 않는다 — `extends: true`가 루트 `include`를 프로젝트 `include`에 더해 모든 파일이 두 프로젝트에 다 들었다(TASK-71 실측).
  - 페이지·컴포넌트 테스트는 MSW 로 API 를 흉내 내고 jsdom 에 렌더하는 "화면 단위"라 슬라이스로 본다. 실제 백엔드와는 붙지 않는다(그것은 B6 계약·B9 E2E).

## 경계

### B1. 백엔드 도메인·서비스 단위
- 건너는 것: 메서드 호출 — 순수 도메인 규칙(닉네임·태그 이름·전화번호 정규화·JWT 서명·OAuth 사용자 정보 매핑·오류 코드 변환).
- 테스트 종류: JUnit 단위(스프링·컨테이너 없음, 태그 없음).
- 위치: `backend/src/test/java/com/example/board/auth/oauth/*UserInfoMapperTest.java` · `backend/src/test/java/com/example/board/auth/{jwt,local,identity}/*Test.java` · `backend/src/test/java/com/example/board/{tag,sms}/*NamesTest.java` · `backend/src/test/java/com/example/board/common/{DbErrors,CaseInsensitiveEnumConverter,ValidationMessage}Test.java` · `backend/src/test/java/com/example/board/{post,comment,tag}/*ServiceTest.java` · `backend/src/test/java/com/example/board/{admin,attachment,retention,security,common}/*UnitTest.java` · `backend/src/test/java/com/example/board/auth/{phone,token}/*Test.java` · `backend/src/test/java/com/example/board/common/{PropertiesRules,RequestValidationRules,RateLimiter}UnitTest.java`
- make 타깃: `make test-unit`
- 현황·빈틈: 52클래스·639개(TASK-72). 서비스(post·comment·like·tag·attachment·admin·auth·retention)마다 저장소·시계·저장소 클라이언트를 Mockito 가짜로 두고 권한·상태·경계값·오류 분기를 본다.
  설정 레코드·요청 검증·한도기·OAuth 실패 처리도 경계값 표로 단위에 있다. 실제 SQL 의미·트랜잭션 경합은 B3 가 맡는다.

### B2. 백엔드 HTTP·보안 필터
- 건너는 것: HTTP 요청 → 필터 체인(CSRF·세션·Bearer JWT·역할 재확인·클라이언트 IP) → 컨트롤러 → JSON 오류 계약.
- 테스트 종류: `@WebMvcTest` 슬라이스(컨트롤러별 요청 검증·오류 계약·상태 코드·CSRF), 통합(실제 포트 + MockMvc 없는 HTTP, 보안 매트릭스), 단위(필터·IP 해석·JSON 오류).
- 위치: `backend/src/test/java/com/example/board/security/*Test.java` · `backend/src/test/java/com/example/board/admin/AdminSecurityMatrixTest.java` · `backend/src/test/java/com/example/board/common/{ErrorContract,ParameterError,PagingLimit,RequestBodyLimit,RequestBodyStrictness}Test.java` · `backend/src/test/java/com/example/board/**/*SliceTest.java` · `backend/src/test/java/com/example/board/auth/*WebMvcTest.java`
- make 타깃: `make test-slice` · `make test-integration` · `make test-unit`
- 현황·빈틈: 경로·역할 매트릭스는 통합으로 두텁다. 컨트롤러 슬라이스(TASK-72)는 모두 운영 SecurityConfig 체인을 그대로 올린다(`support/SecuritySliceConfiguration`·`SecuritySliceSupport` —
  CurrentUserFilter·정지/step-up 쓰기 필터·Bearer·CSRF 쿠키 더블 서브밋). Spring Session JDBC·SessionLoginRecheckFilter 의 실제 세션 저장소와의 관계는 통합이 계속 맡는다.

### B3. 영속성 (PostgreSQL·Flyway·락)
- 건너는 것: JPA·JDBC SQL, Flyway 마이그레이션(스키마·pg_trgm), 행 잠금·ShedLock, DB 오류·타임아웃.
- 테스트 종류: 통합(Testcontainers PostgreSQL 18, 동시성 경합 테스트 포함), `@DataJpaTest` 저장소 슬라이스(같은 이미지 컨테이너, Flyway 스키마 — 층은 통합).
- 위치: `backend/src/test/java/com/example/board/{post,user}/*SchemaTest.java` · `backend/src/test/java/com/example/board/common/{MigrationJob,SchedulerLock,DbFailure,DbTimeoutDefaults,PgTrgmFailureAnalyzer,SqlErrorLogPrivacy}Test.java` · `backend/src/test/java/com/example/board/**/*RaceTest.java` · `backend/src/test/java/com/example/board/post/PostLikeVisibilityLockTest.java` · `backend/src/test/java/com/example/board/**/*JpaTest.java`
- make 타깃: `make test-integration`
- 현황·빈틈: 실제 PostgreSQL 로 두텁다. 저장소 쿼리(검색·정렬·잠금·제약)는 `@DataJpaTest` 6클래스가 전체 기동 없이 본다(TASK-72). 컨테이너를 띄우므로 통합 층이다.

### B4. 객체 저장소 (MinIO)
- 건너는 것: S3 presigned PUT·HeadObject·태그·삭제(첨부 이미지), 저장소 실패·타임아웃, 고아·대기 첨부 정리.
- 테스트 종류: 통합(Testcontainers MinIO), 슬라이스(S3 클라이언트 타임아웃·업로드 설정 — 부분 컨텍스트).
- 위치: `backend/src/test/java/com/example/board/attachment/*Test.java`
- make 타깃: `make test-integration` · `make test-slice`
- 현황·빈틈: MinIO 로 실제 S3 프로토콜을 지난다. 실제 AWS S3·CloudFront 의 권한·CORS 는 배포 후에만 보인다(B13).

### B5. 외부 OAuth·SMS
- 건너는 것: OAuth 제공자(토큰·userinfo·JWKS — Google·GitHub·Naver·Kakao·Cognito), SMS 발송(AWS End User Messaging).
- 테스트 종류: 통합(WireMock 제공자 stub, 메모리 SMS 수신함), 슬라이스(HTTP 클라이언트 타임아웃), 단위(사용자 정보 매핑).
- 위치: `backend/src/test/java/com/example/board/auth/oauth/*Test.java` · `backend/src/test/java/com/example/board/sms/*Test.java` · `backend/src/test/java/com/example/board/auth/phone/*Test.java` · `backend/src/test/java/com/example/board/support/OAuthProviderStub.java`
- make 타깃: `make test-integration` · `make test-slice` · `make test-unit`
- 현황·빈틈: 모두 stub 이다 — 실제 제공자의 응답 형식이 바뀌면 잡지 못한다(수동 확인: docs/oauth-setup.md·docs/sms-setup.md).

### B6. 백엔드↔프론트 API 계약
- 건너는 것: JSON 요청·응답 모양, 오류 코드, 쿠키·CSRF 헤더 — 백엔드 컨트롤러와 프론트 `src/lib/*.ts` 사이.
- 테스트 종류: 계약 테스트(TASK-73) — 백엔드가 springdoc 으로 OpenAPI 스펙을 만들어 커밋된 `contract/openapi.json`과 비교(다르면 실패, `make contract-update` 안내),
  프론트는 그 스펙에서 openapi-typescript 로 만든 타입 파일의 신선도, 오류 문장 표와 스펙 오류 코드 목록의 일치, 모든 MSW 응답(성공·오류 본문)과 api.ts 요청(경로·메서드·쿼리 이름·본문)을 ajv 로 스펙 검증.
  백엔드 통합 테스트는 앱이 실제로 내보낸 모든 `/api` 응답을 같은 스펙으로 검사한다(`ContractResponseFilter` — 위반은 그 테스트 실패). 프론트 전체 실행 끝에는 어떤 테스트도 모의하지 않은 스펙 연산을 알린다(`contract-ops-reporter`, 예외는 이유와 함께 `UNMOCKED_OPERATIONS`).
- 위치: `backend/src/test/java/com/example/board/contract/*Test.java` · `backend/src/test/java/com/example/board/support/ContractResponseFilter.java` · `frontend/src/contract/*.test.ts` · `frontend/src/test/contract*.ts` · `contract/openapi.json`
- make 타깃: `make test-contract` · `make contract-update` · `make test`
- 현황·빈틈: 스펙은 springdoc 이 보는 것(컨트롤러 시그니처·Bean Validation)과 다듬기 규칙(응답 필드 모두 필수, 손으로 적은 null 필드 목록, 소스 스캔 오류 코드)만 담는다.
  어느 엔드포인트가 어떤 오류 코드를 내는지, 정렬 순서·페이지 계산 같은 의미는 계약이 못 잡는다(통합·E2E 몫). `Map` 을 돌려주는 엔드포인트(`/auth/login` 등)는 `object` 로만 나온다.
  생성 파일 `contract/openapi.json`·`frontend/src/lib/api-schema.gen.ts`는 손으로 고치지 않으므로 소스 헤더 대상에서 뺀다(`.source-header.json` exclude — JSON 은 주석을 못 담고, 생성 타입은 다시 만들 때 덮인다).

### B7. 프론트 단위 (lib·hooks)
- 건너는 것: 함수·훅 호출 — API 클라이언트(fetch·CSRF·재시도), 인증 상태, 임시 저장, 태그·업로드 규칙, next.config.
- 테스트 종류: vitest 프로젝트 `unit`(jsdom, 일부 MSW).
- 위치: `frontend/src/lib/*.test.ts` · `frontend/src/hooks/*.test.tsx` · `frontend/src/next-config.test.ts`
- make 타깃: `make test-unit`
- 현황·빈틈: 24파일(TASK-74). `src/lib`·`src/hooks`의 모든 모듈(생성 타입 `api-schema.gen.ts` 제외)에 같은 이름의 단위 테스트(`<이름>.test.ts·.tsx`)가 있다(`test_layers_test`가 본다) — 훅은 `renderHook` + MSW, 경계값·오류 분기 표.
  핵심 lib 7개는 변이 테스트(`make test-mutation`, Stryker)가 단언의 세기를 잰다. 분기 커버리지는 아래 커버리지 하한 절.

### B8. 프론트 페이지·컴포넌트
- 건너는 것: 사용자 입력(Testing Library) → React 화면 → fetch(MSW 가 받는다) → 화면 갱신·라우팅.
- 테스트 종류: vitest 프로젝트 `slice`(jsdom 렌더 + MSW).
- 위치: `frontend/src/app/**/*.test.tsx` · `frontend/src/components/**/*.test.tsx`
- make 타깃: `make test-slice`
- 현황·빈틈: 33파일로 두텁다. 모든 파일이 대표 상태(빈 폼·오류·대화상자·배너)에서 axe-core 로 접근성 위반 0 을 단언한다(`src/test/a11y.ts`의 `expectNoA11yViolations`, TASK-74).
  레이아웃 공통 컴포넌트(머리글·배너)와 관리 공통 컴포넌트는 `a11y-axe.test.tsx`가 따로 본다. 모든 slice 파일·모든 `page.tsx`가 axe 단언에 들었는지는 `test_layers_test`가 본다.
  jsdom 이라 색 대비·초점 표시·확대·실제 화면 낭독기는 보지 못한다(B13).

### B9. 브라우저 E2E
- 건너는 것: 실제 브라우저 → next dev → 실제 백엔드 → PostgreSQL·MinIO(전 구간).
- 테스트 종류: Playwright(chromium, 직렬 시나리오), 격리된 compose 스택.
- 위치: `frontend/e2e/*.spec.ts`
- make 타깃: `make test-e2e` · `make e2e`
- 현황·빈틈: 8시나리오, chromium 하나, CI 밖(로컬·VM 에서만). 아래 사용자 여정 중 빈 곳·여러 브라우저·k3s 대상은 TASK-75.

### B10. 빌드·이미지
- 건너는 것: 소스 → bootJar·백엔드 이미지(Dockerfile, arm64)·프론트 정적 export(`out/`) → ECR·S3.
- 테스트 종류: 셸 스위트(배포 스크립트 DRY_RUN·가짜 docker/aws·shellcheck·actionlint), CI 의 bootJar·`npm run build`.
- 위치: `scripts/test/deploy_test.sh` · `scripts/test/tools_test.sh`
- make 타깃: `make test`
- 현황·빈틈: 이미지를 실제로 띄워 health UP 을 보는 테스트가 없다 — TASK-76(`make test-platform`).

### B11. 인프라 코드 (Terraform·k8s 매니페스트)
- 건너는 것: Terraform 모듈·루트 스택(AWS 리소스), kustomize 매니페스트(k3s), CloudFront Function, 비용 상한.
- 테스트 종류: `terraform test`(mock_provider, 오프라인)·validate·fmt, kubeconform 스키마 검증·예산, CloudFront Function Node 실행, Infracost 상한.
- 위치: `infra/**/*.tftest.hcl` · `scripts/test/{k8s,platform,cost}_test.sh` · `scripts/test/cf_function_test.mjs`
- make 타깃: `make test`
- 현황·빈틈: 정적 검사로 두텁다. 실제 apply 결과는 보지 않는다(비용·권한 — 유저 몫).

### B12. 플랫폼·런타임 (VM·k3s)
- 건너는 것: 맥 → Rocky 개발 VM(UTM·ssh·rsync) → k3s 설치·프로필·Pod 기동 → ServiceLB·Traefik.
- 테스트 종류: 셸 스위트(가짜 utmctl·ssh·systemctl·k3s·kubectl), 실측은 수동 `make k8s-smoke`.
- 위치: `scripts/test/vm_test.sh` · `scripts/test/k8s_test.sh`
- make 타깃: `make test` · `make k8s-smoke` · `make test-platform`
- 현황·빈틈: 절차는 가짜 명령으로 고정돼 있지만 실제 k3s 위 기동·스모크는 자동이 아니다 — TASK-76.

### B13. 비기능·배포 후 (보안·성능·접근성·스모크)
- 건너는 것: 운영 URL(CloudFront → S3·EC2) — 응답 시간·오류율, 보안 헤더·취약점, 접근성, 배포 직후 동작.
- 테스트 종류: 배포 스모크(읽기 전용, 수동 `make smoke`), 운영 안전 설정 검사(백엔드 기동 시). 접근성은 jsdom 에서 axe 로 구조 규칙만(B8) — 실제 브라우저 검사는 없다. 부하·DAST 는 없다.
- 위치: `scripts/test/smoke_test.sh` · `backend/src/test/java/com/example/board/security/ProductionSafetyCheckTest.java`
- make 타깃: `make test-nfr` · `make smoke`
- 현황·빈틈: 부하(k6)·DAST(ZAP)·배포 후 자동 확인 — TASK-77. 자동 접근성은 TASK-74 가 jsdom axe(B8)로 이름·역할·레이블·aria·중복 id 를 덮었지만,
  색 대비(color-contrast)·초점 표시·확대·실제 화면 낭독기는 실제 브라우저가 있어야 해서 빈틈이다(Playwright + axe — TASK-75·77).

## 커버리지 하한

`make test-coverage`가 백엔드 전체 테스트(JaCoCo)와 프론트 전체 테스트(vitest v8)를 커버리지와 함께 돌리고 하한 미만이면 실패한다. CI 는 `coverage` job 이 같은 타깃을 돈다.
하한 값의 기준은 Sonar CI 게이트(`scripts/_sonar.sh`의 `board-ci-* coverage`)다. Sonar 의 `coverage`는 줄·분기를 합친 한 숫자라, 여기서는 줄·분기에 각각 건다.

| | Sonar 게이트 | 실측(VM — 백엔드 2026-12-09, 프론트 2026-12-10) | 하한 | 빈틈·래칫 |
|---|---|---|---|---|
| 백엔드 LINE | 88 | 97.30% (3209/3298) | 0.88 | — (TASK-71 때 94.69%) |
| 백엔드 BRANCH | 88 | 91.53% (1404/1534) | **0.91**(floor 규칙) | 래칫 — 게이트 88 을 넘었다(TASK-71 때 83.25% → floor 0.82). floor 가 게이트 위라 떨어지지 않게 묶는다 |
| 백엔드 Sonar 합산 | 88 | — (TASK-72 뒤 다시 재지 않았다, TASK-71 때 91.06%) | (Sonar) | — |
| 프론트 lines | 92 | 95.81% (1788/1866, 2026-12-10) | 92 | — |
| 프론트 branches | 92 | 93.63% (1500/1602, 2026-12-24) | **93**(floor 규칙) | 래칫 — TASK-74 lib·hooks 단위 확대로 게이트 92 를 넘었다(TASK-71 때 91.87% → floor 91 빈틈, TASK-73 의 테스트 도우미가 더해진 직후 91.16%). floor 가 게이트 위라 떨어지지 않게 묶는다 |
| 프론트 Sonar 합산 | 92 | — (TASK-74 뒤 다시 재지 않았다, TASK-71 때 94.47%) | (Sonar) | — |

- **floor 규칙.** floor 값은 실측(%)에서 0.5%p 여유를 뺀 뒤 정수 %로 내린다. 동시성 테스트가 분기 한두 개를
  흔들어도 CI `coverage` job(ci.yml → deploy.yml 이 재사용)이 빨개지지 않게 하려는 여유다. 게이트에 못 미치는 floor 는 **빈틈**(게이트보다 낮춘 하한)이고,
  게이트를 넘은 지표에 둔 floor 는 **래칫**(게이트보다 높인 하한 — 다시 떨어지지 않게 묶는다)이다. 백엔드 BRANCH 는 TASK-72 로 빈틈(0.82)에서 래칫(0.91)이, 프론트 branches 는 TASK-74 로 빈틈(91)에서 래칫(93)이 됐다.
  `test_layers_test`(TASK-71#3)가 규칙·문서·설정이 같은지와, floor 가 게이트 아래면 빈틈·위면 래칫이 이 절에 적혀 있는지 본다.
- `make sonar-scan`은 프론트 하한을 끄고(`--coverage.thresholds.lines=0 --coverage.thresholds.branches=0`) 돈다 — 백엔드도 거기서는
  `jacocoTestCoverageVerification`을 부르지 않는다. 커버리지가 떨어져도 분석은 올라가고 판정은 Sonar 게이트가 한다.
- 하한은 `backend/build.gradle.kts`(`coverageGate`·`coverageFloor`)와 `frontend/vitest.config.mts`(`COVERAGE_GATE`·`thresholds`)에 있고,
  `test_layers_test`(TASK-71#3)가 게이트 값이 Sonar 게이트와 같은지 본다. Sonar 게이트는 낮추지 않는다.
- 하한을 일부러 올려 검사가 살아 있는지 본다: `./gradlew -Pcoverage jacocoTestCoverageVerification -PcoverageMinimum=0.99`(올리기만 된다),
  `npx vitest run --coverage --coverage.thresholds.lines=99`. 둘 다 실패해야 한다(TASK-71 노트).
- 커버리지는 단언의 질을 보지 않는다 — 변이 테스트(TASK-74, `make test-mutation`, 아래 절)가 보완한다.

## 변이 테스트

`make test-mutation`(TASK-74)이 백엔드 PIT 와 프론트 Stryker 를 차례로 돌려 변이 점수(죽은 변이 / 만든 변이)를 출력하고, 하한 미만이면 실패한다.
무거워서 `make test`(커밋 훅)에는 없다(TASK-71#B1, `test_layers_test`가 확인). 5GB VM 기준으로 대상을 좁히고 병렬을 2로 묶는다.

| 도구 | 대상 | 실측 | 하한 |
|---|---|---|---|
| PIT | `auth.*`·`security.*`·`post.PostService*`·`attachment.AttachmentService*`(설정·컨트롤러·요청/응답·저장소·예외 제외), 단위 층 테스트 265클래스 | 84.47% (593/702, 2026-12-10 VM, 396초, VM 사용 메모리 최고 2747MB) | **82** |
| Stryker | `src/lib/{api,auth,errors,board-query,uploads,drafts,tags}.ts`, lib 단위 테스트(`vitest.mutation.config.mts`) | 87.32% (826/946, 2026-12-24 VM, 994초, VM 사용 메모리 최고 1750MB) | **85** |

- **하한 규칙.** 실측 점수(%)를 정수로 내린 뒤 2점 뺀다 — 타임아웃 변이로 한두 점 흔들려도 빨개지지 않게. 값은 `backend/build.gradle.kts`(`mutationThreshold`)와
  `frontend/stryker.config.mjs`(`thresholds.break`)에 있고 `test_layers_test`(TASK-74#3)가 이 표와 같은지 본다.
- PIT 는 `excludedGroups = slice, integration`으로 단위 층 테스트만 돈다(변이마다 스프링·컨테이너를 띄우지 않는다). 컨트롤러·보안 체인은 슬라이스·통합이 덮으므로
  여기서 생존으로 세지 않게 대상에서 뺐다. PIT 의 '커버리지 없음' 변이 75개는 점수에 들어 있다(test strength 95%).
- Stryker 는 lib 단위 테스트만 돈다 — 페이지 렌더 테스트가 죽이는 변이도 생존으로 센다(점수는 lib 단위 테스트의 세기).

## 사용자 여정

TASK-75(E2E 확대)가 이 목록을 시나리오로 옮긴다. "E2E"는 지금 `frontend/e2e/smoke.spec.ts`에 있는지, "아래 층"은 E2E 가 없을 때 그 여정을 덮는 테스트다.

- J1 LOCAL 가입 → 로그아웃 → 로그인. E2E: 있음. 아래 층: `SignupTest`·`LoginTest`, `signup.test.tsx`·`login.test.tsx`.
- J2 소셜 로그인(OAuth) 첫 로그인 → 계정 생성, 콜백 오류 안내. E2E: 없음(제공자 stub 필요). 아래 층: `OAuth2LoginTest`·`NaverKakaoLoginTest`, `callback.test.tsx`.
- J3 휴대폰 OTP 로그인, 민감 작업 전 휴대폰 재확인(step-up). E2E: OTP 로그인만. 아래 층: `PhoneVerifyTest`·`PhoneStepUpTest`, `step-up.test.tsx`.
- J4 계정 화면에서 로그인 수단 연결·해제(마지막 수단 해제 거부). E2E: 없음. 아래 층: `IdentityLinkTest`, `account.test.tsx`.
- J5 글쓰기: 카테고리·태그·이미지 첨부 → 등록, 작성 중 임시 저장·이탈 경고. E2E: 등록·첨부만. 아래 층: `PostWriteTest`·`AttachmentFlowTest`, `post-editor.test.tsx`·`session-draft.test.tsx`.
- J6 글 수정(동시 수정 충돌 안내)·삭제(확인 창). E2E: 삭제만. 아래 층: `PostConcurrentModificationTest`, `editor-errors.test.tsx`.
- J7 목록·태그·검색·인기순 정렬·페이지 이동. E2E: 목록·태그·검색. 아래 층: `PostSearchTest`·`PostPopularSortTest`, `post-list.test.tsx`.
- J8 글 보기 → 좋아요(실패 시 되돌림)·댓글. E2E: 있음. 아래 층: `PostLikeTest`·`CommentApiTest`, `like-rollback.test.tsx`.
- J9 남의 글: 수정·삭제 버튼 없음, API 403. E2E: 있음. 아래 층: `AuthorizationTest`, `post-permissions.test.tsx`.
- J10 관리자: 사용자 정지 → 그 사용자 다음 쓰기·로그인 거부, 세션 폐기, 카테고리·글 관리. E2E: 정지만. 아래 층: `AdminUserApiTest`·`AdminCategoryApiTest`·`AdminPostApiTest`, `admin.test.tsx`.
- J11 세션 만료·토큰 갱신·오프라인·서버 오류 화면. E2E: 없음. 아래 층: `RefreshTest`·`ExpiredBearerTest`, `session-expiry.test.tsx`·`offline.test.tsx`·`error-pages.test.tsx`.
- J12 운영 URL 첫 화면·API health·정적 페이지 경로(CloudFront). E2E: 없음(배포 후). 아래 층: `smoke_test.sh`(수동 `make smoke`), `cf_function_test.mjs`.
