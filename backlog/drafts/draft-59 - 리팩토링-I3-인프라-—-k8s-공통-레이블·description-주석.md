---
id: DRAFT-59
title: '[리팩토링] I3 인프라 — k8s 공통 레이블·description 주석'
status: Draft
assignee: []
created_date: '2026-12-28T06:44:00Z'
updated_date: '2026-12-28T06:44:00Z'
labels:
  - quality
  - refactor
dependencies: []
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 인프라 절의 후보 단위 I3.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- K8-3: 4 곳(Deployment 1·StatefulSet 2 의 `replicas: 1` 과 backend `livenessProbe` 의 `periodSeconds: 10` 은 기본값과 같다 — `replicas` 는 한 벌만 돌린다는 뜻을 적은 것이라 지울지는 사람 판단. `imagePullPolicy: Never`·Job 의 `restartPolicy`·readiness 의 `periodSeconds: 5` 는 기본값이 아니다)
- K8-5: 11 객체(렌더한 객체 모두 최상위 레이블에 공통 레이블이 `app.kubernetes.io/part-of` 하나뿐 — `name` 은 셀렉터·파드 템플릿에만 있고, `instance`·`version`·`component`·`managed-by` 는 0)
- K8-6: 11 객체(`kubernetes.io/description` 주석 0 — 객체 설명은 YAML 주석에만 있다)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 k8s 레이블·주석: 객체 최상위 레이블에 `app.kubernetes.io/name`·`component`, kustomization `labels` 에 `managed-by`(셀렉터에는 넣지 않는다), 객체마다 `kubernetes.io/description` 주석, 기본값과 같은 `replicas: 1` 을 둘지 함께 정한다
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 K8-3, K8-5, K8-6 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(scripts/test/k8s_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 make test(VM) all tests passed 기록이 노트에 있다
- [ ] #2 독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저(2026-12-28) "모두 진행": refactor-gap.md 의 후보 단위를 모두 카드로 연다. 유저는 enclave 승인 창에서 카드·코드를 보며 push 를 승인한다.
### Objective
단위 I3(인프라): 규칙 K8-3, K8-5, K8-6, 예상 파일 6 개, 지킬 테스트 `scripts/test/k8s_test.sh`, 위험 중간, 우선순위 2. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
I3: Deployment·StatefulSet 의 셀렉터(`spec.selector`)와 StatefulSet 의 `volumeClaimTemplates` 는 만든 뒤 바꿀 수 없다 — 새 레이블은 `metadata.labels` 와 파드 템플릿에만 넣고(kustomization `labels` 의 `includeSelectors` 는 지금처럼 끈다) 셀렉터는 그대로 둔다. core kustomization 의 `labels` 는 `includeTemplates: true` 라 렌더에서 minio·postgres 의 `volumeClaimTemplates` 에도 레이블이 들어가므로, 그 묶음에 레이블을 더하면 떠 있는 StatefulSet 에 적용이 Forbidden 으로 거절된다 — 새 레이블은 `includeTemplates` 없는 `labels` 항목으로 따로 넣거나 StatefulSet 을 다시 만드는 절차를 함께 쓴다. 파드 템플릿 레이블이 바뀌면 다음 적용 때 파드가 다시 뜬다. `scripts/k8s.sh` 가 `board.dev/profile` 레이블로 프로필을 고르므로 그 레이블은 건드리지 않는다. `k8s_test.sh` 의 렌더·kubeconform 검사와 VM 의 `make k8s-smoke` 로 본다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
