---
id: DRAFT-24
title: '[품질] 사용 기술 관례 문서(docs/conventions.md) — 공식 출처로 모은 이름·구조·오류·테스트 관례'
status: Draft
assignee: []
created_date: '2026-12-24T15:51:00Z'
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
