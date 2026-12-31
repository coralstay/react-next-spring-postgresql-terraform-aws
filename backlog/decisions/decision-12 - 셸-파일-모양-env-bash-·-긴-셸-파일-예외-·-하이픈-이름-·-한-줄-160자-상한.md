---
id: decision-12
title: '셸 파일 모양: env bash · 긴 셸 파일 예외 · 하이픈 이름 · 한 줄 160자 상한'
date: '2026-12-31T10:05:00Z'
status: accepted
---
## Context
docs/conventions.md 의 셸 규칙 넷(Google Shell Style Guide)과 지금 코드가 다르다. TASK-94(리팩토링 단위 S3)가 2026-12-31 에 다시 잰 격차:

- SH-1 `#!/bin/bash` 로 시작: 44 파일 모두 `#!/usr/bin/env bash`. 맥의 `/bin/bash` 는 3.2 라 `mapfile` 같은 Bash 4 기능이 없다.
- SH-2 100줄이 넘으면 다른 언어로: 28 파일(테스트 12 · 실행·라이브러리 16), 가장 긴 것 `scripts/test/vm_test.sh` 1847줄.
- SH-4 파일 이름은 밑줄로: 18 파일이 하이픈 이름이고(`scripts/deploy-backend.sh` 등), 파일마다 Makefile·문서·CI·테스트 4~14 파일이 그 이름을 부른다.
- SH-24 한 줄 80자 이하: 80자를 넘는 줄 3799(주석 974). 한국어 글자는 화면에서 두 칸을 차지한다. 120자 기준 코드 1008·주석 156, 160자 기준 코드 218·주석 37(29 파일).

관례대로 고치지도 않고 저장소 결정도 없으면, 격차 표에 할 일로 남아 "지키지 않는 규칙"과 "아직 못 고친 규칙"을 가를 수 없다.

## Decision
유저가 2026-12-31 에 Why·How·Verify·Limit 비교표를 보고 넷 모두 추천안을 골랐다.

- SH-1: `#!/usr/bin/env bash` 를 유지한다. 맥(Bash 3.2)에서도 PATH 의 Bash 5 로 돌게 하려는 것이다.
- SH-2: 테스트 스크립트·라이브러리·이미 있는 스크립트는 100줄 상한의 예외로 둔다. 새 실행 스크립트가 100줄을 넘으면 그때 Python 같은 다른 언어를 검토한다.
- SH-4: 하이픈 파일 이름을 유지한다. Makefile·문서·CI·테스트가 부르는 이름(파일마다 4~14 파일)을 바꾸는 비용을 피하려는 것이다 — 그중 5 파일(`deploy-backend`·`deploy-frontend`·`put-secrets`·`test-integration`·`tf-outputs`)은 Make 타깃과 이름이 같다.
- SH-24: 한 줄 상한을 160자(글자 수)로 한다. 경로·URL 처럼 나눌 수 없는 것은 예외다. 160자를 넘는 줄(255 줄, 29 파일)은 리팩토링 단위 S10-1~S10-4 로 나눠 고치고(단위가 끝날 때마다 격차 행 후보 칸에서 그 단위를 뺀다), 마지막 단위가 상한 검사를 make test 에 더한다.

## Consequences
- docs/conventions.md 셸 절의 "저장소 결정과 부딪히는 관례" 표에 SH-1·SH-2·SH-4·SH-24 행이 이 결정을 가리킨다. docs/refactor-gap.md 의 SH-1·SH-2·SH-4 는 격차 없음(결정)이고, SH-24 는 160자 기준 격차로 다시 쟀다. conventions_test 가 이 모양을 검사한다.
- Google 관례와 다른 점(env bash·긴 셸 파일·하이픈 이름·80자 초과)은 그대로 남는다. 대신 이유가 이 문서에 있다.
- PATH 에 Bash 4 이상이 있어야 한다는 전제가 생긴다. 개발 VM(Rocky 9.8, Bash 5.1)과 CI 에서는 문제 없고, 맥에서는 Homebrew Bash 가 있어야 한다.
- 160자 상한 검사는 S10-4 가 더하기 전까지는 없다. 그 사이에 새로 들어오는 긴 줄은 S10 단위가 시작할 때 다시 재서 잡는다.

