---
id: DRAFT-29
title: '[테스트] 빌드·이미지·플랫폼 실측 테스트(이미지 기동·k3s 스모크 자동)'
status: Draft
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-11-30T04:54:00Z'
labels:
  - test
  - platform
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 목표
가짜 명령 셸 테스트(약 630)는 많지만 실제 이미지 기동·k3s 스모크·마이그레이션 Job 은 수동이다. 실측 계층을 자동화한다.

## 도구 선택 (4절)
- podman(이미지 빌드·기동 스모크) + 기존 make k8s-up/smoke 를 test-platform 타깃으로
  - [왜] 문서상으로만 검증된 경로(이미지·ingress·Job)가 실제로 돈다는 증거가 없었다(TASK-36 에서 실측으로만 드러난 결함 4건).
  - [동작] test-platform: 이미지 빌드 → 컨테이너 기동 → health → k3s up → smoke → stop, 메모리·부하를 기록.
  - [확인] 실 VM 실행 로그를 노트에.
  - [한계] 무겁고(수 분·2GB+) VM 에 묶여 커밋 훅 밖.

## 근거
- 2026-11-30 유저 지시: "시스템 경계면을 나누고 그 경계면들에 대해 모든 테스트를 진행해 테스트 피라미드 적용 — 모든 코드부터 유저에게 닿는 순간까지", 도구·저장소 선택은 [왜][동작][확인][한계] 4절로 기록.
- 현황 조사(2026-11-30, 문서 '게시판 플랫폼 프로젝트 한눈에 보기' [확인] 절): 백엔드 888(단위 약 134 · 전체 기동 통합 약 90클래스), 프론트 vitest 577, E2E 8(CI 밖), 셸·인프라 약 700, 계약 테스트 0, 비기능·배포 후 자동 검사 0 — 마름모꼴.
- 메모리: 8GB 맥·5GB VM. 무거운 검사(변이·DAST·부하)는 커밋 훅 make test 에 넣지 않고 별도 make 타깃으로 둔다.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 make test-platform 이 백엔드 이미지를 빌드·기동해 health UP 을 확인한다
- [ ] #2 make test-platform 이 k3s up → smoke(board.local 포함) → stop 을 자동으로 돌리고 실패하면 원인(부하·단계)을 출력한다
- [ ] #3 마이그레이션 Job 실패를 일부러 일으킨 실행에서 k8s-up 이 Job 로그와 함께 실패한다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 실 VM 실행 로그를 노트에 첨부
- [ ] #2 독립 리뷰 서브에이전트 지적 반영
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저 지시.
### Objective
실측 계층 수동.
### Assessment
TASK-36 실측에서 결함이 계속 나왔다 → 자동화 가치 큼.
### Plan
1. 이미지 스모크 2. k3s 스모크 묶기 3. Job 실패 경로
<!-- SECTION:PLAN:END -->
