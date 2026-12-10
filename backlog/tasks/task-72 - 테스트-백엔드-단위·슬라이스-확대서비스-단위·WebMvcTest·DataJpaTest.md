---
id: TASK-72
title: '[테스트] 백엔드 단위·슬라이스 확대(서비스 단위·@WebMvcTest·@DataJpaTest)'
status: In Progress
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-12-09T10:06:00Z'
labels:
  - test
  - backend
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 목표
피라미드 바닥을 넓힌다: 전체 기동 통합(약 90클래스)에만 기대던 post·comment·attachment·admin 서비스 로직을 단위 테스트로, 컨트롤러·저장소는 슬라이스로.

## 도구 선택 (4절)
- JUnit 5 + Mockito, Spring @WebMvcTest·@DataJpaTest(+Testcontainers)
  - [왜] 통합 테스트가 매번 전체 컨텍스트·컨테이너를 띄워 느리고 VM 에 묶인다. 서비스 분기 대부분이 단위로 검증되지 않는다.
  - [동작] 서비스는 저장소·시계·저장소 클라이언트를 가짜로, 컨트롤러는 MockMvc 로 HTTP 계약(상태·오류 본문·검증)만, 저장소는 JPA 슬라이스로 쿼리·제약만.
  - [확인] 계층 타깃 test-unit/test-slice 실행 시간·개수를 노트에, 기존 통합 테스트는 유지(중복 아닌 다른 층).
  - [한계] Spring Security 필터 체인 전체는 통합 테스트가 계속 맡는다.

## 근거
- 2026-11-30 유저 지시: "시스템 경계면을 나누고 그 경계면들에 대해 모든 테스트를 진행해 테스트 피라미드 적용 — 모든 코드부터 유저에게 닿는 순간까지", 도구·저장소 선택은 [왜][동작][확인][한계] 4절로 기록.
- 현황 조사(2026-11-30, 문서 '게시판 플랫폼 프로젝트 한눈에 보기' [확인] 절): 백엔드 888(단위 약 134 · 전체 기동 통합 약 90클래스), 프론트 vitest 577, E2E 8(CI 밖), 셸·인프라 약 700, 계약 테스트 0, 비기능·배포 후 자동 검사 0 — 마름모꼴.
- 메모리: 8GB 맥·5GB VM. 무거운 검사(변이·DAST·부하)는 커밋 훅 make test 에 넣지 않고 별도 make 타깃으로 둔다.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 post·comment·like·attachment·admin·auth 서비스의 분기(권한·상태·경계값·오류)가 단위 테스트로 덮인다(서비스 클래스마다 단위 테스트 파일)
- [x] #2 주요 컨트롤러가 @WebMvcTest 로 요청 검증·오류 계약(ErrorContract)·상태 코드를 확인한다
- [x] #3 저장소 쿼리(검색·정렬·잠금 쿼리)가 @DataJpaTest + Testcontainers 슬라이스로 확인된다
- [x] #4 백엔드 단위+슬라이스 테스트 수가 통합 테스트 수보다 많아진다(피라미드 바닥)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 make test(VM) 녹색 요약을 노트에 첨부
- [x] #2 독립 리뷰 서브에이전트 지적 반영
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저 지시.
### Objective
단위 약 134 대 통합 약 523.
### Assessment
서비스 로직을 단위로 옮기면 빠르고 원인 위치가 분명해진다.
### Plan
1. 서비스별 단위 2. 컨트롤러 슬라이스 3. 저장소 슬라이스 4. 계층 수 비교
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 통합 실행 결과 (2026-12-09, VM)

### 개수 (백엔드 JUnit, 층별)
| 층 | 전(TASK-71) | 후 |
|---|---|---|
| 단위 | 22클래스·127 | 52클래스·639 |
| 슬라이스 | 8클래스·65 | 16클래스·162 |
| 통합 | 89클래스·696 | 95클래스·739 (`@DataJpaTest` 6클래스 포함) |
| 합계 | 888 | 1540, 실패 0 |

- AC #4: 단위 + 슬라이스 801 > 통합 739.
- 커버리지(`gradlew -Pcoverage test jacocoTestReport jacocoTestCoverageVerification`, 전체): BRANCH 83.25% → **91.53%**(1404/1534), LINE 94.69% → **97.30%**(3209/3298). 게이트 0.88 을 넘었다.
  백엔드 BRANCH floor 를 0.82 → 0.91(실측 − 0.5%p 내림)로 올렸다 — 게이트 위의 floor 라 "래칫"(docs/test-boundaries.md 커버리지 하한 절, test_layers_test 가 빈틈·래칫을 구분해 검사).

