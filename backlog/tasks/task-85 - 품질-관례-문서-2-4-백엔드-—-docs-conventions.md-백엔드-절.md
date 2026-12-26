---
id: TASK-85
title: '[품질] 관례 문서 (2/4 백엔드) — docs/conventions.md 백엔드 절'
status: In Progress
assignee:
  - '@claude'
created_date: '2026-12-25T03:03:00Z'
updated_date: '2026-12-26T17:06:00Z'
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

이 카드는 1단계(관례 문서)의 2/4: 백엔드. 영역: backend/: Java 391개, build.gradle.kts, Flyway SQL 16개.
도구 후보: javac -Xlint, gradle 경고, (제안) checkstyle·error-prone.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 docs/conventions.md 에 백엔드 절이 있고, 빌드·설정 파일에서 뽑은 이 영역 기술마다 소절이 있는지 테스트가 확인한다
- [x] #2 백엔드 절의 모든 규칙에 공식 출처 링크·확인 날짜·문서 버전과 검사 방법(도구 이름 또는 '사람 판단')이 있다
- [x] #3 백엔드 절에서 저장소 결정과 부딪히는 관례가 목록으로 있고 각각 실제 있는 결정·문서를 가리킨다(없으면 '없음'으로 적는다)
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
관례의 뜻·갈래·볼 출처는 doc-5(관례 범위 정의)를 따른다. 영역: backend/: Java 391개, build.gradle.kts, Flyway SQL 16개. 대상 기술: Java 25(Oracle Java 코드 관례·JLS), Spring Boot 4.1(공식 레퍼런스), Spring Data JPA, Gradle Kotlin DSL, Flyway, JUnit 5·Testcontainers. 저장소에 코드 모양 기준 문서가 없고, 이미 정한 것은 backlog/decisions(1~11)·source-header 주석 규칙(TASK-68·78)·docs/test-boundaries.md 다.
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
## AC 증거
- AC #1: docs/conventions.md '## 백엔드' 절에 기술 9개 소절(Java·Spring Boot·Spring Data JPA·Spring Security·Bean Validation·Gradle Kotlin DSL·Flyway·JUnit·Testcontainers). 목록은 conventions_test 의 be_decls 가 backend/build.gradle.kts 의 플러그인·의존성 선언 줄을 모두 뽑고 be_classify 가 소절·제외(품질 도구·라이브러리, 문서에 이유)로 나눈다 — 미분류가 있으면 실패(TASK-85#1). 판은 VM 의 ./gradlew dependencies 로 확인: Boot 4.1.1, Framework 7.0.9, Data JPA 4.1.1, Security 7.1.1, Hibernate 7.4.5, Validator 9.1.3, Flyway 12.4.0, JUnit 6.0.3, Testcontainers 2.0.5, Gradle 9.7.1(래퍼).
- AC #2: 규칙 40개(JV-1~10, SB-1~6, JPA-1~3, SS-1~4, BV-1~2, GR-1~7, FW-1~3, JU-1~2, TC-1~3) 모두 https 출처·등급·'2026-12-27 · 판'·검사 칸. 출처는 저장소와 같은 줄의 판 주소(Spring 4.1·7.0·7.1, Gradle 9.7.1, JUnit 6.0.3)이고 앵커는 curl 로 받은 HTML 의 id 속성으로 확인(웹 요약 도구가 지어낸 앵커는 쓰지 않음). 등급별·기술별 허용 주소(TECH_SOURCES)를 검사(TASK-85#2).
- AC #3: 부딪히는 관례 2행 — JV-10 ↔ TASK-68·TASK-78 source-header(클래스 설명은 YAML 머리·노트, 멤버 Javadoc 유지), SB-5·TC-2 ↔ docs/test-boundaries.md(@DataJpaTest 통합 층, 클래스마다 컨텍스트·컨테이너 닫기). 근거 링크가 저장소 안 실제 파일인지 검사(TASK-85#3). 결정 없이 다른 곳(JV-3·4·5, SB-3, GR-4·5·7)은 눈에 띈 예로 적고 전수는 TASK-89.

## DoD 증거
- make test(VM) all tests passed — 65cad5b 트리, rc=0: repo 243, source-header 20, deploy 157, tools 42, vm 146, platform 107, cost 68, sonar 92, conventions 59, test-layers 98 passed·0 failed, BUILD SUCCESSFUL, Test Files 62 passed. (1/3) d96d794 트리도 rc=0(1758s, conventions 56).
- 독립 리뷰 서브에이전트 지적 반영 — 18건(must 2·should 8·nit 8)을 65cad5b 에 반영: 기술 목록을 선언 줄 전수에서 뽑기(Spring Security·Bean Validation 소절 추가, 미분류면 실패), JV-10 부딪힘 행을 사실대로(멤버 Javadoc 유지·TASK-78 링크), JU-2 를 AssertJ 허용으로(출처 과장), TC-2 출처를 Boot Spring Beans 로 바꾸고 test-boundaries 와의 부딪힘 행 추가, '결정 없이 다른 곳'을 눈에 띈 예로 표시하고 SB-3·GR-7·JV-5 추가, JV-3 저장소 모양, JPA-3 선언 쿼리 트랜잭션, JV-10 망가뜨림 식 대상, 기술별 허용 출처(TECH_SOURCES), Testcontainers·SB-6 확인 판, JV-1·5·SB-2·4·5·GR-5 문구, area_techs 주석 줄 오인. #18(t84_bites 동적 범위)은 동작이 맞아 노트(# 7)에 한계로만 적음.
- 정정: (1/3) 커밋 메시지의 '규칙 31개'는 틀린 수로, 그때 34개였다(지금 40개).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
docs/conventions.md 에 '## 백엔드' 절을 더했다: backend/build.gradle.kts 의 선언 줄 전수에서 뽑은 기술 9개(Java·Spring Boot·Spring Data JPA·Spring Security·Bean Validation·Gradle Kotlin DSL·Flyway·JUnit·Testcontainers) 소절, 규칙 40개(저장소와 같은 줄의 공식·준공식 판 출처, 확인 날짜·판, 검사 방법), 저장소 결정과 부딪히는 관례 2행(JV-10 ↔ TASK-68·78 source-header, SB-5·TC-2 ↔ test-boundaries). conventions_test 가 선언 줄 미분류·소절·칸·등급/기술별 허용 출처·근거 링크를 검사하고 망가뜨림 검사로 가짜 녹색을 막는다(59 passed). make test(VM) 녹색, 독립 리뷰 18건 반영. 남은 일: 코드와의 격차는 TASK-89 가 잰다(문서의 '결정 없이 다른 곳'은 눈에 띈 예일 뿐). 위험: 버전 카탈로그로 옮기면 be_decls 를 같이 고쳐야 한다.
<!-- SECTION:FINAL_SUMMARY:END -->
