---
id: TASK-87
title: '[품질] 관례 문서 (4/4 인프라) — docs/conventions.md 인프라 절'
status: In Progress
assignee: []
created_date: '2026-12-25T03:03:00Z'
updated_date: '2026-12-27T16:19:00Z'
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
- [x] #1 docs/conventions.md 에 인프라 절이 있고, 빌드·설정 파일에서 뽑은 이 영역 기술마다 소절이 있는지 테스트가 확인한다
- [x] #2 인프라 절의 모든 규칙에 공식 출처 링크·확인 날짜·문서 버전과 검사 방법(도구 이름 또는 '사람 판단')이 있다
- [x] #3 인프라 절에서 저장소 결정과 부딪히는 관례가 목록으로 있고 각각 실제 있는 결정·문서를 가리킨다(없으면 '없음'으로 적는다)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [x] #1 make test(VM) all tests passed 기록이 노트에 있다
- [x] #2 독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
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

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
AC #1: docs/conventions.md ## 인프라 — 추적 파일 경로(infra_files: tf·hcl·tfvars·YAML(backlog/ 빼고)·Dockerfile·Containerfile)를 infra_classify 가 소절·제외로 나눠 기술 5개(Terraform·Kubernetes·Compose·Dockerfile·GitHub Actions)를 뽑고, 소절이 그 목록과 맞는지 conventions_test 가 본다(모르는 YAML 이면 실패). Dockerfile·GitHub Actions 는 카드의 셋 밖 — 유저 결정(2026-12-28, 'Add both')으로 넣었다. 제외: Infracost 설정·AWS 프로바이더 리소스 인자·Kustomize, 규칙으로 두지 않은 doc-5 항목(Standard Module Structure·TFLint·k8s 이름 DNS 규칙·requests/limits·docker compose config)은 사유를 적었다.
AC #2: 규칙 42개(TF-1~15·K8-1~10·CO-1~5·DF-1~7·GA-1~5) 모두 공식 출처 링크(앵커 확인)·확인 날짜와 판(Terraform 웹 v1.17.x·저장소 CLI 1.16.0, Kubernetes 웹 v1.38·k3s v1.36.4, Docker·GitHub 은 판 표시 없음)·검사(terraform fmt·validate·test, kubeconform, actionlint, grep, 사람 판단). 기술별 허용 출처·검사 칸 꼴을 conventions_test 가 본다(TASK-87#2).
AC #3: 부딪히는 관례 1행 — GA-2(남의 액션은 커밋 SHA) ↔ README '### GitHub Actions 설정'·ci.yml 머리말(메이저 판 태그). 결정 문서 없이 다른 곳은 눈에 띈 예로: TF-3 versions.tf 12곳, TF-5 출력 type 0/99(1.15 부터라 required_version >= 1.10 과 부딪힘 — 결정 필요), K8-6, CO-1, CO-4, DF-3. 격차 없음: TF-8·TF-9.
독립 리뷰 서브에이전트 지적 반영: 12건 모두 4b2ed5d(2/3) — 틀린 예 TF-8·TF-9 바로잡기, TF-5 type 과 판 충돌, doc-5 항목 규칙 추가(TF-12~15·K8-9·K8-10) 또는 제외 사유, CO-4 겹치는 운영 파일, GA-3 중괄호·검사 actionlint, K8-1 검사 한계, K8-6·GA-1·DF-6 문구, 판 서술 근거, GA-2 링크 앵커, 분류를 파일 이름으로·순서 표본·Dockerfile↔Compose 출처 bite.
범위 메모: doc-5 §2 는 Terraform 구조를 versions.tf 로 적어 공식(terraform.tf)과 다르다 — doc-5 는 이 카드 범위 밖이라 고치지 않았다(유저에게 알림). 사본 둘레 링크에 .github 같은 점 항목을 더했다(GA-2 근거 링크 때문).
make test(VM) all tests passed — 4b2ed5d, rc=0(926 s): repo 243·source-header 20·deploy 157·tools 42·vm 146·platform 107·cost 68·sonar 92·conventions 125·test-layers 106 passed, Gradle BUILD SUCCESSFUL, vitest Test Files 62·Tests 826 passed.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
docs/conventions.md 에 ## 인프라 절을 더했다: 추적 파일에서 뽑은 기술 5개(Terraform·Kubernetes·Compose·Dockerfile·GitHub Actions — 뒤 둘은 유저 결정으로 추가) 소절, 규칙 42개마다 공식 출처·확인 날짜와 판·검사 방법, 부딪히는 관례 GA-2 ↔ README·ci.yml(메이저 판 태그), 결정 문서 없는 차이는 눈에 띈 예(TF-3·TF-5·K8-6·CO-1·CO-4·DF-3). conventions_test 에 인프라 분류·형식 검사·망가뜨린 사본 검사 14개, test_layers 에 D1·D2. 독립 리뷰 12건 반영, make test(VM) 녹색(4b2ed5d). 남은 결정: TF-5 출력 type 을 위한 Terraform 최소 판(1.10 → 1.15) 여부, doc-5 의 versions.tf 문구.
<!-- SECTION:FINAL_SUMMARY:END -->
