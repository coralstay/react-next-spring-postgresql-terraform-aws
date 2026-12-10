---
id: TASK-73
title: '[테스트] 백엔드↔프론트 API 계약 테스트(OpenAPI)'
status: In Progress
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-12-10T12:52:00Z'
labels:
  - test
  - contract
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 목표
가장 큰 빈칸: 프론트의 MSW 모의는 손으로 써서 백엔드가 필드·오류 코드를 바꿔도 양쪽 테스트가 모두 통과한다.

## 도구 선택 (4절)
- springdoc-openapi(백엔드 스펙 생성) + openapi-typescript(프론트 타입) + MSW 응답 스키마 검증
  - [왜] 계약을 한 곳(백엔드 코드)에서 만들고 양쪽이 그 스펙에 묶여야 어긋남이 테스트에서 터진다. Pact 는 브로커·양방향 기록이 필요해 1인 모노레포에 과하다.
  - [동작] 백엔드 테스트가 /v3/api-docs 를 파일(contract/openapi.json)로 쓰고 커밋된 것과 다르면 실패 → 프론트는 그 스펙에서 타입 생성, MSW 핸들러 응답과 api.ts 요청을 스펙으로 검증.
  - [확인] 필드 하나를 바꾸는 변이로 계약 테스트가 실패하는지 고정.
  - [한계] 스펙에 없는 의미(예: 정렬 순서)는 계약이 못 잡는다 → E2E·통합이 맡는다.

## 근거
- 2026-11-30 유저 지시: "시스템 경계면을 나누고 그 경계면들에 대해 모든 테스트를 진행해 테스트 피라미드 적용 — 모든 코드부터 유저에게 닿는 순간까지", 도구·저장소 선택은 [왜][동작][확인][한계] 4절로 기록.
- 현황 조사(2026-11-30, 문서 '게시판 플랫폼 프로젝트 한눈에 보기' [확인] 절): 백엔드 888(단위 약 134 · 전체 기동 통합 약 90클래스), 프론트 vitest 577, E2E 8(CI 밖), 셸·인프라 약 700, 계약 테스트 0, 비기능·배포 후 자동 검사 0 — 마름모꼴.
- 메모리: 8GB 맥·5GB VM. 무거운 검사(변이·DAST·부하)는 커밋 훅 make test 에 넣지 않고 별도 make 타깃으로 둔다.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 백엔드가 OpenAPI 스펙을 생성하고 커밋된 contract/openapi.json 과 다르면 테스트가 실패한다
- [x] #2 프론트 API 클라이언트 타입이 스펙에서 생성되고, 생성물이 낡으면 테스트가 실패한다
- [x] #3 프론트 MSW 핸들러의 모든 응답이 스펙 스키마(성공·오류 본문)로 검증되고 어긋나면 실패한다
- [x] #4 오류 계약(ErrorContract 코드 목록)이 스펙에 포함되고 프론트 오류 매핑이 그 목록과 일치한다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 필드 변경 변이로 계약 테스트가 실패하는 출력을 노트에 첨부
- [x] #2 make test(VM) 녹색 요약을 노트에 첨부
- [x] #3 독립 리뷰 서브에이전트 지적 반영
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저 지시.
### Objective
계약 테스트 0, MSW 수기.
### Assessment
스펙 생성 → 양쪽 검증이 가장 가벼운 계약 방식.
### Plan
1. springdoc 스펙 생성·고정 2. 프론트 타입 생성 3. MSW 응답 검증 4. 오류 코드 일치
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 구현 노트 (2026-12-10, 서브에이전트)

