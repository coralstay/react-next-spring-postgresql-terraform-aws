---
id: TASK-74
title: '[테스트] 프론트 단위·자동 접근성(axe)·변이 테스트(Stryker·PIT)'
status: In Progress
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-12-24T03:10:00Z'
labels:
  - test
  - frontend
  - quality
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 목표
프론트 로직 단위 테스트를 넓히고, 접근성을 손으로 쓴 role 단언 대신 axe 로 자동 검사, 테스트의 질은 변이 테스트로 잰다(백엔드 PIT 포함).

## 도구 선택 (4절)
- vitest-axe(axe-core), StrykerJS, PIT(pitest gradle)
  - [왜] 커버리지는 단언 없는 실행도 세므로 테스트의 질을 모른다. 접근성은 수기 단언뿐이라 새 화면에서 빠진다.
  - [동작] 모든 페이지 렌더 테스트 뒤 axe 위반 0 단언, Stryker·PIT 는 make test-mutation 으로 핵심 모듈(lib·auth·security·post 서비스)만 돌려 생존 변이 비율을 보고.
  - [확인] 일부러 단언을 지운 테스트에서 변이 점수가 떨어지는지, axe 위반을 넣으면 실패하는지 고정.
  - [한계] 변이 테스트는 무거워(메모리·시간) 커밋 훅 밖, 대상 모듈을 제한한다.

## 근거
- 2026-11-30 유저 지시: "시스템 경계면을 나누고 그 경계면들에 대해 모든 테스트를 진행해 테스트 피라미드 적용 — 모든 코드부터 유저에게 닿는 순간까지", 도구·저장소 선택은 [왜][동작][확인][한계] 4절로 기록.
- 현황 조사(2026-11-30, 문서 '게시판 플랫폼 프로젝트 한눈에 보기' [확인] 절): 백엔드 888(단위 약 134 · 전체 기동 통합 약 90클래스), 프론트 vitest 577, E2E 8(CI 밖), 셸·인프라 약 700, 계약 테스트 0, 비기능·배포 후 자동 검사 0 — 마름모꼴.
- 메모리: 8GB 맥·5GB VM. 무거운 검사(변이·DAST·부하)는 커밋 훅 make test 에 넣지 않고 별도 make 타깃으로 둔다.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 src/lib·hooks 의 모든 모듈에 단위 테스트가 있고 분기 커버리지 하한을 넘는다
- [x] #2 모든 페이지·주요 컴포넌트 렌더 테스트가 axe 위반 0 을 단언한다
- [x] #3 make test-mutation 이 Stryker(프론트 핵심 모듈)·PIT(백엔드 핵심 패키지)를 돌려 변이 점수를 출력하고 하한 미만이면 실패한다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 변이 점수·axe 결과 출력을 노트에 첨부
- [x] #2 make test(VM) 녹색 요약을 노트에 첨부
- [x] #3 독립 리뷰 서브에이전트 지적 반영
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저 지시.
### Objective
프론트 lib 테스트 8파일, axe 없음, 변이 없음.
### Assessment
질 지표(변이)와 접근성 자동화가 피라미드 바닥의 신뢰도를 올린다.
### Plan
1. lib 단위 2. axe 3. Stryker·PIT 타깃
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 진행 노트 (2026-12-10~11, 구현 에이전트)

### 도구 선택
- axe-core 4.14.1 직접 사용(devDependency, 정확한 버전)
  - [왜] vitest-axe 0.1.0 은 2022년 이후 갱신이 없다. 도우미 하나(src/test/a11y.ts expectNoA11yViolations)면 충분하다.
  - [동작] axe.run(컨테이너 기본 document.body, WCAG 2.0~2.2 A·AA + best-practice) → 허용 목록 밖 위반이 있으면 실패. color-contrast·region 은 끈다.
  - [확인] a11y-axe.test.tsx: alt 없는 img·이름 없는 button·레이블 없는 input 을 넣으면 실패(역방향). test_layers_test: 모든 slice 파일·모든 page.tsx 가 axe 단언에 든다(역방향 사본 포함).
  - [한계] jsdom 이라 색 대비·초점 표시·확대·실제 화면 낭독기는 못 본다(Playwright+axe 는 TASK-75·77).
