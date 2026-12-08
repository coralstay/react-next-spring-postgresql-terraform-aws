---
id: TASK-71
title: '[테스트] 경계 지도·피라미드 계층 타깃·커버리지 게이트'
status: In Progress
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-12-08T09:08:00Z'
labels:
  - test
  - quality
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 목표
코드에서 사용자 화면까지 13개 시스템 경계를 저장소에 정의하고(docs/test-boundaries.md + diagrams/test-boundaries.dot), 테스트를 피라미드 계층별로 돌릴 수 있게 한다.

## 도구 선택 (4절)
- JaCoCo violationRules + vitest coverage.thresholds
  - [왜] 커버리지 기준(백 88·프 92)이 PR 의 Sonar 게이트에만 있어 make test·브랜치 push 는 기준 없이 통과한다.
  - [동작] gradle -Pcoverage check 와 vitest --coverage 가 줄·분기 하한 미만이면 실패.
  - [확인] 하한을 일부러 올린 실행이 실패하는지 셸 테스트로 고정.
  - [한계] 커버리지는 단언의 질을 보지 않는다 → 변이 테스트 카드가 보완.

## 비즈니스 규칙
- B1 (AC #2) 커밋 훅 make test 는 빠른 계층만, 무거운 계층은 별도 타깃(메모리)

## 근거
- 2026-11-30 유저 지시: "시스템 경계면을 나누고 그 경계면들에 대해 모든 테스트를 진행해 테스트 피라미드 적용 — 모든 코드부터 유저에게 닿는 순간까지", 도구·저장소 선택은 [왜][동작][확인][한계] 4절로 기록.
- 현황 조사(2026-11-30, 문서 '게시판 플랫폼 프로젝트 한눈에 보기' [확인] 절): 백엔드 888(단위 약 134 · 전체 기동 통합 약 90클래스), 프론트 vitest 577, E2E 8(CI 밖), 셸·인프라 약 700, 계약 테스트 0, 비기능·배포 후 자동 검사 0 — 마름모꼴.
- 메모리: 8GB 맥·5GB VM. 무거운 검사(변이·DAST·부하)는 커밋 훅 make test 에 넣지 않고 별도 make 타깃으로 둔다.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 docs/test-boundaries.md 와 diagrams/test-boundaries.dot 이 13개 경계·경계별 테스트 종류·위치·make 타깃을 정의하고 README 가 가리킨다
- [x] #2 make test-unit · test-slice · test-contract · test-integration · test-e2e · test-nfr 계층 타깃이 있고 make test 는 앞 계층(빠른 것)만 묶는다
- [x] #3 백엔드 JaCoCo·프론트 vitest 커버리지 하한이 make 타깃에서 강제된다(Sonar 게이트와 같은 값)
- [x] #4 repo_test 가 각 경계에 테스트 표식이 최소 1개 있는지 검사한다(경계 지도와 실제 테스트의 어긋남 방지)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 make test(VM) 녹색 요약을 노트에 첨부
- [x] #2 독립 리뷰 서브에이전트 지적 반영
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저가 경계별 테스트·피라미드를 요구(2026-11-30).
### Objective
현재 마름모꼴, 커버리지 강제 없음(설명).
### Assessment
먼저 지도와 계층 타깃·게이트를 놓아야 나머지 카드가 어디에 무엇을 더하는지 판정된다.
### Plan
1. 경계 지도 문서·다이어그램 2. 계층 타깃 3. 커버리지 하한 4. 경계-테스트 대응 검사
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 도구 선택 (2026-12-08, 4절)
- 백엔드 층 나누기: JUnit 5 @Tag (이름 규칙·패키지 대신)
  - [왜] 통합 테스트 89클래스가 이미 @IntegrationTest 메타 애너테이션 하나로 모여 있다 — 태그 한 줄로 끝나고 클래스 이름·위치를 바꾸지 않는다. 이름 규칙(*IT)은 89개 파일 이름을 바꿔야 하고 Gradle 필터가 이름에 묶인다.
  - [동작] @IntegrationTest 에 @Tag("integration"), ApplicationContextRunner·WireMock 만 쓰는 8클래스에 @Tag("slice"), 나머지 22클래스는 태그 없음 = 단위. ./gradlew test -PtestLayer=unit|slice|integration 이 includeTags/excludeTags 로 고르고, 속성이 없으면 전체(make test 그대로).
  - [확인] test_layers_test.sh TASK-71#2(소스 문자열로 태그 분류 검사). VM 실행: unit 22클래스·127, slice 8클래스·65, integration 89클래스·696 = 888(기존 전체와 같다).
  - [한계] ApplicationContextRunner·@SpringBootTest·WireMock 문자열 밖의 방식으로 스프링·컨테이너를 띄우는 테스트는 태그 검사가 못 잡는다. @WebMvcTest·@DataJpaTest 슬라이스는 아직 없다(TASK-72).
- 프론트 층 나누기: vitest projects (include/exclude 두 설정 파일 대신)
  - [왜] 한 설정 파일에서 공통 옵션(jsdom·setup·alias·coverage)을 extends: true 로 같이 쓰고, npm test 는 그대로 둘 다 돈다.
  - [동작] unit = src/lib·src/hooks·src/*.test, slice = src/app·src/components. make test-unit/slice 가 npm test -- --project <층>. 루트 include 는 지웠다 — extends: true 가 루트 include 를 프로젝트 include 에 더해 41파일이 두 프로젝트에 다 들었다(실측: 82).
  - [확인] vitest list: unit 9 + slice 32 = 41. VM: unit 240 + slice 337 = 577. test_layers_test 가 모든 테스트 파일이 한 프로젝트에만 드는지 검사.
  - [한계] lib 테스트 일부도 MSW 를 쓴다(api·errors·uploads) — 네트워크 흉내가 있어도 화면 렌더가 없으면 unit 으로 본다.
- 커버리지 하한: JaCoCo violationRules + vitest coverage.thresholds
  - [왜] 기준(백 88·프 92)이 PR 의 Sonar 게이트에만 있었다.
  - [동작] make test-coverage(scripts/test-layer.sh coverage): gradle -Pcoverage test jacocoTestReport jacocoTestCoverageVerification(LINE·BRANCH) + npm run test:coverage(lines·branches). CI 는 별도 coverage job(make test 에 넣지 않는다, B1).
  - [확인] 실측(VM, 2026-12-08): 백 LINE 94.69%(3123/3298)·BRANCH 83.25%(1277/1534)·Sonar 합산 91.06%, 프 lines 96.71%(1677/1734)·branches 91.87%(1379/1501)·합산 94.47%. 하한: 백 LINE 0.88, BRANCH 0.832(실측 floor), 프 lines 92, branches 91.8(실측 floor). make test-coverage rc=0. 하한을 올린 실행은 실패: -PcoverageMinimum=0.99 → "lines covered ratio is 0.94, but expected minimum is 0.99" BUILD FAILED, --coverage.thresholds.lines=99 → "Coverage for lines (96.71%) does not meet global threshold (99%)" rc=1.
  - [한계] 분기 빈틈 백 4.75%p(TASK-72)·프 0.13%p(TASK-74) — floor 를 지울 때까지 분기는 게이트 값이 아니다. Sonar 게이트는 그대로. 커버리지는 단언의 질을 보지 않는다(변이, TASK-74).

## VM 실행 (2026-12-08, 맥 → board-rocky9.8)
- make test-unit rc=0 138s (백 127, 프 240) · make test-slice rc=0 160s (백 65, 프 337) · make test-integration rc=0 243s (백 696) · make test-coverage rc=0 356s
- 맥 스위트: repo 238/0, vm 139/0, k8s 103/0, deploy 159/0, tools 42/0, platform 107/0, test_layers 51/0, source_header 20 passed·2 failed(기존 Q001 lint 2건 — TASK-78, strict lint 줄 수 478 → 478 그대로)

## 리뷰 반영 (2026-12-08)
- floor 여유: 0.1%p 내림은 분기 하나 차이라 동시성 테스트가 흔들면 CI coverage job(→ deploy.yml)이 빨개진다 → 규칙 "실측 − 0.5%p 를 정수 %로 내림": 백 BRANCH 0.82, 프 branches 91. test_layers_test 가 규칙·문서 표·설정 값 일치를 검사. make test-coverage(VM) rc=0.
- sonar-scan: 프론트 test:coverage 에 --coverage.thresholds.lines=0 --coverage.thresholds.branches=0 — 하한 미달로 스캐너가 빠지지 않게, 판정은 Sonar 게이트(백엔드도 거기서 verification 을 부르지 않는다). 맥 확인: unit 프로젝트만 커버리지 → 하한 있음 rc=1, 끈 것 rc=0. sonar_test(VM) 92/0.
- 층 태그 지킴이: @Test·@ParameterizedTest 가 있는 모든 .java, 표식 확대(@WebMvcTest·@DataJpaTest·@JsonTest·@RestClientTest·@ContextConfiguration·@Testcontainers·@SpringBootTest·*Container·OAuthProviderStub·ApplicationContextRunner·WireMock), 역방향 픽스처 scripts/test/fixtures/test-layers/{bad,good}.
- B1 make -n test: MAKEFLAGS·MAKELEVEL 을 지우고 정확히 비교, MAKELEVEL=1 모의도.
- 경계 지도: 경계마다 glob 하나 이상이 테스트 이름 파일에 맞아야 하고, '없음(카드)'와 테스트 파일 glob 이 같이 있으면 실패. 역방향 2개.

### 검증·리뷰 (2026-12-08)
- [DoD #1] 커밋 1c7e61f·7c5ee37 의 커밋 훅 make test(VM) all tests passed. 첫 시도 1회 간헐 실패(출력이 잘려 원인 미확인, 같은 트리 재실행 rc=0) — 다음 재발 때 전체 로그로 확인.
- [DoD #2] 독립 리뷰 서브에이전트 지적 반영: 깨진 것 없음, 중 2·하 3 → 모두 반영(분기 하한 여유 측정−0.5%p 내림: 백 0.82·프 91 / sonar.sh 스캔은 vitest 임계 끔 / 층 가드를 @Test 가 든 모든 클래스·슬라이스·컨테이너 표지로 넓히고 픽스처 6+4 / make test 구성 검사 정확 비교 / 경계마다 테스트 파일 필수).
- 테스트: 맥 test-layers 54/0 · repo 240/0 · vm 139/0 · k8s 103/0, VM make test-coverage 통과.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
코드에서 사용자 화면까지 시스템 경계 13개와 사용자 여정 12개를 docs/test-boundaries.md·diagrams/test-boundaries.dot 에 정의하고, 테스트를 피라미드 계층별로 돌리는 make test-unit·slice·integration·contract·e2e·nfr·coverage 를 만들었다(백엔드 JUnit @Tag, 프론트 vitest projects — 계층 합 = 기존 888·577, make test 는 그대로). 커버리지 하한을 make·CI 에서 강제한다: 줄은 Sonar 게이트 값, 분기는 측정 − 0.5%p 내림(백 0.82·프 91) — 게이트까지의 차이는 TASK-72·74. 층 가드(태그와 슬라이스·컨테이너 표지 일치)와 경계 지도 검사(경계마다 실제 테스트 파일)가 지도와 코드의 어긋남을 막는다. 남은 것: 계약·비기능 계층은 아직 비어 있다(TASK-73·77), 첫 커밋 시도의 간헐 실패 1회는 원인 미확인.
<!-- SECTION:FINAL_SUMMARY:END -->
