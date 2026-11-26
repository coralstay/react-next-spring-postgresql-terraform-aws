---
id: TASK-68
title: 'source-header 적용: toy-project/react-next-spring-postgresql-terraform-aws'
status: In Progress
assignee: []
created_date: '2026-10-31T11:08:00Z'
updated_date: '2026-11-26T08:31:00Z'
labels:
  - source-header
  - rollout
dependencies:
  - TASK-69
documentation:
  - ~/.claude/plans/giggly-kindling-snowglobe.md
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 배경
source-header 6단계(dev-tools/source-header TASK-3)의 저장소별 적용 카드. 유저 결정(2026-10-31):
~/githubs 아래 내가 짠 코드는 AGPL-3.0-only, 외부 코드·책 예제는 제외, description은 서브에이전트 초안,
README·CHANGELOG는 제외하고 설계 문서는 포함, 기존 저장소의 .githooks에는 source-header 플러그인만 설치.

## 대상 저장소
`~/githubs/toy-project/react-next-spring-postgresql-terraform-aws` (순서 그룹: 1-now)

## .source-header.json (초안)
```json
{"include": ["**"], "exclude": ["**/README.md", "**/CHANGELOG.md", "backlog/**", ".opensource/**", "contents/**", "content_data/**", "**/node_modules/**", "**/build/**", "**/.next/**", "**/.terraform/**", "**/.terraform.lock.hcl"]}
```

## 라이선스 조치
LICENSE 없음 → AGPL-3.0 LICENSE 추가

## 메모
-
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 .mailmap(전역 ~/.mailmap과 같은 매핑)을 저장소에 커밋해 다른 클론·CI에서도 authors가 coralstay로 나온다
- [x] #2 라이선스 조치를 마친다: LICENSE 없음 → AGPL-3.0 LICENSE 추가
- [x] #3 .source-header.json을 확정하고(제외 대상 재확인) source-header init으로 헤더를 넣고, 서브에이전트가 description 초안을 쓴다. source-header lint 오류 0
- [x] #4 규격(source-header README '본문 노트 표식', TASK-23)에 따라 중요한 지점(진입점·불변식·비자명한 결정·외부 연동)의 줄 끝에 '---- N' 표식을 달고 파일 맨 아래 노트 구역에 설명을 쓴다. 이미 있는 주석은 변환 규칙(B4)으로 새 포맷에 옮기고 정보를 버리지 않는다. 번호는 파일마다 1부터 연속, 표식:노트 1:1. 주석·헤더 외 코드 줄은 바뀌지 않는다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 source-header lint . 오류 0 (출력을 Implementation Notes에 첨부)
- [x] #2 저장소의 기존 테스트·빌드가 헤더 추가 후에도 통과
- [x] #3 표식 번호가 파일마다 1부터 연속이고 표식:노트가 1:1임을 확인한 출력과, git diff에 주석·헤더 외 변경이 없음을 확인한 결과를 Implementation Notes에 첨부했다
- [x] #4 description을 디렉터리별로 고르게 뽑은 무작위 표본 30개씩, 회차마다 다른 표본으로 3회 이상 검토했다 — 회차별 표본·발견·수정을 Implementation Notes에 기록(2026-11-21 유저 지시로 '유저 검토'에서 변경)
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저가 ~/githubs 기존 파일 전체에 소스 헤더 적용을 결정했다(2026-10-31). 이 카드는 `toy-project/react-next-spring-postgresql-terraform-aws` 담당.

### Objective
TASK-3 조사 결과는 Description 참고. source-header(init/lint/fix/hook)와 git-commit-tool .githooks(GF-148)가 준비됐고, --plugins 옵션은 git-commit-tool 별도 draft에서 추가한다.

### Assessment
헤더는 git에서 유도 가능한 값은 init에 맡기고 description만 서브에이전트가 쓴다. 생성물은 생성기에서 헤더를 넣는다. 커밋은 단계별로 나눠 diff 검토가 쉽게 한다.

### Plan
1. .mailmap 커밋
2. 라이선스 조치 커밋
3. .source-header.json → init → description 초안(서브에이전트) → lint 0 → 커밋(파일이 많으면 디렉터리 단위로 나눔)
4. (해당 시) 생성기 수정
5. .githooks 설치(--plugins source-header) → 실측
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
AC #2 (2026-10-31): AGPL-3.0 LICENSE 추가, README 라이선스 절(k8s 스키마 Apache-2.0, Gradle Wrapper 출처 고지). gitleaks 11건은 테스트 픽스처 가짜 비밀값(dev-only-insecure-*-change-me, wrong-secret-*)으로 확인 → .gitleaksignore에 지문 등록, 재스캔 no leaks. 참고: README에 적힌 대로 make test 훅은 600초 초과 시 fail-open — 이번 변경은 문서·LICENSE뿐이라 코드 영향 없음.

