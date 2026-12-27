---
id: TASK-86
title: '[품질] 관례 문서 (3/4 프론트) — docs/conventions.md 프론트 절'
status: In Progress
assignee: []
created_date: '2026-12-25T03:03:00Z'
updated_date: '2026-12-27T10:39:00Z'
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

이 카드는 1단계(관례 문서)의 3/4: 프론트. 영역: frontend/: tsx 95개·ts 53개, eslint.config.mjs.
도구 후보: ESLint, tsc --noEmit.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 docs/conventions.md 에 프론트 절이 있고, 빌드·설정 파일에서 뽑은 이 영역 기술마다 소절이 있는지 테스트가 확인한다
- [x] #2 프론트 절의 모든 규칙에 공식 출처 링크·확인 날짜·문서 버전과 검사 방법(도구 이름 또는 '사람 판단')이 있다
- [x] #3 프론트 절에서 저장소 결정과 부딪히는 관례가 목록으로 있고 각각 실제 있는 결정·문서를 가리킨다(없으면 '없음'으로 적는다)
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
관례의 뜻·갈래·볼 출처는 doc-5(관례 범위 정의)를 따른다. 영역: frontend/: tsx 95개·ts 53개, eslint.config.mjs. 대상 기술: Next.js 16(App Router 공식 문서), React 19(react.dev 규칙), TypeScript 5(handbook), Tailwind 4, vitest 5, ESLint 9 flat config. 저장소에 코드 모양 기준 문서가 없고, 이미 정한 것은 backlog/decisions(1~11)·source-header 주석 규칙(TASK-68·78)·docs/test-boundaries.md 다.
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
AC #1: docs/conventions.md ## 프론트 — 기술 9개(Next.js·React·TypeScript·Tailwind CSS·ESLint·TanStack Query·Vitest·Testing Library·Playwright) 소절. 목록은 conventions_test 의 fe_decls(frontend/package.json dependencies·devDependencies)·fe_classify 로 뽑고, 모르는 패키지면 실패(TASK-86#1 검사).
AC #2: 규칙 37개 모두 공식 출처(원본 HTML 에서 id 앵커 확인)·확인 칸 '2026-12-27 · 웹판(저장소 판)'·검사 칸(ESLint 규칙은 저장소 설정에서 켜진 것만 — npx eslint --print-config 로 확인, 사람 판단, (제안) 도구). conv_lint 가 형식을 본다(TASK-86#2 검사).
AC #3: 부딪히는 관례 3행 — NX-3 ↔ decision-10(쿼리 파라미터 라우팅), TL-1 ↔ docs/frontend.md(E2E data-testid), PW-3 ↔ docs/test-boundaries.md B9(직렬 E2E). 근거 링크는 저장소 안 실제 파일인지 conv_lint 가 본다(TASK-86#3 검사). 결정 없는 어긋남 예(ES-2·TL-1·TL-2·VT-3·RE-5)는 따로 적고 수는 TASK-90 몫.
독립 리뷰 서브에이전트 지적 반영: 15건 모두 b1b430f(2/3) — NX-7 예 틀림(지움), PW-3 부딪힘 빠짐(더함), NX-6 서버 함수 맥락(잡히지 않은 예외·error 경계로 좁힘, notFound 는 규칙에서 빠져 부딪힘 행 불필요), NX-4 부딪힘 아님(지움), NX-2 선택지를 규칙처럼(고침), TanStack Query 제외 이유 틀림(소절 TQ-1·2 더함), 사본 검사 대조군이 깨짐(bad_copy_dir·copy_passes 로 고침 — TASK-84·85 사본에도 해당), RE-3 검사 칸·VT-3·TW-2·TW-4·TL-1 문구, 빠진 관례 NX-8·RE-7·TW-5 더함, 묶음 분류·'ESLint ' 정책은 노트·[한계]에 적음. VT-3 은 리뷰 제안과 달리 clearMocks 가 Vitest 웹판 기본 켜짐이라 그대로 적었다.
범위 메모: 사본 검사 대조군 수정은 같은 검사 파일의 TASK-84·85 검사에도 걸치지만, 이 카드 검사(TASK-86#3 근거 링크)가 그것 없이 의미가 없어 함께 고쳤다. (1/3) 제목의 '규칙 33개'는 32개였다.
make test(VM) all tests passed — b1b430f, rc=0(2060 s, VM 잠금 대기 포함): repo 243·source-header 20·deploy 157·tools 42·vm 146·platform 107·cost 68·sonar 92·conventions 93·test-layers 102 passed, Gradle BUILD SUCCESSFUL, vitest Test Files 62·Tests 826 passed.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
docs/conventions.md 에 ## 프론트 절을 더했다: package.json 에서 뽑은 기술 9개 소절, 공식 출처·확인 날짜와 판·검사 방법이 있는 규칙 37개, 저장소 결정과 부딪히는 관례 3행(decision-10 쿼리 파라미터 라우팅, frontend.md E2E data-testid, test-boundaries B9 직렬 E2E). conventions_test 에 프론트 기술 추출·분류·형식·망가뜨린 사본 검사와, 사본 검사가 손대지 않은 문서를 통과시키는지 보는 대조군을 더했다. 독립 리뷰 15건 반영, make test(VM) 녹색. 코드 변경 없음 — 격차 측정은 TASK-90.
<!-- SECTION:FINAL_SUMMARY:END -->
