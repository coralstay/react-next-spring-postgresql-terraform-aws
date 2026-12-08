---
id: TASK-72
title: '[테스트] 백엔드 단위·슬라이스 확대(서비스 단위·@WebMvcTest·@DataJpaTest)'
status: In Progress
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-12-08T09:39:00Z'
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
- [ ] #1 post·comment·like·attachment·admin·auth 서비스의 분기(권한·상태·경계값·오류)가 단위 테스트로 덮인다(서비스 클래스마다 단위 테스트 파일)
- [ ] #2 주요 컨트롤러가 @WebMvcTest 로 요청 검증·오류 계약(ErrorContract)·상태 코드를 확인한다
- [ ] #3 저장소 쿼리(검색·정렬·잠금 쿼리)가 @DataJpaTest + Testcontainers 슬라이스로 확인된다
- [ ] #4 백엔드 단위+슬라이스 테스트 수가 통합 테스트 수보다 많아진다(피라미드 바닥)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 make test(VM) 녹색 요약을 노트에 첨부
- [ ] #2 독립 리뷰 서브에이전트 지적 반영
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
