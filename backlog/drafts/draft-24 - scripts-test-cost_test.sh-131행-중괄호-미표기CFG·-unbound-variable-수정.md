---
id: DRAFT-24
title: scripts/test/cost_test.sh 131행 중괄호 미표기(CFG· unbound variable) 수정
status: Draft
assignee: []
created_date: '2026-12-24T03:44:00Z'
labels: []
dependencies: []
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
2026-12-17 전체 회귀 검증 중 /opt/homebrew/bin/bash ./scripts/test/cost_test.sh 실행 시 131행 'TASK-66#2 $CFG·$USAGE·$USAGE_MAIN 존재'에서 가운데점(·)이 변수명 일부로 해석되어 'CFG·: unbound variable' 오류로 실패함. ${CFG}·${USAGE}·${USAGE_MAIN}로 중괄호 경계를 명시해 Bash 5 + UTF-8 환경에서도 안정 통과하도록 수정 필요. (담당: claude-other, 발견: antigravity)

(2026-12-24 옛 DRAFT-24 를 새 ID 로 다시 만듦 — 옛 ID 가 main 의 다른 DRAFT-24 와 겹쳤다. 내용은 그대로.)
<!-- SECTION:DESCRIPTION:END -->
