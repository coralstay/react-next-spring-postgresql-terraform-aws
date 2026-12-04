---
id: DRAFT-31
title: '[품질] source-header Q001 4절([왜][동작][확인][한계]) 적용'
status: Draft
assignee: []
created_date: '2026-11-30T04:54:00Z'
updated_date: '2026-11-30T04:54:00Z'
labels:
  - source-header
  - quality
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 배경
source-header 도구에 Q001(헤더 바로 아래 4절, --strict 에서 오류)이 생겼다(source-header TASK-44). 이 저장소 TASK-68 테스트의 lint --strict 가 맥에서 478파일 Q001 로 실패(VM 은 실행 파일이 없어 건너뜀). 유저 결정(2026-11-30): 새 카드로 4절 적용.

## 범위
- 실행 소스·테스트 파일(md·yml·toml 제외, README 의 규칙 그대로). 기존 [설계 메모] 내용은 4절로 옮기고 남는 자유 서술은 4절 뒤.
- 사실만: 근거(카드·decision·커밋·테스트) 없으면 [확인] 미검증 — <이유>, [한계] 알려진 한계 없음(날짜).

## 방식
TASK-68 과 같다: 디렉터리별 서브에이전트, 코드 무변경 검사(이번 구간 BASE→END 고정), 무작위 표본 30 × 여러 회 검토.

## 비즈니스 규칙
- B1 (AC #1) 4절은 근거가 있는 사실만 쓴다

## 근거
- 2026-11-30 유저 지시: "시스템 경계면을 나누고 그 경계면들에 대해 모든 테스트를 진행해 테스트 피라미드 적용 — 모든 코드부터 유저에게 닿는 순간까지", 도구·저장소 선택은 [왜][동작][확인][한계] 4절로 기록.
- 현황 조사(2026-11-30, 문서 '게시판 플랫폼 프로젝트 한눈에 보기' [확인] 절): 백엔드 888(단위 약 134 · 전체 기동 통합 약 90클래스), 프론트 vitest 577, E2E 8(CI 밖), 셸·인프라 약 700, 계약 테스트 0, 비기능·배포 후 자동 검사 0 — 마름모꼴.
- 메모리: 8GB 맥·5GB VM. 무거운 검사(변이·DAST·부하)는 커밋 훅 make test 에 넣지 않고 별도 make 타깃으로 둔다.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 source-header lint --strict . 이 오류 0(Q001·N001 포함)
- [ ] #2 기존 [설계 메모] 정보가 4절·자유 서술로 옮겨지고 유실이 없다(TASK-68 과 같은 대조)
- [ ] #3 이 카드 구간의 코드 줄 무변경이 고정 구간 검사로 증명된다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 description·4절 무작위 표본 30 × 3회 이상 검토 기록
- [ ] #2 make test(VM) 녹색 요약을 노트에 첨부
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저 결정(2026-11-30) 새 카드로 4절.
### Objective
478파일 Q001.
### Assessment
TASK-68 방식 재사용.
### Plan
1. 디렉터리별 적용 2. 검증 3. 표본 검토
<!-- SECTION:PLAN:END -->
