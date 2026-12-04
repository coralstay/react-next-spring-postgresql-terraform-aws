---
id: DRAFT-30
title: '[테스트] 비기능 — 부하(k6)·DAST(ZAP)·배포 후 자동 확인'
status: Draft
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-11-30T04:54:00Z'
labels:
  - test
  - nfr
  - security
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 목표
보안·성능·배포 후 확인 계층을 만든다. 의존성·비밀·이미지·IaC 스캔은 기존 TASK-40(공급망·CI 보안), 전체 보안 점검은 TASK-51 과 겹치므로 그 카드로 연결하고 여기서는 부하·DAST·배포 후 확인만.

## 도구 선택 (4절)
- k6(부하), OWASP ZAP baseline(DAST), smoke_test.sh 의 배포 후 자동 실행
  - [왜] 성능 회귀·노출된 취약 헤더·배포 직후 깨짐을 잡는 자동 검사가 없다.
  - [동작] test-nfr: k3s 대상 k6 시나리오(목록·상세·검색·쓰기) p95·오류율 임계, ZAP baseline 이 높은 위험 0, 배포 스크립트 끝에 smoke_test.sh.
  - [확인] 임계 초과·위험 경고를 일부러 만든 실행이 실패하는지.
  - [한계] 8GB 맥에서 부하 수치는 상대 비교(회귀)용, 절대 용량 계획은 TASK-52·61.

## 근거
- 2026-11-30 유저 지시: "시스템 경계면을 나누고 그 경계면들에 대해 모든 테스트를 진행해 테스트 피라미드 적용 — 모든 코드부터 유저에게 닿는 순간까지", 도구·저장소 선택은 [왜][동작][확인][한계] 4절로 기록.
- 현황 조사(2026-11-30, 문서 '게시판 플랫폼 프로젝트 한눈에 보기' [확인] 절): 백엔드 888(단위 약 134 · 전체 기동 통합 약 90클래스), 프론트 vitest 577, E2E 8(CI 밖), 셸·인프라 약 700, 계약 테스트 0, 비기능·배포 후 자동 검사 0 — 마름모꼴.
- 메모리: 8GB 맥·5GB VM. 무거운 검사(변이·DAST·부하)는 커밋 훅 make test 에 넣지 않고 별도 make 타깃으로 둔다.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 make test-nfr 의 k6 시나리오가 p95·오류율 임계를 넘으면 실패한다(기준선은 노트에)
- [ ] #2 ZAP baseline 이 k3s 대상에서 High 위험 0 이고 결과 보고서를 남긴다
- [ ] #3 배포 스크립트·워크플로가 배포 끝에 smoke_test.sh 를 자동으로 돌리고 실패하면 롤백 경로로 간다
- [ ] #4 의존성·비밀·이미지·IaC 스캔 항목이 TASK-40 AC 에 있는지 확인하고 없으면 그 카드에 추가 제안
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 k6·ZAP 결과를 노트에 첨부
- [ ] #2 독립 리뷰 서브에이전트 지적 반영
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저 지시.
### Objective
비기능 0, 배포 후 수동.
### Assessment
k3s 대상이 필요해 TASK-36·37 뒤.
### Plan
1. k6 2. ZAP 3. 배포 후 smoke 4. TASK-40 연결
<!-- SECTION:PLAN:END -->
