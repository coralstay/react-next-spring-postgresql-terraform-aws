---
id: DRAFT-27
title: '[품질] 관례 문서 (4/4 인프라) — docs/conventions.md 인프라 절'
status: Draft
assignee: []
created_date: '2026-12-25T03:03:00Z'
labels:
  - quality
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 왜
유저(2026-12-25): 사용 기술의 공식 관례를 문서로 모으고(1단계) → 지금 코드와의 격차를 재고(2단계) → 영역별로 리팩토링(3단계)한다. 유저는 enclave-ssh-queue 승인 창에서 카드·코드(P4Merge)를 보며 AC 단위로 push 를 승인하려 한다(2026-12-25 결정). push 훅(pre_push_check)은 task/<ID> 카드가 Done 일 때만 push 를 허용하므로, 원래 TASK-82·TASK-83 을 영역별 카드 4개씩으로 나눠 카드 하나 = push 승인 하나가 되게 했다(유저 승인 2026-12-25).

이 카드는 1단계(관례 문서)의 4/4: 인프라. 영역: infra/(bootstrap·main 모듈 7개·platform): tf 54개·hcl 17개, deploy/k8s 매니페스트, compose.
도구 후보: terraform fmt -check, terraform validate, (제안) tflint·kubeconform.
<!-- SECTION:DESCRIPTION:END -->