- StrykerJS 10.1.1 + @stryker-mutator/vitest-runner 10.1.1(정확한 버전)
  - [왜] vitest 를 그대로 쓰는 러너. [동작] stryker.config.mjs: 핵심 lib 7개, vitest.mutation.config.mts(lib 단위 테스트만, 연산 reporter 없음), concurrency 2, perTest.
  - [확인] make test-mutation(VM). [한계] 아직 VM 실측 전 — thresholds.break 는 임시 0.
- gradle-pitest-plugin 1.19.0 + pitest 1.30.2 + pitest-junit5-plugin 1.2.3
  - [왜] Gradle 9.7.1·Java 25·JUnit(Spring Boot 4.1) 에서 실제로 돈다(VM 실측). [동작] targetClasses auth.*·security.*·PostService*·AttachmentService*, 설정·컨트롤러·레코드·저장소·예외 제외, excludedGroups slice·integration, threads 2, -Xmx512m.
  - [확인] VM 실측: 702 변이, 593 죽음 = 84.47%, 커버리지 없음 75, test strength 95%, 396초, VM 사용 메모리 최고 2747MB/4649MB → mutationThreshold 82(내림 - 2).
  - [한계] 단위 층 테스트만이라 컨트롤러·필터 체인의 슬라이스·통합 검증은 점수에 안 들어간다.

### AC #1 단위
- 새 unit 테스트 15파일(lib: validation·board-validation·providers·utils·query·board·admin·identities·auth-hooks·api-edges·drafts-edges·uploads-edges·errors-edges·board-query-edges, hooks: use-countdown·use-current-path·use-leave-guard). unit 430개 통과(VM).
- 프론트 분기 커버리지 91.16%(1455/1596, TASK-73 도우미 포함 재측정) → 93.79%(1497/1596). floor 91(빈틈) → 93(래칫). 문서 표·vitest.config.mts 갱신.

### AC #2 접근성
- 33개 slice 파일 모두에 axe 단언(대표 상태 64곳). 실제 위반 0 — 전체 slice 345 테스트 끝 상태를 일시 조사(VM 전용 훅, 커밋 안 함)해도 0 이었다. 허용 목록은 비어 있다.

### 남은 일(VM 접근 불가로 멈춤)
- 맥 잠금(ssh agent refused)이 2시간 넘게 이어져 Stryker 실측·make test-coverage/test-unit/test-slice/test-mutation 최종 실행·make test(VM)를 못 했다.
- Stryker 실측 뒤 thresholds.break 와 문서 '변이 테스트' 표 Stryker 행을 채워야 test_layers_test TASK-74#3(하한) 이 통과한다.

## 진행 노트 (2026-12-24, VM 재접속 뒤)

### VM 접속 복구
- 맥 에이전트가 Secretive → enclave-ssh-queue 로 바뀌어 VM 이 새 키를 거부했다. 키만 넣는 cloud-init seed(새 instance-id)를 UTM 드라이브로 붙여 재부팅해 등록했다(재설치 없음, 호스트 키 유지).
- 유저가 VM 이름을 board-rocky9.8-5.14.0-687.10.1-claude 로 바꿨다. 스크립트 기본값 전환은 DRAFT-26 몫이고, 그 전까지 .claude/settings.local.json 의 env(VM_NAME·VM_HOSTNAME·VM_SSH_AGENT·VM_SSH_PUBKEY)로 맞춘다(커밋 안 됨).

### AC #3 Stryker 실측 (위 [한계] '아직 VM 실측 전' 갱신)
- 2026-12-24 VM: 87.32% (죽음 824 + 타임아웃 2 = 826 / 946, 생존 109, 커버 없음 11, 오류 1), 994초, VM 사용 메모리 최고 1750MB.
  파일별: api 87.70 · auth 82.73 · board-query 93.96 · drafts 78.36 · errors 100 · tags 100 · uploads 83.33.