### 통합 단계에서 고친 것
- 컴파일: `AccountRepositoriesJpaTest` 람다 안의 `get(10, SECONDS)`(검사 예외) → `orTimeout(10, SECONDS).join()`. 그 밖의 Boot 4 패키지 이름·`@MockitoBean` 이름·`@DataJpaTest` 의 JdbcTemplate·ClockEntityListener·SQLState 는 그대로 맞았다.
- CSRF 슬라이스 도우미: 인증 슬라이스 16개가 403 csrf. spring-security-test `csrf()` 는 체인의 저장소를 세션 저장소(X-CSRF-TOKEN)로 바꿔 끼우고 캐시된 컨텍스트에 남긴다.
  `AuthWebSliceSupport.xsrf()`(XSRF-TOKEN 쿠키 = X-XSRF-TOKEN 헤더, 실제 CookieCsrfTokenRepository 더블 서브밋)로 바꿨다.
- JPA 컨테이너 `@DirtiesContext(AFTER_CLASS)`: `@DataJpaTest` 6클래스가 각자 PostgreSQL 컨테이너를 띄우고 컨텍스트 캐시에 남아, 첫 통합 층 실행이 16분·기존 시간 민감 테스트 3개 실패
  (AuthRateLimitTest Retry-After 891 > 890, DbFailureTest 36초 > 30초·statement timeout). 단독 실행은 녹색. 클래스마다 컨텍스트·컨테이너를 닫자 통합 층 3분 30초·실패 0.
- Q001 줄 이동: 새 테스트 45파일의 `// TASK-72: 요약` 줄이 헤더 `// ---` 와 `[왜]` 사이에 있어 source-header lint Q001. 그 줄은 테스트 구조 훅이 요구하므로 첫 주석 블록 끝([한계] 뒤)으로 옮겼다 — 두 규칙 모두 통과.

### 더한 단위 테스트 227개 (AC #4 를 넘기려고, 실제 분기·경계값)
- `common/PropertiesRulesUnitTest`: app.rate-limit·jwt·sms·uploads·otp 설정 레코드의 기본값·정규화·거부 규칙.
- `common/RequestValidationRulesUnitTest`: 요청 레코드 Bean Validation 경계(제목 100·본문 20000·댓글 2000·닉네임 2~20·slug 2~30·순서 0~10000·첨부 10·사유 500).
- `common/RateLimiterUnitTest`: 잠금 순서, 가장 늦게 풀리는 규칙, Retry-After 초 올림, REQUIRED·REQUIRES_NEW, 빈 예약 해제.
- `auth/oauth/OAuth2LoginFailureHandlerUnitTest`: 오류 코드 모양, 연결·로그인 리다이렉트, 로그 사슬 깊이 상한.
- `@Email` 참고: Hibernate `@Email` 은 로컬 부분을 64자로 제한한다 — 가입 이메일의 `@Size(max = 320)` 는 그보다 먼저 걸리는 일이 없다(버그 아님, 이중 방어).

