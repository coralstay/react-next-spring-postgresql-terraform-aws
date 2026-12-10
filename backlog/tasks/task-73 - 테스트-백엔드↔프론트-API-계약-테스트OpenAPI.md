---
id: TASK-73
title: '[테스트] 백엔드↔프론트 API 계약 테스트(OpenAPI)'
status: In Progress
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-12-10T03:03:00Z'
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
- [ ] #1 백엔드가 OpenAPI 스펙을 생성하고 커밋된 contract/openapi.json 과 다르면 테스트가 실패한다
- [ ] #2 프론트 API 클라이언트 타입이 스펙에서 생성되고, 생성물이 낡으면 테스트가 실패한다
- [ ] #3 프론트 MSW 핸들러의 모든 응답이 스펙 스키마(성공·오류 본문)로 검증되고 어긋나면 실패한다
- [ ] #4 오류 계약(ErrorContract 코드 목록)이 스펙에 포함되고 프론트 오류 매핑이 그 목록과 일치한다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 필드 변경 변이로 계약 테스트가 실패하는 출력을 노트에 첨부
- [ ] #2 make test(VM) 녹색 요약을 노트에 첨부
- [ ] #3 독립 리뷰 서브에이전트 지적 반영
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