- 하한 thresholds.break = 내림(87.32) - 2 = 85. 문서 '변이 테스트' 표 Stryker 행 채움.

### DoD #1 변이 점수·axe 결과
- make test-mutation(VM) exit 0, 1110초: PIT Generated 702 mutations Killed 593 (84%), Test strength 95% (하한 82) → Stryker Final mutation score of 87.32 is greater than or equal to break threshold 85.
- axe: 33개 slice 파일 대표 상태 위반 0, 허용 목록 비어 있음(12-11 노트 그대로).

### 층 타깃 (VM, 2026-12-24)
- make test-unit exit 0 (69초) · make test-slice exit 0 (67초) · make test-coverage exit 0 (295초, 프론트 분기 93.63% = 1500/1602, 하한 93).

### DoD #3 독립 리뷰 서브에이전트 지적 반영
- 치명 없음. 반영: (1) AC #1 을 지키는 장치가 없었다 → test_layers_test 에 'src/lib·src/hooks 모듈마다 같은 이름의 단위 테스트' 검사와 역방향 사본 추가(TASK-74#1). 경로별 분기 하한은 두지 않았다(모듈마다 테스트 검사가 리뷰의 실패 예를 직접 막는다).
  (2) axe 도우미가 incomplete 를 보지 않는 점, (3) 페이지 axe 지킴이가 파일 단위 문자열 검사인 점 → a11y.ts [한계]에 적음.
  (4) 셸 흔들림: TASK-74 검사들은 파이프로 grep -q 를 쓰지 않는다. TASK-73#D1(t73_card_notes, awk 파이프 + pipefail → SIGPIPE 추정)이 7번 중 2번 실패 — 범위 밖이라 유저 결정으로 별도 draft 로 고친다.

### DoD #2 make test(VM)
- 2026-12-24 make test(VM) all tests passed: 셸 스위트(repo·source-header·deploy·tools·k8s·vm·platform·cost·sonar·test-layers, ok 1053줄)는 DoD 표식 TASK-74#D2(이 줄)만 빼고 통과 → 같은 VM 에서 test.sh 의 나머지(terraform·backend gradle test BUILD SUCCESSFUL·frontend Tests 826 passed, 62파일)를 이어 돌려 '==> all tests passed'. 이 노트를 쓴 뒤 커밋 훅의 make test 가 최종 확인한다(TASK-68 노트의 순환 처리와 같다).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
프론트 테스트의 바닥을 넓히고 질을 재는 장치를 넣었다.
- AC #1: src/lib·hooks 단위 테스트 15파일 추가(모든 모듈에 같은 이름의 단위 테스트, test_layers_test 지킴이+역방향). 프론트 분기 커버리지 91.16% → 93.63%(1500/1602), 하한 93.
- AC #2: axe-core 4.14.1 도우미(src/test/a11y.ts)와 33개 slice 파일 대표 상태 axe 위반 0 단언, 모든 page.tsx 가 axe 테스트에 든다. 허용 목록 비어 있음.
- AC #3: make test-mutation = PIT(auth·security·글·첨부 서비스) 84.47%·하한 82 + Stryker(핵심 lib 7개) 87.32%·하한 85. 하한 미만이면 실패, make test(커밋 훅) 밖.
확인: VM 에서 make test-unit·slice·coverage·mutation 통과, make test 녹색(커밋 45ee774 훅 포함). 독립 리뷰 지적(AC #1 지킴이 등) 반영.
한계·후속: jsdom 이라 색 대비·초점은 못 봄(TASK-75·77). 변이 테스트는 약 19분. TASK-73#D1 검사가 SIGPIPE 로 간헐 실패 — 유저 결정으로 별도 draft 예정. VM 이름·키 기본값 전환은 DRAFT-26.
<!-- SECTION:FINAL_SUMMARY:END -->
