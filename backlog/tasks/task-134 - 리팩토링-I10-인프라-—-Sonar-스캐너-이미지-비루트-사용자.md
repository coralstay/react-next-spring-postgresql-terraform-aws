---
id: TASK-134
title: '[리팩토링] I10 인프라 — Sonar 스캐너 이미지 비루트 사용자'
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
품질 3단계(리팩토링) — docs/refactor-gap.md 인프라 절의 후보 단위 I10.
유저(2026-12-28): 격차 측정이 끝난 뒤 후보 단위를 모두 카드로 연다("모두 진행"). 카드 하나 = push 승인 하나(2026-12-25 결정).

재 둔 격차(잰 커밋 기준, 시작할 때 다시 잰다):
- DF-4: 1 곳(스캐너 이미지에 `USER` 가 없어 root 로 돈다 — VM 의 rootless podman 이면 컨테이너 root 는 VM 사용자지만, podman 이 없어 docker 로 넘어가면(`scripts/_sonar.sh` — CI 의 `sonar.yml` 도 같은 스크립트) 진짜 root 다. 저장소를 `-v` 로 붙여 분석 결과를 쓴다. backend 는 `USER 10001:10001`)
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 스캐너 이미지를 root 아닌 사용자로 — `USER` 를 더하고, 붙인 저장소에 분석 결과를 쓸 수 있게 `scripts/sonar.sh` 의 실행에 `--userns=keep-id` 같은 사용자 맞춤을 함께 바꾼다(실행 줄을 글자 그대로 보는 `sonar_test.sh` 검사도)
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 DF-4 격차가 이 단위 몫만큼 줄었고, 그 수로 격차 행을 고친다
- [ ] #3 지킬 테스트(scripts/test/sonar_test.sh)와 make test(VM)가 녹색이고, 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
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
단위 I10(인프라): 규칙 DF-4, 예상 파일 3 개, 지킬 테스트 `scripts/test/sonar_test.sh`, 위험 중간, 우선순위 3. 규칙 본문은 docs/conventions.md, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
I10: rootless podman 에서 컨테이너 안 사용자를 바꾸면 붙인 저장소(`-v "$ROOT:/usr/src"`)에 분석 결과(`.scannerwork`)를 쓰지 못할 수 있다 — 실행 쪽 사용자 맞춤을 함께 바꾸고 VM 의 `make sonar-scan` 과 docker 로 도는 CI 의 `sonar.yml` 을 둘 다 한 번 돌려 본다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 이 단위 규칙 밖의 손질, 새 도구 설정 파일.
<!-- SECTION:PLAN:END -->
