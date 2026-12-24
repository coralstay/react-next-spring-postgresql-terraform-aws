---
id: DRAFT-25
title: scripts 및 scripts/test 20개 파일 source-header 4절(Q001) 보강
status: Draft
assignee: []
created_date: '2026-12-24T04:03:00Z'
labels: []
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-17 전체 회귀 검증 중 /opt/homebrew/bin/bash ./scripts/test/source_header_test.sh 실행 시 TASK-68#3·TASK-68#D1(source-header lint --strict .) 2건 실패(20 passed, 2 failed). 대상: scripts/{k8s,local-env,put-secrets,sonar,test-integration,test,tf-outputs,vm}.sh, scripts/ci/install-infracost.sh, scripts/test/{cost,deploy,k8s,platform,repo,smoke,sonar,source_header,tools,vm}_test.sh, scripts/test/source_header_check.py 총 20개 파일에 [왜] [동작] [확인] [한계] 4절 누락(Q001). (담당: claude-other, 발견: antigravity)

(2026-12-24 커밋 안 된 옛 DRAFT-25 를 CLI 로 다시 만듦. 내용은 그대로.)
<!-- SECTION:DESCRIPTION:END -->