2026-11-06 범위 추가(유저 결정): 헤더 적용 뒤 같은 카드에서 본문 노트 표식(AC #5)까지 한다. 계획 6단계 추가 — 표식 커밋: 디렉터리 단위 서브에이전트가 파일을 읽고 중요한 지점에만 줄 끝 '---- N'과 하단 노트를 달고 기존 주석은 B4로 변환한다(헤더 커밋과 분리). 대상 약 560파일(java 321·tsx 87·ts 36·sh 36·js 31·sql 16)이라 backend/frontend/terraform 디렉터리 단위로 서브에이전트를 나눈다.

2026-11-06 유저 결정: AC '.githooks 설치(--plugins source-header)'는 후속 draft(source-header DRAFT-7, GF-149 이후)로 분리했다. 이 카드의 AC 번호가 이에 맞춰 당겨졌다(표식 AC 번호 -1).

### description 표본 검토 1회차 (표본 30: backend main 9 · backend test 8 · frontend 7 · 기타 6, 2026-11-21, 독립 리뷰 서브에이전트)
- 결과 OK 19 · 수정 11 (title 30/30 OK). 유형: 핵심 책임 누락 6, 사실과 다름 1, 어색한 한국어 1, 노트 설명이 제목 되풀이 2, 제목만 있는 노트 2, 설명: 라벨 중복 1, javadoc HTML 잔재 1.
- 수정: UserStatus·LenientBearerTokenResolver(<em> 제거)·MigrationJobTest·KakaoUserInfoMapperTest·CognitoLoginTest·signup-session.test·phone-otp-form·deploy/sonar/compose.yaml·test-integration.sh(실제로는 k3d 를 멈춘다, VM 프록시 누락)·put-secrets.sh(SecureString 은 비밀 키만)·_k3d.sh(노트 11개 재작성).
- 표본 밖 패턴 → 2회차 전에 전체 일괄 수정으로 넘김: (1) 노트 설명이 제목으로 시작 29파일 (2) 설명 없는 노트 25파일 (3) 설명: 라벨 연속 3파일 (4) // 설계 메모에 {@code}/{@link}/{@value}·<em>/<p> 124파일 (5) 테스트 description 이 정상 경로만 요약 (6) shell description 이 옛 주석만 보고 써서 실제 동작과 다름.
- 검사: code-unchanged·markers·directives 문제 0, lint --strict rc 0.

### 1회차 뒤 전체 일괄 수정 (2026-11-21, 서브에이전트 3개, 파일 집합 분리)
- 노트 설명이 제목 되풀이: backend main·frontend 12파일 28개, 기타 23파일 164개 재작성 → 남은 0
- 설명 없는 노트: 기타 25파일 161개 설명 추가 → 0. 설명: 라벨 연속 3파일 병합 → 0
- javadoc/HTML 잔재: 127파일 315줄({@code}/{@link}→백틱, {@value}→실제 값) → 0 (진짜 /** */ 블록은 유지)
- description 정확도: backend test 56 · backend main·frontend 14 · 기타 34 수정(테스트는 거절·경계 사례 추가, 셸은 case 분기·stop/refuse-if-running·vm_proxy_if_mac 기준으로 실제 동작에 맞춤. 예: k3d.sh 는 up·profile·smoke 만 사전 검사, providers.tsx QueryClient 1회 생성)
- 주의: _vm.sh 노트에 "sudo" 낱말이 들어가면 vm_test TASK-64#B1(맥 권한 명령 grep)이 깨진다 — 문구 조정으로 해결
- 재검증(부모): code-unchanged·markers·directives 0, lint --strict rc 0, AC 표식(TASK-n#m) 유실 파일 0/501, 맥 테스트 repo 236/0 · vm 97/0 · deploy 155/0 · tools 42/0 · platform 107/0

### description 표본 검토 2회차 (표본 30: backend main 9 · backend test 8 · frontend 7 · 기타 6, 1회차와 겹치지 않음, 독립 리뷰 서브에이전트)
- 결과 OK 11 · 수정 19 (backend main 3/6, backend test 6/2, frontend 1/6, 기타 1/5). title 30/30 OK, 0257997 대비 정보 유실 0.
- 유형: 핵심 동작·거절/경계 사례 누락 13, 사실과 다름 1(e2e.sh "2xx"→"HTTP 400 미만"), 노트가 왜/어떻게를 말하지 않음 3, 옮긴 주석 본문 중복 1(CsrfController), 표식이 중요하지 않은 줄 1(k8s_test.sh 13개 이동), 표기 2.
- 표본 밖 패턴: (1) local·fake_reset 줄의 표식 14줄·5파일 (2) backend main 에 노트로 옮기지 않은 본문 주석 14파일 (3) 옮긴 뒤 남은 중복 주석(AuthController) (4) 거절·경계 사례가 없는 테스트 description 36/161.
- 부모 판단(2회차 뒤): 누락 13건 대부분이 "한 줄에 다 나열하지 않음" 수준이라 회차가 수렴하지 않는다. 결함 기준을 고정 — 사실과 다름, 주된 책임 누락, 거절/경계를 검증하는 테스트인데 그 범주가 description 에 전혀 없음, 정보 유실, 의미 없는 줄의 표식, 왜/어떻게 없는 노트, 본문 중복 주석. 모든 에러 코드·엣지 사례를 나열하지 않은 것은 결함이 아니다. 이 기준으로 패턴 (1)~(4) 일괄 수정 뒤 3회차.

### 2회차 뒤 일괄 수정 (고정 기준, 2026-11-21~22, 서브에이전트 3개 — 1차 시도는 사용량 한도로 중단, 재시도)
- (e) 의미 없는 줄의 표식: local·fake_reset 15줄 + 같은 유형 25개를 노트가 설명하는 줄로 이동(번호·1:1 유지). cost_test 줄 이음 뒤 표식으로 생긴 문법 오류 수정. 픽스처 자체가 요점인 줄·문자열 안 줄은 유지.
- (g) 본문 주석: backend main 7파일(노트와 중복 9줄 삭제 — AuthController "Bearer 요청은 세션을 쓰지 않으므로" 포함, PhoneIdentityService 는 표식+노트로 변환), 기타 7파일. 남은 grep 12줄은 모두 AC 표식 주석(유지).
- (f) 왜/어떻게 없는 노트: 10파일 14개 재작성. (c) 거절/경계 범주: 테스트 34파일 확인 → 9 수정, 25는 결함 아님(이미 다른 말로 있음 10, 거절/경계를 검증하지 않음 15).
- 재검증(부모): code-unchanged·markers·directives 0, lint --strict rc 0, AC 표식 유실 0, 설명 없는 노트 0, 모든 sh bash -n·shellcheck -x 통과, 맥 repo 236/0 · vm 97/0 · deploy 155/0 · tools 42/0 · platform 107/0.

### description 표본 검토 3회차 (표본 30: backend main 9 · backend test 8 · frontend 7 · 기타 6, 고정 기준, 1·2회차와 겹치지 않음)
- 결과 OK 25 · 수정 5 (backend main 9/0, backend test 7/1, frontend 5/2, 기타 4/2). title 30/30, 어색한 한국어 0.
- 기준별: (a) 1 경미(build-diagrams 노트 경로) · (b) 0 · (c) 0 · (d) 0 · (e) 2파일 표식 3(post-editor·sonar_test) · (f) 1(post-detail-view 404 검사 순서 이유) · (g) 2(PhoneClient 010-5xxx 주석, sonar_test 커널 절 주석).
- 회차 비교: 1회차 11/30(느슨한 기준) → 2회차 19/30(기준 고정 전) → 3회차 5/30(고정 기준, description 결함 b·c 0). description 은 수렴, 남은 결함은 노트 쪽.
- 표본 밖 패턴: backend test 에 AC 표식 없는 본문 주석 70줄·33파일(2회차 뒤 (g) 일괄 수정이 backend test 를 다루지 않음) → 일괄 정리 뒤 4회차로 수렴 확인.

### 3회차 뒤 backend test 본문 주석 정리 (32파일 69줄)
- 변환 61줄 → 표식+노트 55개·29파일(이유·불변식·비자명한 준비), 삭제 7줄(다음 단언 되풀이, 사실은 근처 노트로), 유지 1줄(ValidationMessageTest 빈 catch 블록의 유일한 주석 — 지우면 Sonar S108).

### description 표본 검토 4회차 (표본 30: backend main 9 · backend test 8 · frontend 7 · 기타 6, 고정 기준, 1~3회차와 겹치지 않음, 수렴 확인)
- 결과 OK 28 · 수정 2 (backend test 6/2, 나머지 그룹 0). title 30/30, 어색한 한국어 0.
- 기준별: (a) 1 DbErrorsTest("503 … 등"이 409 lock_timeout 까지 503 처럼 읽힘) · (b) 0 · (c) 2 DbErrorsTest·AttachmentCleanupMigrationTest · (d) 0(주석이 바뀐 14파일 지운 줄 전부 대조) · (e)(f)(g) 0.
- 표본 밖 패턴 없음(같은 유형 grep 0건).
- 회차 비교: 11 → 19 → 5 → 2/30. 노트 쪽 결함 0, 수렴으로 판단해 표본 검토를 마친다.

### VM make test (2026-11-26)
- 1차: make test 가 source-header 단계에서 TASK-68#D2(이 노트 기록) 하나로 멈춤 — D2 가 make test 안에 있어 순환. source-header 단독 실행(VM): 17 통과 · D2 1 실패(lint 2건은 VM 에 실행 파일이 없어 skip).
- source-header 를 뺀 나머지(VM): repo 236/0 · tools 42/0 · k8s 67/0 · vm 100/0 · platform 107/0 · cost 68/0 · deploy 151/0 · terraform 전부 Success.
- 회귀 1건 발견·수정: sonar_test TASK-67#2 t_entrypoints_refuse 가 `gradlew` 첫 등장 줄을 gradle 실행 줄로 보는데, test-integration.sh description 에 "(gradlew test)"가 들어가 순서 검사가 깨짐 → "(gradle test)"로 고침. 재실행 sonar 92/0.
- backend 888 중 1 실패: AuthRateLimitTest TASK-22#B1 step-up 슬라이딩 창(84행, "약 10초" 시간 단언). 이 파일의 변경은 줄 끝 표식·노트뿐(code-unchanged 0). 빌드가 평소 7분 → 19분으로 VM 부하가 컸고, 같은 클래스 단독 재실행 2회 모두 통과 → 시간 의존 간헐 실패로 판단.
- 최종: 커밋 훅 make test(VM) all tests passed 로 확인한다(이 노트를 담은 커밋이 그 실행을 통과해야 들어간다).

### 최종 증거 (2026-11-26)
- [D1] source-header lint --strict . → rc 0, 출력 0줄
- [D3] markers: markers: 파일 498개, 문제 0건 · code-unchanged 0257997: code-unchanged: 파일 496개, 문제 0건 · directives 0257997: directives: 파일 496개, 문제 0건 · AC 표식(TASK-n#m) 유실 파일 0/501 · 설명 없는 노트 0
- [D2] 커밋 4f46cf8·1cc4f17·218e141 의 커밋 훅 make test(VM) all tests passed — 세 번 모두 전체(repo·source-header·deploy·tools·k8s·vm·platform·cost·sonar·terraform·backend gradle·frontend vitest) 녹색
- [D4] description 표본 검토 1~4회차(각 30, 서로 겹치지 않음) 위 기록 — 11 → 19 → 5 → 2/30 로 수렴
- 제외 확인: frontend/src/components/ui(shadcn 생성 코드)는 외부 코드로 보고 제외 — 유저가 포함을 원하면 후속으로 init
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
toy-project 의 소스 498개에 source-header 헤더(title·description·authors·license AGPL-3.0-only·status·날짜)를 넣고, 기존 주석을 [설계 메모]·줄 끝 '---- N' 표식+하단 노트로 옮겼다(README·CHANGELOG·Flyway 마이그레이션·빌드 산출물·외부/생성 코드 제외, .mailmap 추가). 맥 밖(VM·CI)에서도 도는 검증 스위트(source_header_test.sh·source_header_check.py)가 헤더 필드, 표식 번호·노트 1:1, BASE 대비 코드 줄 무변경, 지시 주석 보존, Flyway 바이트 동일을 지킨다. description 은 서로 겹치지 않는 무작위 표본 30개씩 4회 독립 검토(11→19→5→2)와 그 사이 일괄 수정으로 다듬었다. 커밋 훅 make test(VM) 세 번 녹색. 남은 위험: AuthRateLimitTest TASK-22#B1 은 VM 부하가 크면 간헐 실패(코드 무관), 노트에 sudo·gradlew 같은 낱말을 쓰면 줄 grep 기반 기존 테스트가 깨질 수 있다.
<!-- SECTION:FINAL_SUMMARY:END -->
