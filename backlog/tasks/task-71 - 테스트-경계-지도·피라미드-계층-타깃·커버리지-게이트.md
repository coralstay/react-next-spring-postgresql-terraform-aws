---
id: TASK-71
title: '[테스트] 경계 지도·피라미드 계층 타깃·커버리지 게이트'
status: In Progress
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-12-08T03:57:00Z'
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
- [ ] #1 docs/test-boundaries.md 와 diagrams/test-boundaries.dot 이 13개 경계·경계별 테스트 종류·위치·make 타깃을 정의하고 README 가 가리킨다
- [ ] #2 make test-unit · test-slice · test-contract · test-integration · test-e2e · test-nfr 계층 타깃이 있고 make test 는 앞 계층(빠른 것)만 묶는다
- [ ] #3 백엔드 JaCoCo·프론트 vitest 커버리지 하한이 make 타깃에서 강제된다(Sonar 게이트와 같은 값)
- [ ] #4 repo_test 가 각 경계에 테스트 표식이 최소 1개 있는지 검사한다(경계 지도와 실제 테스트의 어긋남 방지)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 make test(VM) 녹색 요약을 노트에 첨부
- [ ] #2 독립 리뷰 서브에이전트 지적 반영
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
