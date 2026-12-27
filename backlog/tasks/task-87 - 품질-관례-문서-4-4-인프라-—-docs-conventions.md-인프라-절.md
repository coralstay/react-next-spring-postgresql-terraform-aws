---
id: TASK-87
title: '[품질] 관례 문서 (4/4 인프라) — docs/conventions.md 인프라 절'
status: In Progress
assignee: []
created_date: '2026-12-25T03:03:00Z'
updated_date: '2026-12-27T15:03:00Z'
labels:
  - quality
dependencies:
  - TASK-84
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 왜
유저(2026-12-25): 사용 기술의 공식 관례를 문서로 모으고(1단계) → 지금 코드와의 격차를 재고(2단계) → 영역별로 리팩토링(3단계)한다. 유저는 enclave-ssh-queue 승인 창에서 카드·코드(P4Merge)를 보며 AC 단위로 push 를 승인하려 한다(2026-12-25 결정). push 훅(pre_push_check)은 task/<ID> 카드가 Done 일 때만 push 를 허용하므로, 원래 TASK-82·TASK-83 을 영역별 카드 4개씩으로 나눠 카드 하나 = push 승인 하나가 되게 했다(유저 승인 2026-12-25).

이 카드는 1단계(관례 문서)의 4/4: 인프라. 영역: infra/(bootstrap·main 모듈 7개·platform): tf 54개·hcl 17개, deploy/k8s 매니페스트, compose.
도구 후보: terraform fmt -check, terraform validate, (제안) tflint·kubeconform.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 docs/conventions.md 에 인프라 절이 있고, 빌드·설정 파일에서 뽑은 이 영역 기술마다 소절이 있는지 테스트가 확인한다
- [ ] #2 인프라 절의 모든 규칙에 공식 출처 링크·확인 날짜·문서 버전과 검사 방법(도구 이름 또는 '사람 판단')이 있다
- [ ] #3 인프라 절에서 저장소 결정과 부딪히는 관례가 목록으로 있고 각각 실제 있는 결정·문서를 가리킨다(없으면 '없음'으로 적는다)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 make test(VM) all tests passed 기록이 노트에 있다
- [ ] #2 독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저(2026-12-25): 사용 기술의 공식 관례를 문서로 모으고(1단계) → 지금 코드와의 격차를 재고(2단계) → 영역별로 리팩토링(3단계)한다. 유저는 enclave-ssh-queue 승인 창에서 카드·코드(P4Merge)를 보며 AC 단위로 push 를 승인하려 한다(2026-12-25 결정). push 훅(pre_push_check)은 task/<ID> 카드가 Done 일 때만 push 를 허용하므로, 원래 TASK-82·TASK-83 을 영역별 카드 4개씩으로 나눠 카드 하나 = push 승인 하나가 되게 했다(유저 승인 2026-12-25).
### Objective
관례의 뜻·갈래·볼 출처는 doc-5(관례 범위 정의)를 따른다. 영역: infra/(bootstrap·main 모듈 7개·platform): tf 54개·hcl 17개, deploy/k8s 매니페스트, compose. 대상 기술: Terraform(HashiCorp 스타일 가이드·모듈 구조), Kubernetes 매니페스트 권장 관례(공식 문서), Compose 사양. 저장소에 코드 모양 기준 문서가 없고, 이미 정한 것은 backlog/decisions(1~11)·source-header 주석 규칙(TASK-68·78)·docs/test-boundaries.md 다.
### Assessment
공식 출처만 근거로, 이 저장소가 실제로 쓰는 것에 대한 규칙만 담는다. 규칙마다 기계 검사 가능 여부를 적어 두면 격차 측정 카드가 바로 명령이 된다. 저장소 결정과 부딪히면 저장소 결정 우선.
### Plan
1. 검사부터: conventions_test.sh 에 이 영역 기술 목록(빌드·설정 파일에서 뽑기)과 절이 맞는지 검사를 더한다.
2. docs/conventions.md 에 이 영역 절을 더한다.
3. 기술마다 공식 출처를 웹에서 확인해 이름 짓기·구조·오류 처리·테스트 모양·포맷 규칙을 모으고 확인 날짜·버전을 적는다.
4. make test(VM) 녹색, 독립 리뷰 서브에이전트(출처·규칙 정확성) 반영.
범위 밖: 코드 변경, 새 도구 도입, 다른 영역.
<!-- SECTION:PLAN:END -->
