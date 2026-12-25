---
id: TASK-82
title: '[품질] 사용 기술 관례 문서(docs/conventions.md) — 공식 출처로 모은 이름·구조·오류·테스트 관례'
status: To Do
assignee: []
created_date: '2026-12-24T15:51:00Z'
updated_date: '2026-12-25T04:19:00Z'
labels:
  - quality
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 왜
유저(2026-12-25): "사용한 기술들의 관례들을 찾고 이걸 문서로 가져온 다음 그 기준대로 리팩토링해서 코드 가독성을 높이자". 지금 저장소에는 코드 모양의 기준 문서가 없다 — 주석 형식(source-header, TASK-68·TASK-78)과 결정 문서(backlog/decisions)는 있지만 이름 짓기·구조·오류 처리·테스트 모양 같은 언어·프레임워크 관례는 사람마다 기억에 의존한다. 기준 없이 리팩토링하면 "읽기 좋다"가 취향 싸움이 되고, 다음 사람(에이전트 포함)이 같은 모양을 이어 가지 못한다.

유저가 고른 순서(2026-12-24): 1) 공식 관례를 출처와 함께 문서로 모은다 → 2) 지금 코드와의 격차를 잰다 → 3) 영역별로 작게, 테스트로 지키며 리팩토링한다. 이 카드는 1)이다.

## 대상 기술(2026-12-25 저장소 기준 — 착수 때 빌드 파일로 다시 센다)
- 백엔드: Java 25, Spring Boot 4.1.1(Data JPA·Actuator·Security 등), Gradle Kotlin DSL, Flyway, JUnit 5·Testcontainers
- 프론트: Next.js 16.4.3, React 19.3, TypeScript 5, Tailwind 4, vitest 5, ESLint 9(flat config)
- 셸: Bash 스크립트(scripts/·deploy/), Makefile
- 인프라: Terraform(infra/), k8s 매니페스트·Podman/compose(deploy/)

## 범위
- docs/conventions.md 하나(기술마다 절). 규칙마다 공식 출처(문서 URL·버전)와 "도구로 자동 검사 가능한지(어떤 도구)"를 적는다.
- 이 저장소가 이미 정한 것(decision 문서, source-header 규칙, test-boundaries.md)과 부딪히는 관례는 지우지 말고 "저장소 결정 우선"으로 표시하고 근거를 링크한다.
- 범위 밖: 코드 변경(격차 측정·리팩토링은 다음 카드), 주석 형식(source-header 의 몫), 새 린터 도입 결정(격차 측정 카드에서 제안).

## 받아들임 조건 제안
1. 빌드·설정 파일에서 뽑은 대상 기술마다 docs/conventions.md 에 절이 있다(목록과 문서 절이 맞는지 테스트가 확인).
2. 모든 규칙에 공식 출처 링크와 확인한 날짜·버전이 있다.
3. 규칙마다 자동 검사 도구(있으면) 또는 "사람 판단"이 표시돼 있다.
4. 저장소 결정과 부딪히는 관례가 목록으로 정리돼 있고 각각 결정 문서를 가리킨다.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 빌드·설정 파일에서 뽑은 대상 기술마다 docs/conventions.md 에 절이 있고, 목록과 절이 맞는지 테스트가 확인한다
- [ ] #2 모든 규칙에 공식 출처 링크와 확인한 날짜·문서 버전이 있다
- [ ] #3 규칙마다 자동 검사 도구 이름 또는 '사람 판단'이 표시돼 있다
- [ ] #4 저장소 결정과 부딪히는 관례가 목록으로 있고 각각 실제 있는 결정·문서를 가리킨다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 make test(VM) all tests passed 기록이 노트에 있다
- [ ] #2 독립 리뷰 서브에이전트(출처·규칙 정확성) 지적 반영 기록이 노트에 있다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
2026-12-25 유저가 "사용한 기술들의 관례를 찾아 문서로 가져온 다음 그 기준대로 리팩토링해 가독성을 높이자"고 했고, 1)관례 문서 → 2)격차 측정 → 3)영역별 리팩토링 순서를 승인했다. 이 카드는 1). 유저가 승격 승인(2026-12-25).
### Objective
2026-12-25 저장소: java 391 · tsx 95 · ts 53 · tf 54(+hcl 17) · sh 43 · sql 16 · yml/yaml 19 파일. 백엔드 Java 25 + Spring Boot 4.1.1(Gradle Kotlin DSL), 프론트 Next.js 16.4.3 · React 19.3 · TypeScript 5 · Tailwind 4 · vitest 5 · ESLint 9(frontend/eslint.config.mjs 하나뿐), Terraform(infra/bootstrap·main(모듈 7개)·platform), Bash(scripts/·deploy/), Makefile, k8s 매니페스트, Flyway SQL. 린터 설정은 ESLint 말고 없다(checkstyle·tflint·.editorconfig·.shellcheckrc 없음 — shellcheck 는 테스트에서 기본 설정으로 돈다). 코드 모양 기준 문서도 없다. 이미 정한 것: backlog/decisions(1~11), source-header 주석 규칙(TASK-68·78), docs/test-boundaries.md.
### Assessment
기준 없이 리팩토링하면 "읽기 좋다"가 취향이 된다. 공식 출처(언어·프레임워크 공식 문서, 공식 스타일 가이드)만 근거로 삼고, 규칙마다 기계로 잴 수 있는지를 적어 두면 2)단계 격차 측정이 바로 도구 명령이 된다. 문서가 끝없이 커지지 않도록 "이 저장소에서 실제로 쓰는 것"에 대한 규칙만 담는다(쓰지 않는 기능의 관례는 뺀다). 저장소 결정과 부딪히면 저장소 결정이 우선이고 문서에 근거를 단다.
### Plan
1. 검사부터: 빌드·설정 파일(backend/build.gradle.kts, frontend/package.json, infra/**/*.tf, scripts·deploy 의 *.sh, Makefile, deploy/k8s, Flyway)에서 대상 기술 목록을 뽑아 docs/conventions.md 의 절과 맞는지, 규칙마다 출처 URL·확인 날짜/버전·검사 방법(도구 이름 또는 "사람 판단") 칸이 비지 않았는지, "저장소 결정 우선" 항목이 존재하는 decision/문서를 가리키는지 보는 테스트를 repo_test 쪽에 만든다(표식 AC 번호).
2. 기술마다 공식 출처를 웹에서 확인해 규칙을 모은다: 이름 짓기, 파일·패키지 구조, 오류 처리, 테스트 모양, 포맷. 확인한 날짜와 문서 버전을 적는다.
3. 저장소 결정과 부딪히는 관례를 표로 모아 결정 문서를 링크한다.
4. docs/conventions.md 에 source-header 머리를 단다. make test(VM) 녹색, 독립 리뷰 서브에이전트로 출처·규칙 정확성 검토 후 반영.
범위 밖: 코드 변경, 새 린터 도입(다음 카드에서 제안), 주석 형식(source-header 몫).
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-25 유저 결정(AC 단위 push)에 따라 영역별 카드 4개(관례 문서 1/4~4/4, DRAFT-24~27)로 나눴다 — push 훅이 Done 카드만 push 를 허용하므로 카드 하나 = push 승인 하나. 이 카드는 보관.
<!-- SECTION:NOTES:END -->