### 결정: `@DataJpaTest` 저장소 슬라이스는 통합 층으로 센다
- [왜] 저장소 쿼리(검색·정렬·잠금·제약)는 실제 PostgreSQL 이어야 의미가 있어 컨테이너가 필요하다. 층 지킴이(test_layers_test, TASK-71#2)는 컨테이너를 쓰는 테스트를 통합 태그로만 허용한다.
- [동작] 6클래스에 `@Tag("integration")` + `@DataJpaTest` + `@AutoConfigureTestDatabase(NONE)` + 클래스별 PostgreSQL 컨테이너(`@ServiceConnection`) + `@DirtiesContext(AFTER_CLASS)`. `make test-integration` 이 돌린다.
- [확인] test_layers_test 56/0, 통합 층 95클래스·739 녹색. AC #4 는 이들을 통합으로 세고도 충족(801 > 739).
- [한계] 전체 기동보다 가볍지만 컨테이너 기동 비용은 같다 — 빠른 층(make test-unit·test-slice)에는 들지 않는다. 전용 태그(예: `repository`)는 지킴이·빌드 변경이 필요해 하지 않았다.

### 도구 선택
- Mockito(서비스 단위)
  - [왜] 서비스 분기 대부분이 전체 기동 통합으로만 덮여 느리고 원인 위치가 흐렸다.
  - [동작] 저장소·Clock(고정)·저장소/SMS/OAuth 클라이언트를 목·가짜로 두고 JUnit 5 + AssertJ 로 분기(권한·상태·경계값·오류)를 본다. 태그 없음 = 단위 층.
  - [확인] 단위 층 52클래스·639 녹색(`gradlew test -PtestLayer=unit`, 17초).
  - [한계] SQL 의미·트랜잭션 경합·스프링 프록시(@Transactional·@PreAuthorize)는 보지 않는다 — 슬라이스·통합이 본다.
- `@WebMvcTest`(컨트롤러 슬라이스)
  - [왜] HTTP 계약(상태·오류 본문·검증·CSRF)을 바꿀 때마다 전체 기동이 필요했다.
  - [동작] 컨트롤러 + MockMvc, 서비스는 `@MockitoBean`. 인증 슬라이스는 실제 SecurityConfig 체인, 게시판·관리자·첨부는 최소 보안 설정. `@Tag("slice")`.
  - [확인] 슬라이스 층 16클래스·162 녹색(21초).
  - [한계] Spring Session JDBC·CurrentUserFilter 와의 실제 순서·전체 보안 매트릭스는 통합이 계속 맡는다.
- `@DataJpaTest` + Testcontainers(저장소 슬라이스)
  - [왜] 저장소 쿼리만 빠르게 볼 길이 없었다. H2 는 PostgreSQL 전용 SQL(pg_trgm·FOR SHARE·SKIP LOCKED)을 못 돌린다.
  - [동작] JPA·Flyway·JdbcTemplate 만 올리고 postgres:18-alpine 컨테이너에 운영 마이그레이션 적용, 테스트마다 롤백(잠금 테스트는 트랜잭션 밖).
  - [확인] 6클래스 녹색, 통합 층 실행 3분 30초.
  - [한계] 컨테이너가 필요해 VM 에서만 돈다. 위 결정대로 통합 층으로 센다.

### 검사
- test_layers_test 56/0, repo_test 240/0(경계 지도 glob 포함), source_header_test 20/2(알려진 TASK-68#3·#D1, 새 파일 lint 오류 0).
- docs/test-boundaries.md: 층 개수·B1~B3 위치·커버리지 절 갱신, 다이어그램 다시 렌더(B1·B2 초록, B3 에 @DataJpaTest).

## 독립 리뷰 지적 반영 (2026-12-09, 커밋 38018f8 뒤)
- MEDIUM 슬라이스 보안 어긋남: 게시판·첨부·관리자 슬라이스의 베낀 체인(BoardWebSliceSecurity·AttachmentSliceSecurity·AdminSliceSecurity)을 지웠다.
  `support/SecuritySliceConfiguration`(운영 SecurityConfig·SessionLogin·OwnershipChecker 그대로 + 고정 Clock·JwtTokenService·등록 0개 OAuth)과
  `support/SecuritySliceSupport`(UserRepository·UserSessions·IdentityResolver 목, DB 가 principal 과 같은 역할·상태를 돌려주는 기본 스텁, xsrf()·login()·bearer()·session())로
  모든 컨트롤러 슬라이스가 같은 운영 체인을 쓴다. 운영 체인이어야 통과하는 테스트를 묶음마다 더했다: 정지 세션의 글·좋아요·댓글·첨부·관리자 쓰기 403 suspended,
  DB 에서 강등된 ADMIN 의 /admin/** 403·includeHidden 거짓, 지워진 계정 401, Bearer 쓰기 CSRF 면제(글·첨부). 운영 체인의 XSRF-TOKEN 쿠키 때문에 VID 단언은 쿠키 이름으로 바꿨다.
  슬라이스 컨텍스트도 `@DirtiesContext(AFTER_CLASS)`(상위 클래스) — 16개가 캐시에 남자 전체 실행에서 DbFailureTest 기동이 statement timeout 으로 깨졌다.
- MED-LOW floor 검사: 빈틈·래칫 종류를 그 floor 값이 있는 표 행에서 본다. vitest thresholds.branches 를 `Math.min(gate, floor)` → `COVERAGE_FLOOR.branches`(적힌 그대로).
  test_layers_test 에 vitest 식 검사와 역방향(행 종류가 틀린 지도·문서/설정 floor 불일치·Math.min 설정)을 더했다.
- LOW 지킴이: `@DataJpaTest` 는 통합 태그만(slice 태그면 실패) — 역방향 픽스처 bad/JpaSliceTaggedTest.java, good/RepositoryJpaTest.java.
- LOW 잘못된 주장: AdminUserServiceUnitTest 정지 성공은 InOrder(getTransaction → refresh 폐기 → 감사 → commit → 세션 삭제)로 커밋 뒤 세션 삭제를 실제로 확인한다.
- 이메일 길이(선택): 가입 이메일 `@Size(max = 320)` 는 Hibernate `@Email` 의 로컬 부분 64자 제한이 먼저 걸려 사실상 닿지 않는다 — 그대로 둔다(이중 방어, 버그 아님).

### 실행 결과 (VM)
- 슬라이스 층 16클래스·168 녹색(OAuth2HttpClientsTest JWKS 타임아웃 1회 흔들림 — 단독 재실행 녹색). 통합 층 739 중 AuthRateLimitTest.stepUpSlidingWindow 1회 실패(아래).
- make test-coverage: 백엔드 1546·실패 0, BRANCH 91.53%(1404/1534)·LINE 97.30% — floor 0.91 통과. 프론트 577 녹색.
- make test(VM) all tests passed — 백엔드 JUnit 1546(단위 639·슬라이스 168·통합 739)·실패 0, vitest 41파일·577, repo 240·source-header 20·deploy 155·tools 42·vm 142·platform 107·cost 68·sonar 92·test-layers 58, Terraform test 모두 녹색.
- 맥: test_layers_test 58/0, repo_test 240/0, source_header_test 20/2(알려진 TASK-68#3·#D1), shellcheck scripts/*.sh·scripts/test/*.sh 통과.

### 남은 것(범위 밖, 확인 필요)
- AuthRateLimitTest.stepUpSlidingWindow 의 상한 870~890 은 벽시계 지연에 따라 891 이 나올 수 있다(MutableClock = 실제 시각 + 오프셋, Retry-After 올림). 느린 VM 에서 두 번 891. 기존 테스트라 고치지 않았다.

- TASK-72 AuthRateLimitTest.stepUpSlidingWindow 흔들림(891 > 상한 890) 원인: MutableClock 은 실제 시각 + 오프셋이라 요청 사이 실제 지연이 기대 창에 섞이고, Retry-After 는 초 올림이라 느린 VM 에서 1초 넘쳤다. 수정: MutableClock.freeze()(advance 만 움직이고 reset() 이 푼다)를 더하고 이 테스트는 첫 실패 전에 시계를 멈춰 첫 차단 정확히 10초·두 번째 정확히 890초로 단언한다(창이 1초라도 틀리면 실패 — 폭을 넓히지 않고 오히려 좁혔다). VM 에서 클래스 5회 실행 5/5 녹색. OAuth2HttpClientsTest(JWKS 응답 타임아웃 'Request cancelled')는 전체 슬라이스 실행에서 1회 실패, 단독 재실행 녹색 — 손대지 않았다.

[DoD #2] 독립 리뷰 서브에이전트 지적 반영(2026-12-09, 커밋 fd4d4b2): 출시를 막는 것 없음, 중 2·하 3 → 모두 반영 — (1) 복사한 보안 체인 3개 삭제·실제 SecurityConfig 공용 슬라이스(정지 사용자 쓰기 403·강등 관리자 403·Bearer CSRF 면제 테스트) (2) 빈틈/래칫 검사를 하한 줄에서, vitest 하한 그대로 강제 (3) @DataJpaTest 는 integration 태그 강제 (4) 커밋 뒤 세션 삭제 InOrder (5) 이메일 길이는 기록만. 빈 테스트 표본 10개 중 9개가 의도한 변이를 잡음(나머지 1개 = (4) 로 고침).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
백엔드 테스트 피라미드의 바닥을 넓혔다: 서비스 단위(Mockito·고정 Clock) 127 → 639, 컨트롤러 슬라이스(@WebMvcTest, 실제 SecurityConfig) 65 → 168, 저장소 @DataJpaTest + Testcontainers 는 integration 층(739). 단위+슬라이스 > 통합(AC #4), 분기 커버리지 83.25% → 91.53%(게이트 88 통과, 하한 0.91 래칫). 독립 리뷰로 복사한 보안 체인을 실제 설정으로 바꿔 정지 사용자 403 같은 운영 규칙을 슬라이스에서도 지키게 했고, 하한·층 가드를 강화했다. 커밋 훅을 반복해서 막던 AuthRateLimitTest 흔들림(벽시계 지연이 Retry-After 에 샘)을 MutableClock.freeze() 로 없앴다(VM 5/5). 실행 코드 변경 없음, 실제 버그 없음. 남은 것: OAuth2HttpClientsTest JWKS 타임아웃 1회(단독 재실행 녹색), 기존 파일의 Q001 4절은 TASK-78.
<!-- SECTION:FINAL_SUMMARY:END -->
