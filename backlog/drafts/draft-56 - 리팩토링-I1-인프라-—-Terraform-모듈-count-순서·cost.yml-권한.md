---
id: DRAFT-56
title: '[리팩토링] I1 인프라 — Terraform 모듈 count 순서·cost.yml 권한'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 인프라 절의 후보 단위 I1.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- TF-1: 3 곳(count 가 `source` 뒤에 오는 모듈 블록 — `infra/main/main.tf` 의 `dns_cert`·`ci_oidc`, `infra/platform/main.tf` 의 `lb_node`. 리소스 블록의 `count`·`for_each` 는 모두 맨 앞, `lifecycle` 은 모두 맨 뒤이고 `terraform fmt -check -recursive infra` 는 녹색이다. 메타 인자 뒤 빈 줄은 재지 않았다)
- GA-1: 1 곳(`cost.yml` 이 워크플로 맨 위에서 `pull-requests: write` 를 준다 — 잡이 하나라 효과는 같지만 관례는 맨 위를 읽기로 두고 잡에서 늘린다. 나머지 셋은 맨 위 `contents: read`, `deploy.yml` 은 `deploy` 잡에서만 `id-token: write`)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 작은 손질 둘: 모듈 블록 3 곳의 `count` 를 `source` 앞으로(TF-1), `cost.yml` 의 `pull-requests: write` 를 맨 위에서 `cost` 잡으로(GA-1) — 지금 꼴을 못 박은 `cost_test.sh` 의 TASK-66#5 검사(`t_wf_perms`: 맨 위 쓰기·잡 권한 0)도 함께 바꾼다
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 TF-1, GA-1 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(infra/main/tests/main.tftest.hcl, infra/platform/tests/platform.tftest.hcl, scripts/test/cost_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 I1(인프라): 규칙 TF-1, GA-1, 예상 파일 4 개, 지킬 테스트 `infra/main/tests/main.tftest.hcl`, `infra/platform/tests/platform.tftest.hcl`, `scripts/test/cost_test.sh`, 위험 낮음, 우선순위 2. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 모양만 바꾸고 동작은 그대로 둔다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
