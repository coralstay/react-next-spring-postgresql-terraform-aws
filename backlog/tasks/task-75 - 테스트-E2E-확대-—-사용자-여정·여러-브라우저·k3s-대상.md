---
id: TASK-75
title: '[테스트] E2E 확대 — 사용자 여정·여러 브라우저·k3s 대상'
status: To Do
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-12-08T02:39:00Z'
labels:
  - test
  - e2e
dependencies:
  - TASK-37
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 목표
꼭대기: Playwright 8개(크로미움, next dev 대상, CI 밖)를 주요 여정 전부·여러 브라우저·실제 배포 형태(k3s ingress) 대상으로 넓힌다.

## 도구 선택 (4절)
- Playwright projects(chromium·firefox·webkit·모바일 뷰포트) + @axe-core/playwright
  - [왜] 지금 E2E 는 개발 서버 한 브라우저만 봐서 정적 export·라우팅·실제 쿠키 오리진 문제를 못 잡는다.
  - [동작] E2E_TARGET=dev|k3s 로 대상 전환, 여정(가입·로그인 수단·글·댓글·검색·첨부·관리자·계정 연결·세션 만료)을 시나리오로, 화면마다 axe.
  - [확인] k3s 대상 실행 결과·브라우저별 통과 수를 노트에.
  - [한계] 실제 소셜 로그인은 제공자 콘솔이 필요해 스텁 제공자로만(실연동은 TASK-52).

## 근거
- 2026-11-30 유저 지시: "시스템 경계면을 나누고 그 경계면들에 대해 모든 테스트를 진행해 테스트 피라미드 적용 — 모든 코드부터 유저에게 닿는 순간까지", 도구·저장소 선택은 [왜][동작][확인][한계] 4절로 기록.
- 현황 조사(2026-11-30, 문서 '게시판 플랫폼 프로젝트 한눈에 보기' [확인] 절): 백엔드 888(단위 약 134 · 전체 기동 통합 약 90클래스), 프론트 vitest 577, E2E 8(CI 밖), 셸·인프라 약 700, 계약 테스트 0, 비기능·배포 후 자동 검사 0 — 마름모꼴.
- 메모리: 8GB 맥·5GB VM. 무거운 검사(변이·DAST·부하)는 커밋 훅 make test 에 넣지 않고 별도 make 타깃으로 둔다.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 사용자 여정 목록(docs/test-boundaries.md)의 각 여정에 E2E 시나리오가 있다
- [ ] #2 chromium·firefox·webkit·모바일 뷰포트 프로젝트로 돈다(VM 메모리 안에서 순차)
- [ ] #3 E2E_TARGET=k3s 로 board.local ingress 대상 실행이 통과한다(TASK-37 의 프론트 서버 이후)
- [ ] #4 E2E 각 화면에서 axe 위반 0
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 브라우저·대상별 결과를 노트에 첨부
- [ ] #2 독립 리뷰 서브에이전트 지적 반영
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저 지시.
### Objective
E2E 8, 한 브라우저, CI 밖.
### Assessment
k3s 대상은 TASK-37 뒤에 가능 — 의존.
### Plan
1. 여정 목록 2. 시나리오 3. 브라우저 프로젝트 4. k3s 대상
<!-- SECTION:PLAN:END -->
