---
id: TASK-68
title: 'source-header 적용: toy-project/react-next-spring-postgresql-terraform-aws'
status: In Progress
assignee: []
created_date: '2026-10-31T11:08:00Z'
updated_date: '2026-11-18T00:09:00Z'
labels:
  - source-header
  - rollout
dependencies:
  - TASK-69
documentation:
  - ~/.claude/plans/giggly-kindling-snowglobe.md
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
## 배경
source-header 6단계(dev-tools/source-header TASK-3)의 저장소별 적용 카드. 유저 결정(2026-10-31):
~/githubs 아래 내가 짠 코드는 AGPL-3.0-only, 외부 코드·책 예제는 제외, description은 서브에이전트 초안,
README·CHANGELOG는 제외하고 설계 문서는 포함, 기존 저장소의 .githooks에는 source-header 플러그인만 설치.

## 대상 저장소
`~/githubs/toy-project/react-next-spring-postgresql-terraform-aws` (순서 그룹: 1-now)

## .source-header.json (초안)
```json
{"include": ["**"], "exclude": ["**/README.md", "**/CHANGELOG.md", "backlog/**", ".opensource/**", "contents/**", "content_data/**", "**/node_modules/**", "**/build/**", "**/.next/**", "**/.terraform/**", "**/.terraform.lock.hcl"]}
```

## 라이선스 조치
LICENSE 없음 → AGPL-3.0 LICENSE 추가

## 메모
-
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 .mailmap(전역 ~/.mailmap과 같은 매핑)을 저장소에 커밋해 다른 클론·CI에서도 authors가 coralstay로 나온다
- [x] #2 라이선스 조치를 마친다: LICENSE 없음 → AGPL-3.0 LICENSE 추가
- [ ] #3 .source-header.json을 확정하고(제외 대상 재확인) source-header init으로 헤더를 넣고, 서브에이전트가 description 초안을 쓴다. source-header lint 오류 0
- [ ] #4 규격(source-header README '본문 노트 표식', TASK-23)에 따라 중요한 지점(진입점·불변식·비자명한 결정·외부 연동)의 줄 끝에 '---- N' 표식을 달고 파일 맨 아래 노트 구역에 설명을 쓴다. 이미 있는 주석은 변환 규칙(B4)으로 새 포맷에 옮기고 정보를 버리지 않는다. 번호는 파일마다 1부터 연속, 표식:노트 1:1. 주석·헤더 외 코드 줄은 바뀌지 않는다
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 source-header lint . 오류 0 (출력을 Implementation Notes에 첨부)
- [ ] #2 저장소의 기존 테스트·빌드가 헤더 추가 후에도 통과
- [ ] #3 유저가 description diff를 검토
- [ ] #4 표식 번호가 파일마다 1부터 연속이고 표식:노트가 1:1임을 확인한 출력과, git diff에 주석·헤더 외 변경이 없음을 확인한 결과를 Implementation Notes에 첨부했다
<!-- DOD:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### Subjective
유저가 ~/githubs 기존 파일 전체에 소스 헤더 적용을 결정했다(2026-10-31). 이 카드는 `toy-project/react-next-spring-postgresql-terraform-aws` 담당.

### Objective
TASK-3 조사 결과는 Description 참고. source-header(init/lint/fix/hook)와 git-commit-tool .githooks(GF-148)가 준비됐고, --plugins 옵션은 git-commit-tool 별도 draft에서 추가한다.

### Assessment
헤더는 git에서 유도 가능한 값은 init에 맡기고 description만 서브에이전트가 쓴다. 생성물은 생성기에서 헤더를 넣는다. 커밋은 단계별로 나눠 diff 검토가 쉽게 한다.

### Plan
1. .mailmap 커밋
2. 라이선스 조치 커밋
3. .source-header.json → init → description 초안(서브에이전트) → lint 0 → 커밋(파일이 많으면 디렉터리 단위로 나눔)
4. (해당 시) 생성기 수정
5. .githooks 설치(--plugins source-header) → 실측
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
AC #2 (2026-10-31): AGPL-3.0 LICENSE 추가, README 라이선스 절(k8s 스키마 Apache-2.0, Gradle Wrapper 출처 고지). gitleaks 11건은 테스트 픽스처 가짜 비밀값(dev-only-insecure-*-change-me, wrong-secret-*)으로 확인 → .gitleaksignore에 지문 등록, 재스캔 no leaks. 참고: README에 적힌 대로 make test 훅은 600초 초과 시 fail-open — 이번 변경은 문서·LICENSE뿐이라 코드 영향 없음.

2026-11-06 범위 추가(유저 결정): 헤더 적용 뒤 같은 카드에서 본문 노트 표식(AC #5)까지 한다. 계획 6단계 추가 — 표식 커밋: 디렉터리 단위 서브에이전트가 파일을 읽고 중요한 지점에만 줄 끝 '---- N'과 하단 노트를 달고 기존 주석은 B4로 변환한다(헤더 커밋과 분리). 대상 약 560파일(java 321·tsx 87·ts 36·sh 36·js 31·sql 16)이라 backend/frontend/terraform 디렉터리 단위로 서브에이전트를 나눈다.

2026-11-06 유저 결정: AC '.githooks 설치(--plugins source-header)'는 후속 draft(source-header DRAFT-7, GF-149 이후)로 분리했다. 이 카드의 AC 번호가 이에 맞춰 당겨졌다(표식 AC 번호 -1).
<!-- SECTION:NOTES:END -->