### 도구 선택
- **springdoc-openapi 3.2.0** (`springdoc-openapi-starter-webmvc-api`, testImplementation) + `swagger-annotations-jakarta:2.2.55`(compileOnly)
  - [왜] 3.x 가 Boot 4 줄이다. 3.2.0 은 parent 가 Boot 4.1.2 로 빌드된 마지막 판(3.2.1 부터 4.2.0) — 프로젝트 Boot 4.1.1·Java 25 와 같은 마이너. 테스트에만 둬서 운영 앱에 /v3/api-docs 를 열지 않는다.
  - [동작] `OpenApiContractTest`(@IntegrationTest 공유 컨텍스트 + @Tag("contract"))가 `OpenApiWebMvcResource.openapiJson` → `OpenApiContract.shape`(servers 제거·info 고정, `ErrorCode` enum = main 소스 스캔, `ErrorResponse`, 모든 연산 default 오류 응답, 응답 스키마 필드 전부 필수·null 목록만 null·모르는 필드 금지, 요청 스키마 선택 필드 null 허용) → 키 정렬 직렬화 → `contract/openapi.json` 과 바이트 비교. 다르면 `make contract-update` 안내 + 첫 차이 줄.
  - [확인] 백엔드 계약 14개(OpenApiContractTest 4 + OpenApiContractRulesTest 10), 아래 변이 출력.
  - [한계] springdoc 이 못 보는 것: `ResponseEntity.created/accepted` 상태(→ main 에 `@ApiResponse` 3곳), `Map` 응답(object 로만), 레코드 null 가능성(→ 손으로 적은 `NULLABLE_RESPONSE_FIELDS`). 오류 코드는 소스 규칙 스캔이라 새 모양의 코드 생성은 놓칠 수 있다(풀지 못한 상수는 실패).
- **openapi-typescript 7.13.0** (정확한 버전 고정)
  - [왜] 스펙 → TS 타입 표준 도구, 3.1 지원. 버전이 바뀌면 출력이 바뀌므로 고정.
  - [동작] `src/contract/api-types.ts` 의 `renderApiTypes` 하나를 신선도 테스트와 `make contract-update`(CONTRACT_UPDATE=1)가 같이 쓴다 → `src/lib/api-schema.gen.ts`. api.ts 는 `ErrorResponse` 키·`satisfies BackendErrorCode`(unauthorized·step_up_required·csrf)로만 묶었다(클라이언트는 다시 쓰지 않음).
  - [확인] api-types.test.ts 3개, tsc --noEmit 0 오류.
  - [한계] vitest 는 타입 검사를 하지 않는다 — 생성 타입 ↔ 화면 타입(board.ts 등) 일치는 tsc 가 아니라 MSW 계약 검사가 본다.
