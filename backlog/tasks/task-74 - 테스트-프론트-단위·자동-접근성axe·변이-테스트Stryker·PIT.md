---
id: TASK-74
title: '[테스트] 프론트 단위·자동 접근성(axe)·변이 테스트(Stryker·PIT)'
status: In Progress
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-12-10T13:32:00Z'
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
- [ ] #1 src/lib·hooks 의 모든 모듈에 단위 테스트가 있고 분기 커버리지 하한을 넘는다
- [ ] #2 모든 페이지·주요 컴포넌트 렌더 테스트가 axe 위반 0 을 단언한다
- [ ] #3 make test-mutation 이 Stryker(프론트 핵심 모듈)·PIT(백엔드 핵심 패키지)를 돌려 변이 점수를 출력하고 하한 미만이면 실패한다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 변이 점수·axe 결과 출력을 노트에 첨부
- [ ] #2 make test(VM) 녹색 요약을 노트에 첨부
- [ ] #3 독립 리뷰 서브에이전트 지적 반영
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
