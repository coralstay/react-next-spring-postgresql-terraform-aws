---
id: TASK-143
title: '[리팩토링] S11-3 셸·Make — 실행 스크립트 함수 설명(k-v)·설명 검사'
status: To Do
assignee: []
created_date: '2026-12-31T17:06:00Z'
updated_date: '2027-01-01T05:47:00Z'
labels:
  - quality
  - refactor
dependencies:
  - TASK-141
  - TASK-142
references:
  - >-
    backlog/decisions/decision-13 -
    셸-구조-함수-설명·main·readonly-는-실행-스크립트-몫-·-대문자-전역-·-eval-예외.md
documentation:
  - backlog/docs/doc-5 - 관례-범위-정의-—-기술마다-관례가-무엇을-뜻하는가-2026-12-25.md
priority: medium
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
품질 3단계(리팩토링) — docs/refactor-gap.md 셸·Make 절의 후보 단위 S11-3.
TASK-95(단위 S4) 결정 decision-13(2027-01-01, 유저 선택): 함수 설명(SH-6)은 실행 스크립트·라이브러리의 여러 줄 함수에만, 함수 위치·main·readonly(SH-7·SH-8·SH-10)는 실행 스크립트에만 요구한다. 테스트 스크립트(와 SH-7·8·10 의 라이브러리)는 예외다.

재 둔 격차(TASK-95 가 잰 커밋 기준, 시작할 때 다시 잰다):
- SH-6: 실행 스크립트 `scripts/[k-v]*.sh` 5 파일(`k8s` 9 · `vm` 7 · `sonar` 4 · `k8s-validate` 1 · `put-secrets` 1), 22 함수 — 여러 줄 함수인데 바로 위 주석도 `# ---- N` 표식도 없다
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 함수 바로 위 주석이나 줄 끝 `# ---- N` 표식·파일 끝 번호 노트로, 뻔하고 짧지 않은 여러 줄 함수마다 하는 일·쓰는 전역·인자·출력·반환값을 적는다 — 코드 동작은 바꾸지 않는다
- [ ] #2 바꾼 뒤 refactor-gap.md 의 잰 방법으로 다시 재어 SH-6 격차가 이 단위 몫만큼 줄었고 그 수로 격차 행을 고친다(이 단위가 끝나면 격차 행 후보 칸과 단위 표에서 S11-3 을 지운다)
- [ ] #3 지킬 테스트(scripts/test/repo_test.sh · scripts/test/k8s_test.sh · scripts/test/vm_test.sh · scripts/test/sonar_test.sh · scripts/test/deploy_test.sh)와 make test(VM)가 녹색이고 바꾸기 전과 동작이 같다(필요하면 그것을 보이는 테스트를 먼저 더한다)
- [ ] #4 S11-1·S11-2 뒤에 실행 스크립트·라이브러리(테스트 밖 추적 *.sh)의 여러 줄 함수마다 바로 위 주석이나 `# ---- N` 표식이 있는지 보는 검사(역방향 사본 포함)를 repo_test.sh 에 더하고 SH-6 격차 행을 '격차 없음(저장소 결정 decision-13 …)' 으로 고친다
독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 make test(VM) all tests passed 기록이 노트에 있다
- [ ] #2 독립 리뷰 서브에이전트 지적 반영 기록이 노트에 있다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저(2027-01-01) TASK-95 에서 S4 를 '실행·라이브러리만(SH-6) · 실행 스크립트만(SH-7·8·10)'으로 골랐다(decision-13). 유저는 enclave 승인 창에서 카드·코드를 보며 push 를 승인한다.
### Objective
단위 S11-3(셸·Make): 규칙 SH-6, 예상 파일 7 개, 지킬 테스트 `scripts/test/repo_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/vm_test.sh`, `scripts/test/sonar_test.sh`, `scripts/test/deploy_test.sh`, 위험 낮음, 우선순위 2. 규칙 본문과 결정은 docs/conventions.md 셸 절 부딪힘 표·decision-13, 격차와 잰 명령은 docs/refactor-gap.md.
### Assessment
위험 낮음 — 동작은 그대로 둔다. 새 주석·표식은 source-header 검사(표식·노트 1:1)를 지켜야 한다.
### Plan
1. 시작할 때 격차를 다시 잰다(잰 커밋 이후 바뀌었을 수 있다).
2. 동작을 묶는 테스트가 얇으면 먼저 더한다.
3. 바꾸고, 다시 재어 격차 행을 고친다.
4. make test(VM) 녹색, 독립 리뷰 반영.
범위 밖: 테스트 스크립트 함수(decision-13 예외), 한 줄 함수, 이 단위 파일 밖 함수, 함수 몸통 손질.
<!-- SECTION:PLAN:END -->