- **ajv 8.20.0(Ajv2020) + ajv-formats 3.0.1** — MSW 응답·요청 검증
  - [왜] OpenAPI 3.1 = JSON Schema 2020-12 라 ajv 로 components 를 그대로 쓴다. openapi-response-validator 는 3.0 전용·유지보수 중단, openapi-backend 는 라우터·핸들러까지 들고 와 과하다.
  - [동작] `src/test/contract.ts` 를 `vitest.setup.ts` 가 모든 테스트의 MSW 서버에 건다(request:start 본문 복제, response:mocked 응답 복제) → /api 아래 요청: 경로 템플릿·메서드·쿼리 이름·필수 쿼리·요청 본문(2xx 로 받은 요청만), 응답: 선언된 상태(4xx·5xx 는 default=ErrorResponse)·JSON 본문 → 위반이 있으면 afterEach 에서 그 테스트 실패. 가짜 경로 목록(`/a`·`/gw` 등, 이유 기록)과 `x-contract-exempt` 헤더(일부러 비JSON 인 TASK-28#3 테스트 2곳)만 예외. Java `(?s)` 패턴은 JS s 플래그로 바꾼다.
  - [확인] msw-contract.test.ts 7개 + 프론트 전체 591개가 이 검사 아래 녹색.
  - [한계] 정렬·페이지 계산 같은 의미, 쿼리 값 형식, 헤더·쿠키는 보지 않는다. 엔드포인트별 오류 코드는 구분하지 않는다(전체 enum).

### 찾은 계약 어긋남
- **스펙(springdoc) 쪽 오류**: `POST /posts`·`POST /posts/{postId}/comments` 201, `POST /auth/phone/otp` 202 를 200 으로 적었다(ResponseEntity.created/accepted) → main 에 `@ApiResponse(responseCode, useReturnTypeSchema=true)` 문서용 애너테이션. 프론트 모의(201·202)가 맞았다.
- **스키마 이름 충돌**: `PostRequests.Create/Update` 와 `AdminCategoryRequests.Create/Update` 가 같은 이름이라 springdoc 이 한쪽 모양을 버렸다 → `@Schema(name)` 4곳 + 충돌 검사 테스트.
- **프론트 오류 매핑 빠짐(실제 drift)**: 백엔드 `cannot_revoke_self`·`cannot_revoke_admin`(세션 끊기 409)이 errors.ts 에 없었다 → error-codes.test.ts 가 실패 → 한국어 문장 2개 추가(사소해서 고침).
- **MSW 모의 어긋남(테스트 쪽)**: 없는 오류 코드 `internal`(→ `internal_error`, 2파일), 정지 응답에 `warnings` 빠짐(admin.test 2곳), OTP `challengeId` 가 UUID 가 아님(login·account), api.test.ts 의 실제 경로 모의가 `{id:1}`·`{items:[]}` 같은 조각 → 픽스처(makePost·pageOf)·유효 본문으로.
- 프론트 ↔ 백엔드 필드 이름·타입 어긋남은 없었다(모든 실제 경로 모의가 스펙 응답 스키마를 통과).

### 개수 (2026-12-10, VM)
- 백엔드 @Tag("contract") 14 (통합 4 + 단위 10). 프론트 contract 프로젝트 3파일 14개, 프론트 전체 44파일 591개(전부 계약 검사 아래).
- `make test-contract`(VM): BUILD SUCCESSFUL, vitest 591 passed, `==> make test-contract passed`.

### DoD #1 필드 변이 출력
- 백엔드 변이(VM 에서 `PostLikeService.LikeResponse(boolean liked …)` → `likedNow`, 되돌림):
```
FAILED: TASK-73#1 생성한 스펙이 커밋된 contract/openapi.json 과 같다 — 다르면 make contract-update 로 다시 만들라고 알린다
java.lang.AssertionError: contract/openapi.json 이 백엔드 코드와 다르다(API 계약이 바뀌었다) — make contract-update 로 다시 만들고(프론트 타입도 같이) 프론트 계약 테스트를 돌린 뒤 커밋한다. 생성본: backend/build/contract/openapi.json
  534행 커밋: "liked": {
  534행 생성: "likedNow": {
  540행 커밋: "liked"
  540행 생성: "likedNow"
```
- 프론트 변이(VM 에서 contract/openapi.json 의 PostDetail.likedByMe → likedByUser, 되돌림): like-rollback 3개·api-types 신선도 실패
```
FAIL slice src/app/posts/view/like-rollback.test.tsx > TASK-33#1 좋아요 롤백 > TASK-33#1 요청 중 재조회로 서버 값이 들어왔으면 …
Error: MSW 모의·요청이 API 계약(contract/openapi.json)과 다르다 — 모의를 스펙에 맞추거나, 백엔드가 바뀌었으면 make contract-update:
  GET /api/posts/1 → 200 응답 본문: / must have required property 'likedByUser'; / must NOT have additional properties (likedByMe)
FAIL contract src/contract/api-types.test.ts > TASK-73#2 커밋된 src/lib/api-schema.gen.ts 가 contract/openapi.json 에서 새로 만든 것과 같다(낡으면 make contract-update)
AssertionError: src/lib/api-schema.gen.ts 가 contract/openapi.json 과 다르다(낡았다) — make contract-update 로 다시 만든다
```

### 배선·결정
- `make test` 에 포함(TASK-71#B1 지킴): 스펙 테스트는 다른 통합 테스트와 같은 @IntegrationTest 컨텍스트(속성 추가: springdoc 범위 — support 패키지·/error 제외, 기본 응답 형식 JSON), 프론트 검사는 원래 돌던 vitest 안. 새 무거운 기동 없음.
- `make test-contract` = gradle `-PtestLayer=contract` + vitest 전체(MSW 검사가 unit·slice 안에 있어서). `make contract-update` = `scripts/contract.sh update`(맥이면 VM 에서 만든 두 파일을 ssh cat 으로 가져온다 — vm_ssh 를 조건문 밖에서 부르면 set -e 로 멈추던 것 고침).
- 생성 파일 `contract/openapi.json`·`frontend/src/lib/api-schema.gen.ts` 는 `.source-header.json` exclude — JSON 은 주석을 못 담고, 생성 타입은 다시 만들 때 덮인다(docs/test-boundaries.md B6 에도 기록). eslint 도 생성 타입 제외.
- 남은 것: DoD #3 독립 리뷰(서브에이전트 금지 지시로 이 실행에서는 하지 않음), 커밋.

### DoD #2 make test(VM) 녹색 요약 (2026-12-10)
셸 스위트(repo·source-header·deploy·tools·k8s·vm·platform·cost·sonar·test-layers 66) 모두 0 failed, Terraform test 전부 Success, 백엔드 ./gradlew test BUILD SUCCESSFUL, 프론트 vitest 44파일 591 passed, 끝 줄 `==> all tests passed`.
make test(VM) all tests passed

## 독립 리뷰 반영 (2026-12-10, DoD #3)
1. **MED 인증 응답 모양** — `/auth/login`·`/auth/phone/verify`·`/auth/step-up/local` 은 `@ApiResponse(@Content(@Schema(oneOf = {UserSummary, TokenResponse})))`, `/auth/csrf` 는 `@SchemaProperty(headerName·cookieName)`(문서용 애너테이션만). 인라인 2xx 객체도 응답 규칙(전부 필수·모르는 필드 금지). 규칙 테스트 `untypedResponses`: 2xx JSON 스키마에 properties·$ref(또는 그런 것의 oneOf·배열)가 없으면 실패 — 예외 없음(실제 스펙 0건). api.test.ts 의 `{}`·`{id:1}` 모의가 이 새 스키마에 걸려 고쳤다(CSRF_BODY·ME).
2. **MED 실제 응답 검증** — `support/ContractResponseFilter`(가장 바깥 서블릿 필터, ContentCachingResponseWrapper) + `contract/ContractResponseValidator`(networknt json-schema-validator **3.0.9**, Jackson 3 줄, (메서드·경로·상태) 키로 컴파일 캐시) + `support/ContractViolationsExtension`(@IntegrationTest 에 @ExtendWith, afterEach 에 위반이면 그 테스트 실패). /test/**·3xx·스펙 밖 성공 응답은 보지 않고, 스펙 밖 경로의 4xx·5xx 는 ErrorResponse 로 본다.
   - [왜] 클라이언트가 여러 가지라 서버 쪽 필터 하나가 모든 요청을 덮는다. [확인] ContractResponseValidatorTest 5개·ContractResponseFilterTest 1개, 통합 747개가 이 검사 아래 돈다. [한계] 체인 밖으로 던져진 예외·sendError 의 오류 본문은 보지 않는다.
   - 결과: 실제 응답 ↔ 스펙 불일치 **0건** — `NULLABLE_RESPONSE_FIELDS` 가 실제 응답으로 확인됐다. 처음 돌릴 때 걸린 1건(RequestBodyLimitTest chunked form 413 을 필터가 200 으로 봄)은 필터 버그였다(체인이 예외로 끝나면 상태가 밖에서 정해진다) → 예외로 끝난 응답은 건너뛴다.
3. **MED 모의 없는 연산** — `installContractChecks` 가 (메서드, 경로 템플릿)을 모으고 vitest.setup.ts 가 파일마다 기록, `src/test/contract-ops-reporter.ts`(vitest reporter)가 전체 실행 끝에 "스펙 연산 − 모의된 연산 − UNMOCKED_OPERATIONS" 와 낡은 예외를 세어 있으면 종료 코드 1(일부 파일만 돈 실행은 건너뜀). 규칙: 프론트가 부르지 않는 연산만 이유와 함께 예외 — `POST /auth/token/refresh`(Bearer 전용), `GET /me/identities/link/{provider}`(location 이동 302). 지금 모의 없는 연산 0. 변이 확인: 예외에 `GET /bogus` 를 넣은 전체 실행은 `[contract] … 낡은 예외(이미 모의됨·스펙에 없음): GET /bogus` 와 rc=1. 픽스처(CATEGORIES·makeSummary·makePost·makeComment·태그)는 생성 타입을 `satisfies`.
4. **LOW 순서 의존** — CsrfToken 무시를 TestFixturesConfiguration 정적 초기화로 옮겼다(컨텍스트·springdoc 캐시보다 먼저). OpenApiContractTest 의 @BeforeAll 삭제.
5. **LOW operationId** — `shape()` 가 메서드+경로로 다시 짓는다(GET /posts/{id} → getPostsById). 테스트: 겹치지 않고 `_\d` 없음. make contract-update 로 스펙·생성 타입 다시 만듦.
6. **LOW OAuth 콜백 코드** — 스펙에 `OAuthCallbackErrorCode`(30개): 백엔드 소스 스캔(loginFailed·linkFailed·new OAuth2Error 인자 + 실패 핸들러 GENERIC), Spring `OAuth2ErrorCodes` 리플렉션, Spring 내부 코드 7개(코드 → 클래스, 클래스 바이트에 그 문자열이 없으면 실패). 프론트 수동 목록은 OIDC 제공자 코드 3개(login_required·consent_required·interaction_required)만 남기고 스펙에 들어가면 실패.

### 개수 (VM)
- 백엔드 @Tag("contract") 27: OpenApiContractTest 7 · OpenApiContractRulesTest 14 · ContractResponseValidatorTest 5 · ContractResponseFilterTest 1. 백엔드 전체 1573(실패 0), 통합 층 747개 전부 실제 응답 계약 검사 아래.
- 프론트 594 passed(contract 프로젝트 3파일 21개), `[contract] 스펙 연산이 모두 모의됐다`. tsc·eslint 0.
- `make test-contract`(VM) 통과.
- make test(VM, 리뷰 반영 뒤): 셸 스위트 모두 0 failed(test-layers 68), Terraform Success, 백엔드 BUILD SUCCESSFUL(1573), 프론트 594 passed + `[contract] 스펙 연산이 모두 모의됐다`, `==> all tests passed`.

make test(VM) all tests passed

[DoD #3] 독립 리뷰 서브에이전트 지적 반영(2026-12-10, 커밋 e922589): 심각 0 · 중 3 · 하 4 → 모두 반영 — 인증 응답 실제 스키마 + 형태 없는 2xx 금지, 통합 테스트 모든 /api 응답 스펙 검증(747 테스트 실제 어긋남 0), 모의 안 된 연산 검출 reporter(허용 2, 사유), CsrfToken 무시 순서, operationId 결정성, OAuth 콜백 코드 백엔드 수집. 반영 뒤 make test(VM) 전체 통과(백엔드 1573·프론트 594).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
백엔드↔프론트 사이의 가장 큰 테스트 빈칸(손으로 쓴 MSW 모의)을 OpenAPI 계약으로 메웠다. springdoc-openapi 3.2.0(테스트 의존만)이 만든 스펙을 contract/openapi.json 으로 고정하고 다르면 실패, openapi-typescript 7.13.0 으로 프론트 타입을 생성·신선도 검사, ajv 로 프론트 591+ 테스트의 모든 모의 요청·응답을 스펙 검증, 통합 테스트 747개의 실제 /api 응답도 같은 스펙으로 검증, 모의 안 된 연산은 전체 실행에서 실패, 오류 코드 목록과 errors.ts 를 양방향 일치. 실제로 찾은 어긋남: 프론트에 없던 오류 코드 2개(cannot_revoke_self·cannot_revoke_admin), springdoc 이 잘못 적은 201·202 와 요청 레코드 이름 충돌, 모의의 틀린 오류 코드·필드. 실행 코드 동작 변경 없음(문서용 어노테이션만). 남은 한계: 엔드포인트별로 어떤 오류 코드를 내는지는 스펙에 없다.
<!-- SECTION:FINAL_SUMMARY:END -->
