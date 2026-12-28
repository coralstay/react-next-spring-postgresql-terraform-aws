---
id: TASK-126
title: '[리팩토링] I2-2 인프라 — locals 를 locals.tf 로(dns_cert·platform·k3s_node)'
status: To Do
assignee: []
created_date: '2026-12-28T06:44:00Z'
updated_date: '2026-12-28T06:44:00Z'
labels:
  - quality
  - refactor
dependencies: []
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
priority: low
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 인프라 절의 후보 단위 I2-2.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- TF-13: 1 곳(`infra/main/modules/dns_cert/main.tf` 의 `locals`(7행)가 17행의 `data.aws_route53_zone.existing` 을 앞서 참조한다 — 리소스가 데이터 소스를 앞서 참조하는 곳은 0. 판정: 데이터 소스 → 그것을 참조하는 locals → 리소스 순이면 TF-13·TF-14 를 함께 지킨 것으로 본다)
- TF-14: 7 파일(여러 파일이 쓰는 locals 12 개가 `locals.tf` 가 아닌 `infra/main/main.tf`·`ci_oidc`·`cognito`·`dns_cert`·`uploads` 의 `main.tf`, `infra/platform/main.tf`, `k3s_node/main.tf` 에 있다. 한 파일만 쓰는 locals 앞에 리소스가 오는 곳은 0 — `backend_host`·`k3s_node` 처럼 locals 가 참조하는 데이터 소스만 앞에 있는 꼴은 TF-13 을 따른 것이라 세지 않는다)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 같은 일을 `dns_cert`·`infra/platform` 루트·`k3s_node` 에(main.tf 3·새 locals.tf 3) — `dns_cert` 의 locals 가 데이터 소스보다 앞서 참조하는 것(TF-13)도 함께 풀린다
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 TF-13, TF-14 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(infra/main/modules/dns_cert/tests/dns_cert.tftest.hcl, infra/platform/tests/platform.tftest.hcl, infra/platform/modules/k3s_node/tests/k3s_node.tftest.hcl)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 I2-2(인프라): 규칙 TF-13, TF-14, 예상 파일 6 개, 지킬 테스트 `infra/main/modules/dns_cert/tests/dns_cert.tftest.hcl`, `infra/platform/tests/platform.tftest.hcl`, `infra/platform/modules/k3s_node/tests/k3s_node.tftest.hcl`, 위험 낮음, 우선순위 3. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 모양만 바꾸고 동작은 그대로 둔다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
