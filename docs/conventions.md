---
title: docs/conventions
description: 이 저장소가 쓰는 기술의 코드 관례 — 영역(셸·Make·백엔드·프론트·인프라)·기술마다 이름·구조·관용구·오류 처리·테스트 모양·포맷 규칙을 공식·준공식 출처, 확인 날짜·버전, 검사 방법과 함께 모으고, 저장소 결정과 부딪히는 관례를 적는다
authors: [coralstay]
license: AGPL-3.0-only
status: draft
task: TASK-84, TASK-85, TASK-89, TASK-86, TASK-87, TASK-94, TASK-95
created_date: '2026-12-26'
updated_date: '2027-01-01'
---
# 코드 관례

이 저장소 코드가 따를 **모양의 규칙**이다. "관례"의 뜻·여섯 갈래(이름·구조·관용구·오류 처리·테스트 모양·포맷)·출처 등급은 backlog `doc-5`(관례 범위 정의)를 따른다. 아키텍처 결정(backlog/decisions), 머리 주석 형식(source-header), 테스트 층 나누기([테스트 경계 지도](test-boundaries.md))는 여기서 다루지 않는다.

- **출처 등급**: `공식` = 기술을 만든 쪽 문서, `준공식` = 널리 쓰는 공개 스타일 가이드·공식 도구의 규칙 문서. 출처가 없는 규칙은 넣지 않는다.
- **확인**: 출처를 읽은 날짜 · 읽은 판(버전). 웹판 대신 VM 에 설치된 같은 매뉴얼로 확인했으면 그렇게 적는다.
- **검사**: 규칙을 기계로 잴 수 있으면 도구 이름, 아니면 `사람 판단`. `(제안)` 은 저장소에 아직 없는 도구다 — 도입은 격차 측정 카드에서 제안하고 유저가 정한다.
- 관례와 저장소 결정이 다르면 **저장소 결정이 우선**이고, 영역 절 끝 "저장소 결정과 부딪히는 관례"에 근거를 링크한다.
- 지금 코드가 이 규칙에서 얼마나 벗어났는지는 이 문서가 아니라 격차 측정(TASK-88~91)이 잰다.

형식은 `scripts/test/conventions_test.sh` 가 검사한다(영역 절·기술 소절이 저장소의 기술 목록과 맞는지, 규칙 행의 칸이 다 찼는지, 출처 주소가 등급에 맞는 곳인지, 검사 칸이 정해진 꼴인지, 부딪히는 관례가 있는 규칙 ID 와 저장소 안 실제 파일을 가리키는지).

## 셸·Make

대상: 추적 파일의 모든 Bash 스크립트(`*.sh` — `scripts/`·`deploy/`, 그리고 `infra/platform/modules/k3s_node/files/` 같은 노드 부트스트랩)와 루트 `Makefile`. 이 저장소가 실제로 도는 판은 개발 VM(Rocky 9.8)의 GNU Bash 5.1.8·GNU Make 4.3·ShellCheck 0.11 이다(맥 ShellCheck 는 0.12).

GNU 매뉴얼은 2026-12-26 에 gnu.org 웹판이 열리지 않아, VM 에 설치된 같은 매뉴얼(info·man)로 읽었다. 링크는 그 절의 웹판이다(info 노드 이름과 웹판 파일 이름이 같다).

### Bash

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| SH-1 | 구조 | 실행 스크립트는 `#!/bin/bash` 와 최소한의 플래그로 시작하고, 셸 옵션은 `set` 으로 켠다(`bash 스크립트` 로 불러도 같게 돈다) | [Google Shell Style Guide 1.1 Which Shell to Use](https://google.github.io/styleguide/shellguide.html#s1.1-which-shell-to-use) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | grep |
| SH-2 | 구조 | 100줄이 넘거나 흐름이 단순하지 않으면 지금 더 구조적인 언어로 다시 써야 한다 | [Google Shell Style Guide 1.2 When to use Shell](https://google.github.io/styleguide/shellguide.html#s1.2-when-to-use-shell) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | `wc -l` |
| SH-3 | 이름 | 실행 파일은 `.sh` 를 붙이거나 확장자 없이, 라이브러리(`source` 로 읽는 파일)는 `.sh` 를 붙이고 실행 권한을 주지 않는다 | [Google Shell Style Guide 2.1 File Extensions](https://google.github.io/styleguide/shellguide.html#s2.1-file-extensions) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | `git ls-files -s` |
| SH-4 | 이름 | 소스 파일 이름은 소문자로, 낱말은 밑줄로 나눈다(`make_template`, `make-template` 아님) | [Google Shell Style Guide 7.4 Source Filenames](https://google.github.io/styleguide/shellguide.html#s7.4-source-filenames) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | `git ls-files` |
| SH-5 | 구조 | 파일 맨 위에 그 파일이 무엇을 하는지 적은 머리 주석을 둔다 | [Google Shell Style Guide 4.1 File Header](https://google.github.io/styleguide/shellguide.html#s4.1-file-header) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | source-header lint |
| SH-6 | 구조 | 뻔하고 짧은 함수가 아니면 함수 위에 하는 일·쓰는 전역 변수·인자·출력·반환값을 설명한다 | [Google Shell Style Guide 4.2 Function Comments](https://google.github.io/styleguide/shellguide.html#s4.2-function-comments) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | 사람 판단 |
| SH-7 | 구조 | 함수는 상수 바로 아래에 한데 모으고, 함수 사이에 실행 코드를 끼우지 않는다 | [Google Shell Style Guide 7.6 Function Location](https://google.github.io/styleguide/shellguide.html#s7.6-function-location) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | 사람 판단 |
| SH-8 | 구조 | 다른 함수가 하나라도 있으면 본 동작을 `main` 함수에 두고 마지막 줄에서 `main "$@"` 로 부른다 | [Google Shell Style Guide 7.7 main](https://google.github.io/styleguide/shellguide.html#s7.7-main) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | 사람 판단 |
| SH-9 | 이름 | 함수와 변수 이름은 소문자와 밑줄(`snake_case`)로 쓴다 | [Google Shell Style Guide 7.1 Function Names](https://google.github.io/styleguide/shellguide.html#s7.1-function-names), [7.2 Variable Names](https://google.github.io/styleguide/shellguide.html#s7.2-variable-names) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | 사람 판단 |
| SH-10 | 이름 | 상수·환경 변수는 대문자와 밑줄로 쓰고 파일 위쪽에 선언하며, 바꾸지 않을 값은 `readonly`, 내보낼 값은 `export` 한다 | [Google Shell Style Guide 7.3 Constants, Environment Variables, and readonly Variables](https://google.github.io/styleguide/shellguide.html#s7.3-constants-and-environment-variable-names) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | 사람 판단 |
| SH-11 | 관용구 | 함수 안 변수는 `local` 로 선언하고, 명령 치환 값을 넣을 때는 선언과 대입을 나눠 종료 코드가 가려지지 않게 한다 | [Google Shell Style Guide 7.5 Use Local Variables](https://google.github.io/styleguide/shellguide.html#s7.5-use-local-variables), [ShellCheck SC2155](https://github.com/koalaman/shellcheck/wiki/SC2155) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | shellcheck |
| SH-12 | 관용구 | 변수·명령 치환·빈칸이나 셸 특수 문자가 든 문자열은 큰따옴표로 감싸고, 인자를 넘길 때는 `"$@"` 를 쓴다 | [Google Shell Style Guide 5.7 Quoting](https://google.github.io/styleguide/shellguide.html#s5.7-quoting), [ShellCheck SC2086](https://github.com/koalaman/shellcheck/wiki/SC2086) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | shellcheck |
| SH-13 | 관용구 | 명령 치환은 백틱 대신 `$(...)` 를 쓴다 | [Google Shell Style Guide 6.2 Command Substitution](https://google.github.io/styleguide/shellguide.html#s6.2-command-substitution), [ShellCheck SC2006](https://github.com/koalaman/shellcheck/wiki/SC2006) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | shellcheck |
| SH-14 | 관용구 | 조건 검사는 `[ … ]`·`test` 보다 `[[ … ]]` 를 쓴다(낱말 쪼개기·경로 확장이 없고 패턴 비교가 된다) | [Google Shell Style Guide 6.3 Tests](https://google.github.io/styleguide/shellguide.html#s6.3-tests)(본문 제목은 "Test, `[ … ]`, and `[[ … ]]`") | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | grep |
| SH-15 | 관용구 | 목록·인자 목록은 빈칸으로 이은 문자열이 아니라 배열에 담고 `"${arr[@]}"` 로 펼친다 | [Google Shell Style Guide 6.7 Arrays](https://google.github.io/styleguide/shellguide.html#s6.7-arrays) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | 사람 판단 |
| SH-16 | 관용구 | `eval` 은 피한다(어떤 변수가 어떻게 정해지는지 가린다) | [Google Shell Style Guide 6.6 Eval](https://google.github.io/styleguide/shellguide.html#s6.6-eval) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | grep |
| SH-17 | 관용구 | 크든 작든 모든 스크립트에 ShellCheck 를 돌린다 | [Google Shell Style Guide 6.1 ShellCheck](https://google.github.io/styleguide/shellguide.html#s6.1-shellcheck) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | shellcheck |
| SH-18 | 관용구 | ShellCheck 경고를 끌 때는 그 줄(또는 파일) 위에 `# shellcheck disable=SCxxxx` 지시문으로 끈다 — 실행 옵션으로 저장소 전체에서 끄지 않는다 | [ShellCheck Directive](https://github.com/koalaman/shellcheck/wiki/Directive) | 준공식 | 2026-12-26 · ShellCheck 위키 웹 최신판 | grep |
| SH-19 | 오류 처리 | 오류 메시지는 표준 오류(STDERR)로 보낸다 | [Google Shell Style Guide 3.1 STDOUT vs STDERR](https://google.github.io/styleguide/shellguide.html#s3.1-stdout-vs-stderr) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | 사람 판단 |
| SH-20 | 오류 처리 | 명령의 종료 코드는 늘 확인한다(`if !` 또는 `$?`). 파이프라인은 `PIPESTATUS` 를 보되 다음 명령이 덮기 전에 바로 다른 배열로 옮긴다 | [Google Shell Style Guide 8.1 Checking Return Values](https://google.github.io/styleguide/shellguide.html#s8.1-checking-return-values) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | 사람 판단 |
| SH-21 | 오류 처리 | `set -e` 를 켠 스크립트는 `while`·`until`·`if`·`elif` 조건 안, `&&`·`\|\|` 목록의 마지막이 아닌 명령, 파이프라인의 마지막이 아닌 명령, `!` 로 뒤집은 명령이 실패해도 멈추지 않는다는 것을 전제로 짠다 — 그런 자리의 실패는 직접 확인한다 | [GNU Bash 매뉴얼 4.3.1 The Set Builtin](https://www.gnu.org/software/bash/manual/html_node/The-Set-Builtin.html) | 공식 | 2026-12-26 · Bash 5.1 매뉴얼 Edition 5.1(VM 설치본 man·info) | 사람 판단 |
| SH-22 | 오류 처리 | `pipefail` 아래에서는 `grep -q`·`-m`·`-L` 처럼 입력을 다 읽기 전에 끝날 수 있는 명령에 파이프로 넣지 않는다(쓰는 쪽이 SIGPIPE 로 실패해 결과가 경쟁한다) — `<<<"$(cmd)"` 나 `< <(cmd)` 로 넣는다 | [ShellCheck SC2337](https://github.com/koalaman/shellcheck/wiki/SC2337) | 준공식 | 2026-12-26 · ShellCheck 0.12.0 에 들어간 검사 | (제안) shellcheck 0.12 — VM 의 0.11 은 못 잡는다 |
| SH-23 | 포맷 | 들여쓰기는 빈칸 2칸, 탭은 쓰지 않는다(`<<-` 히어독 본문만 예외) | [Google Shell Style Guide 5.1 Indentation](https://google.github.io/styleguide/shellguide.html#s5.1-indentation) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | (제안) shfmt |
| SH-24 | 포맷 | 한 줄은 80자 이하로 하고, 긴 문자열은 히어독이나 줄바꿈으로 나눈다(경로·URL 처럼 못 나누는 것은 예외) | [Google Shell Style Guide 5.2 Line Length and Long Strings](https://google.github.io/styleguide/shellguide.html#s5.2-line-length-and-long-strings) | 준공식 | 2026-12-26 · 개정 표시 없는 웹 최신판 | `python3`(글자 수 — 맥 BSD awk 는 바이트를 센다) |

### Makefile

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| MK-1 | 구조 | 파일을 만들지 않는 타깃(이름만 있는 작업)은 `.PHONY` 에 올린다 — 같은 이름의 파일이 생겨도 돌고, 암묵 규칙 탐색을 건너뛴다 | [GNU Make 매뉴얼 4.6 Phony Targets](https://www.gnu.org/software/make/manual/html_node/Phony-Targets.html) | 공식 | 2026-12-26 · GNU Make 4.3 매뉴얼 Edition 0.75(VM 설치본 info) | `make -p` |
| MK-2 | 구조 | 기본 목표는 첫 타깃(점으로 시작하는 것 제외)이다 — 무엇이 기본으로 돌지는 맨 앞 타깃이나 `.DEFAULT_GOAL` 로 정한다 | [GNU Make 매뉴얼 9.2 Arguments to Specify the Goals](https://www.gnu.org/software/make/manual/html_node/Goals.html) | 공식 | 2026-12-26 · GNU Make 4.3 매뉴얼 Edition 0.75(VM 설치본 info) | `make -n` |
| MK-3 | 이름 | Makefile 안에서만 쓰는 변수는 소문자로, 대문자는 암묵 규칙을 다루는 변수나 사용자가 명령 줄에서 덮어쓸 변수에 남겨 둔다 | [GNU Make 매뉴얼 6 How to Use Variables](https://www.gnu.org/software/make/manual/html_node/Using-Variables.html) | 공식 | 2026-12-26 · GNU Make 4.3 매뉴얼 Edition 0.75(VM 설치본 info) | 사람 판단 |
| MK-4 | 관용구 | 변수 대입을 뜻대로 고른다: `=` 는 쓸 때마다 다시 펼치고(재귀), `:=` 는 정의할 때 한 번 펼치며(단순), `?=` 는 아직 정의되지 않았을 때만 대입한다 | [GNU Make 매뉴얼 6.2 The Two Flavors of Variables](https://www.gnu.org/software/make/manual/html_node/Flavors.html) | 공식 | 2026-12-26 · GNU Make 4.3 매뉴얼 Edition 0.75(VM 설치본 info) | 사람 판단 |
| MK-5 | 관용구 | 레시피는 줄마다 새 셸에서 돈다(`.ONESHELL` 이 없으면) — 한 줄에서 정한 셸 변수·`cd` 는 다음 줄로 이어지지 않으니, 이어야 하는 명령은 한 줄에 `&&` 로 묶는다 | [GNU Make 매뉴얼 5.3 Recipe Execution](https://www.gnu.org/software/make/manual/html_node/Execution.html) | 공식 | 2026-12-26 · GNU Make 4.3 매뉴얼 Edition 0.75(VM 설치본 info) | 사람 판단 |
| MK-6 | 오류 처리 | 파일을 만드는 규칙이 있으면 `.DELETE_ON_ERROR` 를 둬, 레시피가 실패했을 때 바뀐 대상 파일을 지운다 | [GNU Make 매뉴얼 5.5 Errors in Recipes](https://www.gnu.org/software/make/manual/html_node/Errors.html) | 공식 | 2026-12-26 · GNU Make 4.3 매뉴얼 Edition 0.75(VM 설치본 info) | grep |

적용 범위 밖: GNU Make 매뉴얼 16장 Makefile Conventions(표준 타깃 `all`·`install`·`dist`, `SHELL = /bin/sh` 등)는 GNU 배포 패키지의 관례다. 이 저장소의 Makefile 은 개발 작업 실행기이고 GNU make 만 쓰므로(16.1 도 `SHELL` 줄이 GNU make 에서는 문제가 되지 않는다고 적는다) 넣지 않았다.

### 저장소 결정과 부딪히는 관례

| 관례 | 저장소 결정 | 근거 |
|---|---|---|
| SH-6 함수 설명은 함수 바로 위 주석으로 | 머리는 source-header YAML 머리로, 긴 설명은 코드 줄 끝 `# ---- N` 표식과 짝지은 파일 끝 번호 노트(`# N 이름` / `#   설명:`)로 둔다 — 함수 설명은 실행 스크립트·라이브러리의 여러 줄 함수에만 요구하고(바로 위 주석이나 `# ---- N` 표식), 테스트 스크립트 함수는 이름과 `check` 문구가 대신한다 | [TASK-68 source-header 적용 AC #4](<../backlog/tasks/task-68 - source-header-적용-toy-project-react-next-spring-postgresql-terraform-aws.md>), [표식·노트 검사기](../scripts/test/source_header_check.py), [decision-13 셸 구조](<../backlog/decisions/decision-13 - 셸-구조-함수-설명·main·readonly-는-실행-스크립트-몫-·-대문자-전역-·-eval-예외.md>) |
| SH-1 실행 스크립트는 `#!/bin/bash` 로 | 모든 스크립트를 `#!/usr/bin/env bash` 로 시작한다 — 맥의 `/bin/bash` 는 3.2 라 `mapfile` 같은 Bash 4 기능이 없어, PATH 의 Bash 5(VM·CI, 맥은 Homebrew)로 돌게 한다 | [decision-12 셸 파일 모양](<../backlog/decisions/decision-12 - 셸-파일-모양-env-bash-·-긴-셸-파일-예외-·-하이픈-이름-·-한-줄-160자-상한.md>) |
| SH-2 100줄이 넘으면 다른 언어로 | 테스트 스크립트·라이브러리·이미 있는 스크립트는 예외로 둔다 — 새 실행 스크립트가 100줄을 넘으면 그때 다른 언어를 검토한다 | [decision-12 셸 파일 모양](<../backlog/decisions/decision-12 - 셸-파일-모양-env-bash-·-긴-셸-파일-예외-·-하이픈-이름-·-한-줄-160자-상한.md>) |
| SH-4 파일 이름은 밑줄로 | 하이픈 파일 이름(`scripts/deploy-backend.sh` 등 18 파일)을 유지한다 — Makefile·문서·CI·테스트가 부르는 이름을 바꾸는 비용을 피한다(그중 5 파일은 Make 타깃과 이름이 같다) | [decision-12 셸 파일 모양](<../backlog/decisions/decision-12 - 셸-파일-모양-env-bash-·-긴-셸-파일-예외-·-하이픈-이름-·-한-줄-160자-상한.md>) |
| SH-24 한 줄 80자 이하 | 한 줄 상한은 160자(글자 수)다 — 한국어 글자는 화면에서 두 칸을 차지한다. 경로·URL 처럼 나눌 수 없는 것은 예외다 | [decision-12 셸 파일 모양](<../backlog/decisions/decision-12 - 셸-파일-모양-env-bash-·-긴-셸-파일-예외-·-하이픈-이름-·-한-줄-160자-상한.md>) |
| SH-7 함수는 상수 아래에 모은다 | 실행 스크립트에만 요구한다 — 라이브러리(`scripts/_*.sh`)와 테스트 스크립트는 예외다 | [decision-13 셸 구조](<../backlog/decisions/decision-13 - 셸-구조-함수-설명·main·readonly-는-실행-스크립트-몫-·-대문자-전역-·-eval-예외.md>) |
| SH-8 본 동작은 `main "$@"` 로 | 실행 스크립트에만 요구한다 — 라이브러리는 `source` 로 읽혀 본 동작이 없고, 테스트는 `check` 를 위에서 아래로 늘어놓는다 | [decision-13 셸 구조](<../backlog/decisions/decision-13 - 셸-구조-함수-설명·main·readonly-는-실행-스크립트-몫-·-대문자-전역-·-eval-예외.md>) |
| SH-9 변수 이름은 소문자 | 대문자 이름은 파일 전역(함수 안에서 바꾸는 것 포함, 예: `PROC_LAST`)과 환경 변수에 쓰고, 함수 안에서만 쓰는 값은 소문자 `local` 로 쓴다 | [decision-13 셸 구조](<../backlog/decisions/decision-13 - 셸-구조-함수-설명·main·readonly-는-실행-스크립트-몫-·-대문자-전역-·-eval-예외.md>) |
| SH-10 바꾸지 않는 상수는 `readonly` | 실행 스크립트에만 요구한다 — 라이브러리는 두 번 `source` 하면 `readonly` 가 오류를 내고, 테스트 스크립트는 예외다 | [decision-13 셸 구조](<../backlog/decisions/decision-13 - 셸-구조-함수-설명·main·readonly-는-실행-스크립트-몫-·-대문자-전역-·-eval-예외.md>) |
| SH-16 `eval` 은 피한다 | 저장소 스크립트가 따옴표로 감싸 내놓는 `export` 출력(`Makefile` 의 `local_env`·`dev_host_env`)과, 테스트가 스크립트 일부를 꺼내거나 스크립트 출력을 `eval` 로 읽어 시험하는 곳에만 쓴다 — 새로 쓰려면 그 줄 표식 노트에 이유를 적는다 | [decision-13 셸 구조](<../backlog/decisions/decision-13 - 셸-구조-함수-설명·main·readonly-는-실행-스크립트-몫-·-대문자-전역-·-eval-예외.md>) |

결정 문서 없이 지금 코드가 관례와 다른 곳(규칙은 그대로 두고 격차 측정 TASK-88 이 재고 다룬다): 없다(MK-3 내부 변수 대문자는 TASK-97 이 소문자로 바꿨다).

## 백엔드

대상: `backend/` 의 Java 소스(main 181·test 198), `build.gradle.kts`·`settings.gradle.kts`, Flyway SQL 마이그레이션 16개(`src/main/resources/db/migration/`). 기술 목록은 `build.gradle.kts` 의 플러그인·의존성 선언 줄을 하나씩 소절이나 '제외'로 나눠 뽑는다(conventions_test 의 `be_classify` — 모르는 의존성이 생기면 검사가 실패한다). 판은 개발 VM 에서 `./gradlew dependencies` 로 확인한 값이다(2026-12-27): Java 25 툴체인, Gradle 9.7.1, Spring Boot 4.1.1, Spring Framework 7.0.9, Spring Data JPA 4.1.1, Spring Security 7.1.1, Hibernate ORM 7.4.5, Hibernate Validator 9.1.3(Jakarta Validation 3.1.1), Flyway 12.4.0, JUnit 6.0.3, Testcontainers 2.0.5.

소절 없이 두는 것(제외): 품질 도구 플러그인 jacoco·sonarqube·pitest(코드 모양이 아니라 측정 도구 — 설정은 TASK-67·71·74 와 [테스트 경계 지도](test-boundaries.md)), 라이브러리 API(libphonenumber·AWS SDK·ShedLock·PostgreSQL JDBC·swagger-annotations·WireMock·springdoc·json-schema-validator — 쓰는 법은 각 라이브러리 문서의 몫이고 doc-5 의 여섯 갈래에 드는 공식 관례가 없다). Actuator·Web MVC·Session JDBC 스타터는 Spring Boot 소절이 다룬다.

Spring·Spring Data 레퍼런스는 판마다 주소가 따로 있어 저장소와 같은 줄(4.1)의 주소를 링크했다. 웹판은 그 줄의 최신 패치판이라 저장소 판과 패치 번호가 다를 수 있어 확인 칸에 둘 다 적었다.

### Java

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| JV-1 | 이름 | 패키지는 뒤집은 인터넷 도메인으로 시작하는 소문자, 클래스·인터페이스는 대문자로 시작하는 낙타 표기의 명사(구), 메서드는 소문자로 시작하는 낙타 표기의 동사(구)(`getV`·`setV`·`isV`·`toF`), 상수는 대문자와 밑줄, 타입 변수는 되도록 한 글자에 소문자 없이(`T`·`E`·`K`·`V`) 짓는다 — JLS 도 오래 굳은 관례가 다르면 그대로 따를 필요는 없다고 적는다 | [JLS SE 25 6.1 Declarations — Naming Conventions](https://docs.oracle.com/javase/specs/jls/se25/html/jls-6.html#jls-6.1) | 공식 | 2026-12-27 · Java SE 25 판 JLS | 사람 판단 |
| JV-2 | 구조 | 와일드카드(`import a.b.*;`) import 를 쓰지 않는다(static 포함) | [Google Java Style 3.3.1 No wildcard imports](https://google.github.io/styleguide/javaguide.html#s3.3.1-wildcard-imports) | 준공식 | 2026-12-27 · 개정 표시 없는 웹 최신판 | grep |
| JV-3 | 구조 | import 는 static 묶음 하나, 그다음 non-static 묶음 하나로 두고, 두 묶음 사이에만 빈 줄 하나를 두며, 묶음 안은 ASCII 순으로 적는다 | [Google Java Style 3.3.3 Ordering and spacing](https://google.github.io/styleguide/javaguide.html#s3.3.3-import-ordering-and-spacing) | 준공식 | 2026-12-27 · 개정 표시 없는 웹 최신판 | (제안) checkstyle |
| JV-4 | 포맷 | 블록이 열릴 때마다 들여쓰기를 빈칸 2칸 늘리고, 들여쓰기에 탭을 쓰지 않는다 | [Google Java Style 4.2 Block indentation](https://google.github.io/styleguide/javaguide.html#s4.2-block-indentation), [2.3.1 Whitespace characters](https://google.github.io/styleguide/javaguide.html#s2.3.1-whitespace-characters) | 준공식 | 2026-12-27 · 개정 표시 없는 웹 최신판 | grep |
| JV-5 | 포맷 | 한 줄은 100자(유니코드 코드 포인트) 이하 — `package`·`import` 줄, 텍스트 블록 내용, 못 나누는 줄(Javadoc 의 긴 URL 등), 주석 안에 그대로 붙여 쓸 셸 명령 줄, 아주 긴 식별자는 예외 | [Google Java Style 4.4 Column limit: 100](https://google.github.io/styleguide/javaguide.html#s4.4-column-limit) | 준공식 | 2026-12-27 · 개정 표시 없는 웹 최신판 | `python3`(코드 포인트 수) |
| JV-6 | 포맷 | `if`·`else`·`for`·`do`·`while` 은 몸통이 비었거나 한 문장이어도 중괄호를 쓴다 | [Google Java Style 4.1.1 Use of optional braces](https://google.github.io/styleguide/javaguide.html#s4.1.1-braces-always-used) | 준공식 | 2026-12-27 · 개정 표시 없는 웹 최신판 | (제안) checkstyle |
| JV-7 | 관용구 | 재정의·구현 메서드(레코드 접근자를 직접 선언한 것 포함)에는 늘 `@Override` 를 단다 — 부모 메서드가 `@Deprecated` 면 빼도 된다 | [Google Java Style 6.1 @Override: always used](https://google.github.io/styleguide/javaguide.html#s6.1-override-annotation) | 준공식 | 2026-12-27 · 개정 표시 없는 웹 최신판 | (제안) error-prone MissingOverride |
| JV-8 | 오류 처리 | 잡은 예외를 아무 일도 안 하고 넘기지 않는다(기록하거나, 일어날 수 없는 경우면 `AssertionError` 로 다시 던진다) — 정말 아무것도 안 해야 하면 그 이유를 주석으로 적는다 | [Google Java Style 6.2 Caught exceptions: not ignored](https://google.github.io/styleguide/javaguide.html#s6.2-caught-exceptions) | 준공식 | 2026-12-27 · 개정 표시 없는 웹 최신판 | grep |
| JV-9 | 관용구 | `Optional` 은 주로 "결과 없음"을 나타내야 하는 메서드 반환형에 쓰고, `Optional` 타입 변수 자체가 `null` 이 되지 않게 한다 | [Java SE 25 API java.util.Optional — API Note](https://docs.oracle.com/en/java/javase/25/docs/api/java.base/java/util/Optional.html) | 공식 | 2026-12-27 · Java SE 25 API 문서 | 사람 판단 |
| JV-10 | 구조 | 밖에서 보이는 클래스·멤버·레코드 구성 요소에는 Javadoc 을 단다 — 뻔한 멤버와 재정의 메서드는 빼도 된다 | [Google Java Style 7.3 Where Javadoc is used](https://google.github.io/styleguide/javaguide.html#s7.3-javadoc-where-required) | 준공식 | 2026-12-27 · 개정 표시 없는 웹 최신판 | 사람 판단 |

### Spring Boot

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| SB-1 | 구조 | 패키지 선언 없는 "기본 패키지"를 쓰지 않고, `@SpringBootApplication` 이 붙은 main 클래스는 다른 클래스보다 위인 루트 패키지에 둔다(그 패키지가 컴포넌트·엔티티 검색의 기준이 된다) | [Structuring Your Code — Using the "default" Package](<https://docs.spring.io/spring-boot/4.1/reference/using/structuring-your-code.html#using.structuring-your-code.using-the-default-package>), [Locating the Main Application Class](https://docs.spring.io/spring-boot/4.1/reference/using/structuring-your-code.html#using.structuring-your-code.locating-the-main-class) | 공식 | 2026-12-27 · Spring Boot 4.1 레퍼런스 웹판 4.1.3(저장소는 4.1.1) | `git ls-files` |
| SB-2 | 구조 | 의존성은 생성자 주입으로 받는다 — 생성자가 여럿이면 Spring 이 쓸 생성자에 `@Autowired` 를 단다 | [Spring Beans and Dependency Injection](https://docs.spring.io/spring-boot/4.1/reference/using/spring-beans-and-dependency-injection.html) | 공식 | 2026-12-27 · Spring Boot 4.1 레퍼런스 웹판 4.1.3(저장소는 4.1.1) | grep |
| SB-3 | 구조 | 자기 컴포넌트의 설정 키 묶음은 `@ConfigurationProperties` 를 단 타입으로 모아 주입한다(`@Value` 로 하나씩 받지 않는다) | [Externalized Configuration — @ConfigurationProperties vs. @Value](https://docs.spring.io/spring-boot/4.1/reference/features/external-config.html#features.external-config.typesafe-configuration-properties.vs-value-annotation) | 공식 | 2026-12-27 · Spring Boot 4.1 레퍼런스 웹판 4.1.3(저장소는 4.1.1) | grep |
| SB-4 | 관용구 | JPA 를 쓰는 웹 애플리케이션이면 웹 요청 동안 `EntityManager` 를 열어 두는 Open EntityManager in View 가 기본으로 켜진다 — 뷰에서 지연 로딩이 필요 없으면 `spring.jpa.open-in-view=false` 로 끈다 | [SQL Databases — Open EntityManager in View](https://docs.spring.io/spring-boot/4.1/reference/data/sql.html#data.sql.jpa-and-spring-data.open-entity-manager-in-view) | 공식 | 2026-12-27 · Spring Boot 4.1 레퍼런스 웹판 4.1.3(저장소는 4.1.1) | grep |
| SB-5 | 테스트 모양 | 애플리케이션의 한 조각(MVC 매핑, JPA 저장소 등)만 보는 테스트는 전체 자동 설정 대신 그 조각만 올리는 자동 설정 테스트(테스트 슬라이스)로 짜는 것이 좋다 — 이 저장소는 `@DataJpaTest` 가 컨테이너를 띄워 통합 층으로 센다([테스트 경계 지도](test-boundaries.md)) | [Testing Spring Boot Applications — Auto-configured Tests](https://docs.spring.io/spring-boot/4.1/reference/testing/spring-boot-applications.html#testing.spring-boot-applications.autoconfigured-tests) | 공식 | 2026-12-27 · Spring Boot 4.1 레퍼런스 웹판 4.1.3(저장소는 4.1.1) | 사람 판단 |
| SB-6 | 오류 처리 | 여러 컨트롤러에 걸친 예외 처리는 `@ControllerAdvice`·`@RestControllerAdvice` 클래스의 `@ExceptionHandler` 메서드로 모은다(컨트롤러 안에 둔 것은 그 컨트롤러에만 걸린다) | [Spring Framework 7.0 Web MVC — Controller Advice](https://docs.spring.io/spring-framework/reference/7.0/web/webmvc/mvc-controller/ann-advice.html) | 공식 | 2026-12-27 · Spring Framework 7.0 레퍼런스 웹판 7.0.12(저장소는 7.0.9) | grep |

### Spring Data JPA

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| JPA-1 | 구조 | 저장소는 도메인 클래스마다 `Repository` 계열 인터페이스를 확장한 인터페이스로 둔다 — CRUD 메서드를 다 열지 않으려면 `Repository` 를 확장해 필요한 것만 선언한다 | [Defining Repository Interfaces — Fine-tuning Repository Definition](https://docs.spring.io/spring-data/jpa/reference/4.1/repositories/definition.html#repositories.definition-tuning) | 공식 | 2026-12-27 · Spring Data JPA 4.1 레퍼런스 웹판 4.1.4(저장소는 4.1.1) | 사람 판단 |
| JPA-2 | 이름 | 조회는 메서드 이름에서 파생하고(`findBy…And…`), 이름 파서가 지원하지 않거나 이름이 쓸데없이 길어지면 `@Query`(또는 이름 붙은 쿼리)로 선언한다 | [JPA Query Methods — Declared Queries](https://docs.spring.io/spring-data/jpa/reference/4.1/jpa/query-methods.html#jpa.query-methods.declared-queries) | 공식 | 2026-12-27 · Spring Data JPA 4.1 레퍼런스 웹판 4.1.4(저장소는 4.1.1) | 사람 판단 |
| JPA-3 | 구조 | 저장소가 물려받은 CRUD 메서드는 읽기면 `readOnly` 트랜잭션, 나머지는 기본 `@Transactional` 로 돈다 — 선언한 쿼리 메서드(파생 `findBy…`·`@Query`·default 메서드)에는 트랜잭션 설정이 붙지 않으니 저장소 인터페이스나 그 메서드에 `@Transactional` 을 단다. 저장소 여러 개를 묶는 CRUD 밖 작업의 트랜잭션 경계는 서비스(파사드)의 `@Transactional` 로 정한다 | [Transactionality](https://docs.spring.io/spring-data/jpa/reference/4.1/jpa/transactions.html), [Transactional query methods](https://docs.spring.io/spring-data/jpa/reference/4.1/jpa/transactions.html#transactional-query-methods) | 공식 | 2026-12-27 · Spring Data JPA 4.1 레퍼런스 웹판 4.1.4(저장소는 4.1.1) | grep |

### Spring Security

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| SS-1 | 구조 | `HttpSecurity` 를 쓰면 늘 `authorizeHttpRequests` 로 인가 규칙을 선언한다 — 규칙은 앞선 것이 이기는 순서로 적고 마지막에 `anyRequest()` 로 나머지를 정한다 | [Authorize HttpServletRequests](https://docs.spring.io/spring-security/reference/7.1/servlet/authorization/authorize-http-requests.html), [Authorizing an Endpoint](https://docs.spring.io/spring-security/reference/7.1/servlet/authorization/authorize-http-requests.html#authorizing-endpoints) | 공식 | 2026-12-27 · Spring Security 7.1 레퍼런스 웹판(저장소는 7.1.1) | 사람 판단 |
| SS-2 | 관용구 | 정적 자원 같은 공개 경로도 필터 체인에서 빼지(`ignoring`) 말고 `permitAll` 로 허용한다(빼면 보안 헤더를 못 쓴다) | [Favor permitAll over ignoring](https://docs.spring.io/spring-security/reference/7.1/servlet/authorization/authorize-http-requests.html#favor-permitall) | 공식 | 2026-12-27 · Spring Security 7.1 레퍼런스 웹판(저장소는 7.1.1) | grep |
| SS-3 | 오류 처리 | 보통 사용자의 브라우저가 처리할 수 있는 요청에는 CSRF 보호를 켠다 — 브라우저가 아닌 클라이언트만 쓰는 서비스면 끌 수 있다 | [CSRF — When to use CSRF protection](https://docs.spring.io/spring-security/reference/7.1/features/exploits/csrf.html#csrf-when) | 공식 | 2026-12-27 · Spring Security 7.1 레퍼런스 웹판(저장소는 7.1.1) | 사람 판단 |
| SS-4 | 관용구 | 비밀번호는 적응형 단방향 함수로 저장하고, `PasswordEncoderFactories` 로 만든 `DelegatingPasswordEncoder` 를 써 지금 권장 방식으로 인코딩하면서 옛 형식 검증과 나중의 방식 교체를 열어 둔다 | [Password Storage — DelegatingPasswordEncoder](https://docs.spring.io/spring-security/reference/7.1/features/authentication/password-storage.html#authentication-password-storage-dpe) | 공식 | 2026-12-27 · Spring Security 7.1 레퍼런스 웹판(저장소는 7.1.1) | grep |

### Bean Validation

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| BV-1 | 관용구 | 컨트롤러의 `@RequestBody`·`@ModelAttribute`·`@RequestPart` 인자(명령 객체)는 `@jakarta.validation.Valid` 나 `@Validated` 를 달아 검증한다 — 실패는 `MethodArgumentNotValidException` 으로 올라온다 | [Spring Framework 7.0 Web MVC — Validation](https://docs.spring.io/spring-framework/reference/7.0/web/webmvc/mvc-controller/ann-validation.html) | 공식 | 2026-12-27 · Spring Framework 7.0 레퍼런스 웹판 7.0.12(저장소는 7.0.9) | grep |
| BV-2 | 구조 | 일반 빈의 메서드 인자·반환값에 제약 애너테이션을 달아 검증하려면 그 클래스에 타입 수준 `@Validated` 를 단다 | [Spring Boot — Validation](https://docs.spring.io/spring-boot/4.1/reference/io/validation.html) | 공식 | 2026-12-27 · Spring Boot 4.1 레퍼런스 웹판 4.1.3(저장소는 4.1.1) | grep |

### Gradle Kotlin DSL

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| GR-1 | 구조 | 빌드 스크립트는 Groovy DSL(`build.gradle`)보다 Kotlin DSL(`build.gradle.kts`)로 쓴다 | [General Best Practices — Use Kotlin DSL](https://docs.gradle.org/9.7.1/userguide/best_practices_general.html#use_kotlin_dsl) | 공식 | 2026-12-27 · Gradle 9.7.1 사용자 안내서(저장소 래퍼와 같은 판) | `git ls-files` |
| GR-2 | 구조 | 플러그인은 늘 `plugins { }` 블록으로 적용한다(`buildscript` 클래스패스 + `apply` 대신) | [General Best Practices — Apply Plugins Using the plugins Block](https://docs.gradle.org/9.7.1/userguide/best_practices_general.html#use_the_plugins_block) | 공식 | 2026-12-27 · Gradle 9.7.1 사용자 안내서(저장소 래퍼와 같은 판) | grep |
| GR-3 | 관용구 | 쓰는 메이저 판의 최신 마이너 판 Gradle 에 머물고, 플러그인도 맞는 최신 판으로 꾸준히 올린다 | [General Best Practices — Use the Latest Minor Version of Gradle](https://docs.gradle.org/9.7.1/userguide/best_practices_general.html#use_latest_minor_versions) | 공식 | 2026-12-27 · Gradle 9.7.1 사용자 안내서(저장소 래퍼와 같은 판) | 사람 판단 |
| GR-4 | 구조 | 의존성 판은 버전 카탈로그(`gradle/libs.versions.toml`)에 모아 한곳에서 관리한다 | [Best Practices for Dependencies — Use Version Catalogs](https://docs.gradle.org/9.7.1/userguide/best_practices_dependencies.html#use_version_catalogs) | 공식 | 2026-12-27 · Gradle 9.7.1 사용자 안내서(저장소 래퍼와 같은 판) | `git ls-files` |
| GR-5 | 구조 | 플러그인·의존성 저장소(`repositories`)는 `settings.gradle.kts` 에 선언한다 — 그 자리의 `dependencyResolutionManagement` API 는 아직 incubating 이다 | [Best Practices for Dependencies — Set up your Dependency Repositories in the Settings file](https://docs.gradle.org/9.7.1/userguide/best_practices_dependencies.html#set_up_repositories_in_settings) | 공식 | 2026-12-27 · Gradle 9.7.1 사용자 안내서(저장소 래퍼와 같은 판) | grep |
| GR-6 | 관용구 | 이행 의존성을 뺄 때는(`exclude`) 되도록 좁게 건다 | [Best Practices for Dependencies — Apply Exclusions Narrowly](https://docs.gradle.org/9.7.1/userguide/best_practices_dependencies.html#apply_exclusions_narrowly) | 공식 | 2026-12-27 · Gradle 9.7.1 사용자 안내서(저장소 래퍼와 같은 판) | 사람 판단 |
| GR-7 | 관용구 | 태스크·확장을 설정할 때 `Provider` 에 `get()` 을 부르지 않고 `map()`·`flatMap()` 으로 잇는다(값은 태스크 실행 때 늦게 꺼낸다) | [Best Practices for Tasks — Do not call get() on a Provider outside a Task action](https://docs.gradle.org/9.7.1/userguide/best_practices_tasks.html#avoid_provider_get_outside_task_action) | 공식 | 2026-12-27 · Gradle 9.7.1 사용자 안내서(저장소 래퍼와 같은 판) | 사람 판단 |

### Flyway

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| FW-1 | 이름 | 버전 마이그레이션 파일 이름은 `접두어 버전 구분자 설명 접미어` 꼴이고 기본값으로는 `V1.1__My_description.sql` 이다 — 버전은 마이그레이션마다 달라야 한다 | [Flyway SQL Migration Prefix Setting](https://documentation.red-gate.com/flyway/reference/configuration/flyway-namespace/flyway-sql-migration-prefix-setting), [Versioned migrations — Naming](https://documentation.red-gate.com/flyway/flyway-concepts/migrations/versioned-migrations) | 공식 | 2026-12-27 · Redgate Flyway 문서 웹판(페이지 갱신 2026-12-16·2024-12-23, 저장소는 12.4.0) | `git ls-files` |
| FW-2 | 이름 | 버전은 점이나 밑줄로 나눈 숫자이고 숫자 순으로 적용된다 — 대부분은 0을 앞에 채운 증가 정수면 충분하다 | [Versioned migrations — Naming](https://documentation.red-gate.com/flyway/flyway-concepts/migrations/versioned-migrations) | 공식 | 2026-12-27 · Redgate Flyway 문서 웹판(페이지 갱신 2024-12-23, 저장소는 12.4.0) | `git ls-files` |
| FW-3 | 구조 | 계속 쓰는 환경에 이미 적용된 버전 마이그레이션은 고치지 않는다(체크섬으로 바뀜을 잡는다) — 바꿀 것은 새 버전 마이그레이션으로 앞으로 고친다 | [Versioned migrations](https://documentation.red-gate.com/flyway/flyway-concepts/migrations/versioned-migrations) | 공식 | 2026-12-27 · Redgate Flyway 문서 웹판(페이지 갱신 2024-12-23, 저장소는 12.4.0) | `git log` |

### JUnit

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| JU-1 | 테스트 모양 | 테스트 클래스·테스트 메서드·생명주기 메서드는 `private` 이면 안 되고, 다른 패키지의 테스트 클래스가 상속하는 등 기술적 이유가 없으면 `public` 을 붙이지 않는다 | [Test Classes and Methods — Class and method visibility](https://docs.junit.org/6.0.3/writing-tests/test-classes-and-methods.html) | 공식 | 2026-12-27 · JUnit 6.0.3 사용자 안내서(저장소가 쓰는 판) | grep |
| JU-2 | 테스트 모양 | 특정 예외가 나야 하는 조건은 단언으로 검사한다 — JUnit 의 `assertThrows()`·`assertThrowsExactly()`(돌려받은 예외를 더 본다) 또는, JUnit 팀이 더 많은 기능이 필요할 때 권하는 AssertJ 같은 서드파티 단언 라이브러리로 | [Exception Handling — Using assertThrows()](https://docs.junit.org/6.0.3/writing-tests/exception-handling.html#expected-assertThrows), [Assertions — Third-party Assertion Libraries](https://docs.junit.org/6.0.3/writing-tests/assertions.html#third-party) | 공식 | 2026-12-27 · JUnit 6.0.3 사용자 안내서(저장소가 쓰는 판) | grep |

### Testcontainers

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| TC-1 | 관용구 | 컨테이너는 `DockerImageName` 을 받는 생성자로 만들고, 이미지 이름은 운영에서 쓰는 판과 맞춘 상수처럼 다룬다(인자 없는 생성자·문자열 생성자는 1.15.0 부터 폐기 예정) | [Creating a container — Specifying an image](https://java.testcontainers.org/features/creating_container/#specifying-an-image) | 공식 | 2026-12-27 · Testcontainers for Java 판 표시 없는 웹 최신판(저장소는 2.0.5) | grep |
| TC-2 | 구조 | Spring Boot 테스트에서 컨테이너는 테스트 설정(`@TestConfiguration(proxyBeanMethods = false)`)의 `@Bean` 으로 선언해 Spring 이 생명주기를 맡게 한다 — 그 컨텍스트를 쓰는 테스트들이 컨테이너를 같이 쓴다 | [Spring Boot Testcontainers — Using Spring Beans](https://docs.spring.io/spring-boot/4.1/reference/testing/testcontainers.html#testing.testcontainers.spring-beans) | 공식 | 2026-12-27 · Spring Boot 4.1 레퍼런스 웹판 4.1.3(저장소는 4.1.1) | grep |
| TC-3 | 관용구 | Spring Boot 테스트에서 컨테이너 연결 정보는 `@ServiceConnection` 으로 잇는다 — `@DynamicPropertySource` 는 더 길지만 더 유연한 대안이다 | [Spring Boot Testcontainers — Service Connections](https://docs.spring.io/spring-boot/4.1/reference/testing/testcontainers.html#testing.testcontainers.service-connections), [Dynamic Properties](https://docs.spring.io/spring-boot/4.1/reference/testing/testcontainers.html#testing.testcontainers.dynamic-properties) | 공식 | 2026-12-27 · Spring Boot 4.1 레퍼런스 웹판 4.1.3(저장소는 4.1.1) | grep |

적용 범위 밖: Oracle 의 "Code Conventions for the Java Programming Language"(1997, 더 고치지 않는 보관 문서)는 넣지 않았다 — 이름 규칙은 같은 내용을 현재 판으로 싣는 JLS 6.1 을, 포맷은 지금도 고치는 Google Java Style 을 따랐다. Spring Framework 의 자체 코드 스타일(탭 들여쓰기 등)은 Spring 프로젝트 기여자용 규칙이라 사용자 코드 관례로 넣지 않았다.

### 저장소 결정과 부딪히는 관례

| 관례 | 저장소 결정 | 근거 |
|---|---|---|
| JV-10 밖에서 보이는 클래스에도 Javadoc | 최상위 클래스 설명은 Javadoc 대신 source-header YAML 머리(`// ---` 의 `description`)와 `// [설계 메모]` 줄 주석, 줄 끝 `// ---- N` 표식과 짝지은 파일 끝 번호 노트에 둔다. 멤버 Javadoc(`/** */`)은 그대로 둔다(줄 주석 안의 `{@code}`·`{@link}` 만 백틱으로 바꿨다) | [TASK-68 source-header 적용 AC #4](<../backlog/tasks/task-68 - source-header-적용-toy-project-react-next-spring-postgresql-terraform-aws.md>), [TASK-78 머리 4절 적용](<../backlog/tasks/task-78 - 품질-source-header-Q001-4절왜동작확인한계-적용.md>), [표식·노트 검사기](../scripts/test/source_header_check.py) |
| SB-5 조각만 보는 테스트는 슬라이스로 — 컨텍스트 캐시로 컨테이너를 같이 쓴다(TC-2) | `@DataJpaTest` 저장소 슬라이스는 통합 층으로 세고, 클래스마다 `@DirtiesContext(AFTER_CLASS)` 로 컨텍스트와 컨테이너를 닫는다(캐시에 남으면 5GB VM 에서 시간 민감 통합 테스트가 흔들렸다, TASK-72 실측) | [테스트 경계 지도 — 백엔드 층 나누기](test-boundaries.md) |

결정 문서 없이 지금 코드가 관례와 다른 곳 — 눈에 띈 예만 적고, 전수와 수는 격차 측정 TASK-89 가 잰다: JV-4(들여쓰는 줄이 있는 Java 파일은 모두 탭으로 들여쓴다 — Spring Initializr 가 만든 모양을 따랐다), JV-3(import 를 static, java·javax, jakarta, org, com 처럼 최상위 이름별 여러 묶음으로 나누고 그 사이에 빈 줄을 둔다), JV-5(100자가 넘는 줄이 많다), SB-3(`@Value("${app.…}")` 로 설정을 하나씩 받는 곳이 있다), GR-4(버전 카탈로그 없이 `build.gradle.kts` 에 판을 직접 적는다), GR-5(`repositories` 가 `build.gradle.kts` 에 있다), GR-7(설정 단계에서 `Provider` 의 `getOrElse`·`orNull` 로 값을 꺼낸다). 예외 단언은 AssertJ `assertThatThrownBy` 를 쓰는데, 이는 JU-2 안이다.

## 프론트

대상: `frontend/` 의 TypeScript 소스(`*.tsx` 95·`*.ts` 53, 테스트 포함), `eslint.config.mjs`·`tsconfig.json`·`vitest.config.mts`·`playwright.config.ts`·`src/app/globals.css`. 기술 목록은 `package.json` 의 `dependencies`·`devDependencies` 이름을 하나씩 소절이나 '제외'로 나눠 뽑는다(conventions_test 의 `fe_classify` — 모르는 패키지가 생기면 검사가 실패한다). 판은 `package-lock.json` 에 잠긴 값이다(2026-12-27): Next.js 16.4.3, React 19.3.0, TypeScript 5.9.3, Tailwind CSS 4.3.3, ESLint 9.39.5(`eslint-config-next` 16.4.3), TanStack Query 5.104.2, Vitest 5.0.3, React Testing Library 16.3.3·user-event 14, Playwright 1.64.0.

소절 없이 두는 것(제외): 품질 도구 Stryker·`@vitest/coverage-v8`(측정 도구 — [테스트 경계 지도](test-boundaries.md)), 라이브러리 API(Base UI·class-variance-authority·cn·lucide-react·shadcn·ajv·ajv-formats·axe-core·openapi-typescript — 쓰는 법은 각 라이브러리 API 문서의 몫이고 doc-5 의 여섯 갈래에 드는 공식 관례가 없다), MSW(공식 모범 사례 문서가 있지만 테스트 안에서만 쓰는 모의 도구라 Vitest·Testing Library 소절과 [테스트 경계 지도](test-boundaries.md)에 맡긴다). `react-dom`·`@types/react*`·`@vitejs/plugin-react` 는 React, `@types/node` 는 TypeScript, `@tailwindcss/turbopack`·`tw-animate-css` 는 Tailwind CSS, `eslint-config-next` 는 ESLint, `jsdom` 은 Vitest, `@testing-library/react`·`dom`·`jest-dom`·`user-event` 는 Testing Library 소절이 다룬다. Stryker 는 `@stryker-mutator/core`·`vitest-runner` 둘이다.

Next.js·React·Tailwind·TanStack Query·Vitest·Testing Library·Playwright 문서는 판마다 주소를 따로 두지 않아(ESLint 만 `v9.x`) 웹 최신판을 링크했다. 저장소 판과 웹판이 다르면 확인 칸에 둘 다 적었다. 검사 칸의 `ESLint <규칙>` 은 이 저장소 설정(`eslint-config-next` 의 core-web-vitals·typescript)에서 켜진 규칙이다(`npx eslint --print-config` 로 확인). 정적 export 가 지원하지 않는 기능(서버 함수·요청 때 그리기·기본 이미지 최적화 등)은 [Static Exports — Unsupported Features](https://nextjs.org/docs/app/guides/static-exports#unsupported-features)에 있고, 그런 기능에만 걸리는 관례는 넣지 않았다.

### Next.js

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| NX-1 | 구조 | `app/` 아래 폴더가 경로 조각이 되고, 조각을 공개하는 것은 `page`·`route` 파일뿐이다 — 틀은 `layout`, 로딩은 `loading`, 오류는 `error`, 없는 자원은 `not-found` 처럼 정해진 파일 이름으로 두고, 그 밖의 파일은 같은 폴더에 둬도(colocation) 라우팅되지 않는다 | [Project structure — Routing Files](https://nextjs.org/docs/app/getting-started/project-structure#routing-files), [Colocation](https://nextjs.org/docs/app/getting-started/project-structure#colocation) | 공식 | 2026-12-27 · Next.js 웹 문서 v16.5.3(저장소는 16.4.3) | `git ls-files` |
| NX-2 | 구조 | 라우팅과 상관없는 파일을 어디 둘지는 Next 가 보여 주는 방식(경로 폴더에 같이 두기, 밑줄로 시작하는 비공개 폴더 `_components`, `app` 밖 `src/components` 등) 가운데 하나를 골라 저장소 안에서 한결같이 쓴다 — 문서는 어느 것도 강제하지 않는다 | [Project structure — Colocation](https://nextjs.org/docs/app/getting-started/project-structure#colocation), [Private folders](https://nextjs.org/docs/app/getting-started/project-structure#private-folders), [Store project files outside of app](https://nextjs.org/docs/app/getting-started/project-structure#store-project-files-outside-of-app) | 공식 | 2026-12-27 · Next.js 웹 문서 v16.5.3(저장소는 16.4.3) | 사람 판단 |
| NX-3 | 구조 | 값이 바뀌는 경로 조각은 대괄호 폴더(`[slug]`, 모두 받기 `[...slug]`)로 만들고 값은 `params` 로 읽는다 | [Dynamic routes](https://nextjs.org/docs/app/getting-started/project-structure#dynamic-routes) | 공식 | 2026-12-27 · Next.js 웹 문서 v16.5.3(저장소는 16.4.3) | `git ls-files` |
| NX-4 | 관용구 | 컴포넌트는 기본이 서버 컴포넌트다 — `'use client'` 는 상호작용하는 컴포넌트를 정의한 파일 맨 위에만 붙여, 큰 UI 를 통째로 클라이언트 컴포넌트로 만들지 않는다(클라이언트 JS 묶음을 줄인다) | [Server and Client Components — Reducing JS bundle size](https://nextjs.org/docs/app/getting-started/server-and-client-components#reducing-js-bundle-size) | 공식 | 2026-12-27 · Next.js 웹 문서 v16.5.3(저장소는 16.4.3) | grep |
| NX-5 | 관용구 | 브라우저 묶음에는 `NEXT_PUBLIC_` 이 붙은 환경 변수만 빌드 때 값으로 박힌다 — 비밀 값은 접두어 없는 변수에만 두고, 서버 전용 모듈이 클라이언트에 섞여 들어가지 않게 한다 | [Environment variables — Bundling for the Browser](https://nextjs.org/docs/app/guides/environment-variables#bundling-environment-variables-for-the-browser), [Preventing environment poisoning](https://nextjs.org/docs/app/getting-started/server-and-client-components#preventing-environment-poisoning) | 공식 | 2026-12-27 · Next.js 웹 문서 v16.5.3(저장소는 16.4.3) | grep |
| NX-6 | 오류 처리 | 잡히지 않은 예외는 경로 조각의 `error` 파일(클라이언트 컴포넌트)이 오류 경계로 받아 대체 화면을 보이고, 루트 레이아웃의 오류는 `global-error` 가 받는다 — (같은 문서의 '예상한 오류는 값으로' 절은 정적 export 가 지원하지 않는 Server Function 용이라 여기 넣지 않는다) | [Error Handling — Handling uncaught exceptions](https://nextjs.org/docs/app/getting-started/error-handling#handling-uncaught-exceptions), [Nested error boundaries](https://nextjs.org/docs/app/getting-started/error-handling#nested-error-boundaries) | 공식 | 2026-12-27 · Next.js 웹 문서 v16.5.3(저장소는 16.4.3) | `git ls-files` |
| NX-7 | 관용구 | 앱 안의 경로 사이 이동은 `<Link>`(`next/link`)로 한다 — 화면에 들어온 링크의 경로를 미리 불러와 이동이 바로 된다 | [Linking and Navigating — Prefetching](https://nextjs.org/docs/app/getting-started/linking-and-navigating#prefetching) | 공식 | 2026-12-27 · Next.js 웹 문서 v16.5.3(저장소는 16.4.3) | ESLint `@next/next/no-html-link-for-pages` |
| NX-8 | 구조 | 미리 그리는(prerender) 경로에서 `useSearchParams` 를 부르면 가장 가까운 `Suspense` 경계까지 클라이언트에서 그려진다 — 그 컴포넌트를 `Suspense` 로 감싸 나머지가 미리 그려지게 한다 | [useSearchParams — Prerendering](https://nextjs.org/docs/app/api-reference/functions/use-search-params#prerendering) | 공식 | 2026-12-27 · Next.js 웹 문서 v16.5.3(저장소는 16.4.3) | grep |

### React

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| RE-1 | 이름 | 컴포넌트 이름은 대문자로 시작한다(소문자면 HTML 태그로 읽혀 동작하지 않는다) | [Your First Component — Step 2: Define the function](https://react.dev/learn/your-first-component#step-2-define-the-function) | 공식 | 2026-12-27 · react.dev(React 19.3 줄, 저장소는 19.3.0) | 사람 판단 |
| RE-2 | 관용구 | Hook(`use` 로 시작하는 함수)은 컴포넌트·사용자 Hook 몸통의 맨 위에서만 부른다 — 반복·조건·중첩 함수·`try`/`catch`/`finally` 안이나 이른 `return` 뒤에서 부르지 않는다 | [Rules of Hooks — Only call Hooks at the top level](https://react.dev/reference/rules/rules-of-hooks#only-call-hooks-at-the-top-level) | 공식 | 2026-12-27 · react.dev(React 19.3 줄, 저장소는 19.3.0) | ESLint `react-hooks/rules-of-hooks` |
| RE-3 | 관용구 | 렌더는 순수하게 둔다 — 부수 효과는 렌더 밖(이벤트 핸들러·Effect)에서, props·state·Hook 에 넘긴 값과 JSX 에 넘긴 값은 바꾸지 않는다 | [Side effects must run outside of render](https://react.dev/reference/rules/components-and-hooks-must-be-pure#side-effects-must-run-outside-of-render), [Props and state are immutable](https://react.dev/reference/rules/components-and-hooks-must-be-pure#props-and-state-are-immutable) | 공식 | 2026-12-27 · react.dev(React 19.3 줄, 저장소는 19.3.0) | ESLint `react-hooks/purity`·`react-hooks/immutability`·`react-hooks/globals`(일부), 나머지는 사람 판단 |
| RE-4 | 관용구 | 컴포넌트 함수는 직접 부르지 않고 JSX 로만 쓰며, Hook 을 보통 값처럼 넘기거나 동적으로 바꾸지 않는다 | [Never call component functions directly](https://react.dev/reference/rules/react-calls-components-and-hooks#never-call-component-functions-directly), [Never pass around Hooks as regular values](https://react.dev/reference/rules/react-calls-components-and-hooks#never-pass-around-hooks-as-regular-values) | 공식 | 2026-12-27 · react.dev(React 19.3 줄, 저장소는 19.3.0) | 사람 판단 |
| RE-5 | 관용구 | 목록의 `key` 는 형제 사이에 유일하고 바뀌지 않는 데이터의 ID 로 준다 — 배열 순번이나 렌더 중에 만든 값(`Math.random()` 등)은 쓰지 않는다 | [Rendering Lists — Rules of keys](https://react.dev/learn/rendering-lists#rules-of-keys), [Why does React need keys?](https://react.dev/learn/rendering-lists#why-does-react-need-keys) | 공식 | 2026-12-27 · react.dev(React 19.3 줄, 저장소는 19.3.0) | ESLint `react/jsx-key`(빠진 key 만), 순번 key 는 grep |
| RE-6 | 관용구 | props·state 로 계산되는 값은 렌더 중에 계산하고, 사용자 동작에 따른 일은 이벤트 핸들러에서 한다 — Effect 는 바깥 시스템(네트워크·브라우저 API 등)과 맞출 때만 쓴다 | [You Might Not Need an Effect — How to remove unnecessary Effects](https://react.dev/learn/you-might-not-need-an-effect#how-to-remove-unnecessary-effects) | 공식 | 2026-12-27 · react.dev(React 19.3 줄, 저장소는 19.3.0) | ESLint `react-hooks/set-state-in-effect`(일부), 나머지는 사람 판단 |
| RE-7 | 이름 | 사용자 Hook 이름은 `use` 다음 대문자로 시작하고(`useOnlineStatus`), Hook 을 하나도 부르지 않는 함수에는 `use` 를 붙이지 않는다 | [Reusing Logic with Custom Hooks — Hook names always start with use](https://react.dev/learn/reusing-logic-with-custom-hooks#hook-names-always-start-with-use) | 공식 | 2026-12-27 · react.dev(React 19.3 줄, 저장소는 19.3.0) | 사람 판단 |

### TypeScript

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| TS-1 | 관용구 | `tsconfig.json` 에 `strict` 를 켠다 — `noImplicitAny`·`strictNullChecks` 등 엄격 검사 묶음이 함께 켜진다 | [TSConfig Option: strict](https://www.typescriptlang.org/tsconfig/strict.html) | 공식 | 2026-12-27 · 판 표시 없는 웹 핸드북(웹 최신 TS 6.0, 저장소는 5.9.3) | grep |
| TS-2 | 관용구 | `any` 를 타입으로 쓰지 않는다(그 값의 타입 검사를 끄는 것과 같다) — 무엇이 올지 모르면 `unknown` 을 쓴다 | [Do's and Don'ts — any](https://www.typescriptlang.org/docs/handbook/declaration-files/do-s-and-don-ts.html#any), [Everyday Types — any](https://www.typescriptlang.org/docs/handbook/2/everyday-types.html#any) | 공식 | 2026-12-27 · 판 표시 없는 웹 핸드북(웹 최신 TS 6.0, 저장소는 5.9.3) | ESLint `@typescript-eslint/no-explicit-any` |
| TS-3 | 관용구 | 타입에 `Number`·`String`·`Boolean`·`Symbol`·`Object` 대신 `number`·`string`·`boolean`·`symbol`·`object` 를 쓴다 | [Do's and Don'ts — Number, String, Boolean, Symbol and Object](https://www.typescriptlang.org/docs/handbook/declaration-files/do-s-and-don-ts.html#number-string-boolean-symbol-and-object) | 공식 | 2026-12-27 · 판 표시 없는 웹 핸드북(웹 최신 TS 6.0, 저장소는 5.9.3) | ESLint `@typescript-eslint/no-wrapper-object-types` |
| TS-4 | 관용구 | 반환값을 쓰지 않는 콜백의 반환 타입은 `any` 가 아니라 `void` 로 적는다 | [Do's and Don'ts — Return Types of Callbacks](https://www.typescriptlang.org/docs/handbook/declaration-files/do-s-and-don-ts.html#return-types-of-callbacks) | 공식 | 2026-12-27 · 판 표시 없는 웹 핸드북(웹 최신 TS 6.0, 저장소는 5.9.3) | 사람 판단 |
| TS-5 | 오류 처리 | null 아님 단언 `!` 은 값이 `null`·`undefined` 일 수 없다고 아는 곳에서만 쓴다 — 실행 때 확인하지 않는 타입 단언이다 | [Everyday Types — Non-null Assertion Operator](https://www.typescriptlang.org/docs/handbook/2/everyday-types.html#non-null-assertion-operator-postfix-) | 공식 | 2026-12-27 · 판 표시 없는 웹 핸드북(웹 최신 TS 6.0, 저장소는 5.9.3) | grep |

### Tailwind CSS

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| TW-1 | 관용구 | 클래스 이름을 문자열 잇기·보간으로 만들지 않고 늘 완전한 이름으로 적는다 — props 로 조각을 받아 붙이지 말고 props 값을 완전한 클래스 이름에 대응시킨다(Tailwind 는 소스를 글자로 훑어 클래스를 찾는다) | [Detecting classes in source files — Dynamic class names](https://tailwindcss.com/docs/detecting-classes-in-source-files#dynamic-class-names) | 공식 | 2026-12-27 · Tailwind CSS v4 웹 문서(저장소는 4.3.3) | grep |
| TW-2 | 구조 | 여러 파일에서 같은 모양을 다시 쓰면 React 에서는 CSS 클래스로 묶지 말고 컴포넌트로 뽑는다 | [Styling with utility classes — Using components](https://tailwindcss.com/docs/styling-with-utility-classes#using-components) | 공식 | 2026-12-27 · Tailwind CSS v4 웹 문서(저장소는 4.3.3) | 사람 판단 |
| TW-3 | 구조 | 색·글꼴·그림자 같은 디자인 값은 CSS 의 `@theme` 테마 변수로 정해 그 이름의 유틸리티를 만든다 | [Theme variables — Customizing your theme](https://tailwindcss.com/docs/theme#customizing-your-theme) | 공식 | 2026-12-27 · Tailwind CSS v4 웹 문서(저장소는 4.3.3) | grep |
| TW-4 | 관용구 | 값이 DB·API 같은 동적 출처에서 오면 inline `style` 로 주거나, inline 으로 정한 CSS 변수를 유틸리티가 참조하게 한다 | [Styling with utility classes — When to use inline styles](https://tailwindcss.com/docs/styling-with-utility-classes#when-to-use-inline-styles) | 공식 | 2026-12-27 · Tailwind CSS v4 웹 문서(저장소는 4.3.3) | 사람 판단 |
| TW-5 | 포맷 | 클래스 순서는 공식 Prettier 플러그인이 정하는 순서를 따른다 | [Editor setup — Class sorting with Prettier](https://tailwindcss.com/docs/editor-setup#class-sorting-with-prettier) | 공식 | 2026-12-27 · Tailwind CSS v4 웹 문서(저장소는 4.3.3) | (제안) prettier-plugin-tailwindcss |

### ESLint

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| ES-1 | 구조 | 설정은 flat config 파일 하나(`eslint.config.js`·`.mjs`·`.cjs`, 또는 추가 설정으로 `.ts`)에 둔다 | [Configuration Files — Configuration File](https://eslint.org/docs/v9.x/use/configure/configuration-files#configuration-file) | 공식 | 2026-12-27 · ESLint v9.x 문서 v9.39.5(저장소는 9.39.5) | `git ls-files` |
| ES-2 | 오류 처리 | 줄 안에서 규칙을 끄는 주석은 분명한 이유가 있을 때만 쓰고, 그 이유를 주석의 `--` 뒤에 적는다 — 임시로 껐다면 후속 작업을 만든다 | [Configure Rules — Disabling Rules: Using configuration comments](https://eslint.org/docs/v9.x/use/configure/rules#using-configuration-comments-1) | 공식 | 2026-12-27 · ESLint v9.x 문서 v9.39.5(저장소는 9.39.5) | grep |

### TanStack Query

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| TQ-1 | 관용구 | 쿼리 키는 맨 위가 배열이다 — 자원 이름 문자열 다음에 ID·조건 같은 직렬화되는 값을 넣어 데이터를 하나로 가리킨다 | [Query Keys](https://tanstack.com/query/latest/docs/framework/react/guides/query-keys), [Array Keys with variables](https://tanstack.com/query/latest/docs/framework/react/guides/query-keys#array-keys-with-variables) | 공식 | 2026-12-27 · TanStack Query latest(v5) 웹 문서(저장소는 5.104.2) | 사람 판단 |
| TQ-2 | 관용구 | 쿼리 함수가 쓰는 바뀌는 값은 모두 쿼리 키에 넣는다 — 키가 쿼리 함수의 의존 목록 노릇을 해 값마다 따로 캐시되고 값이 바뀌면 다시 받는다 | [If your query function depends on a variable, include it in your query key](https://tanstack.com/query/latest/docs/framework/react/guides/query-keys#if-your-query-function-depends-on-a-variable-include-it-in-your-query-key) | 공식 | 2026-12-27 · TanStack Query latest(v5) 웹 문서(저장소는 5.104.2) | (제안) @tanstack/eslint-plugin-query `exhaustive-deps` |

### Vitest

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| VT-1 | 이름 | 테스트 파일 이름은 `*.test.*`·`*.spec.*` 로 짓는다(기본 `include` 가 `**/*.{test,spec}.?(c\|m)[jt]s?(x)`) | [Config — include](https://vitest.dev/config/include#include) | 공식 | 2026-12-27 · Vitest 웹 문서 v5.1.2(저장소는 5.0.3) | `git ls-files` |
| VT-2 | 구조 | 테스트 API(`describe`·`it`·`expect`·`vi`)는 `vitest` 에서 import 한다 — 기본(`globals: false`)이 명시성을 위해 전역 API 를 주지 않는다 | [Config — globals](https://vitest.dev/config/globals#globals) | 공식 | 2026-12-27 · Vitest 웹 문서 v5.1.2(저장소는 5.0.3) | grep |
| VT-3 | 테스트 모양 | `vi.spyOn` 으로 바꾼 원래 구현은 테스트마다 되돌린다 — 설정 `restoreMocks`(기본 꺼짐)나 `vi.restoreAllMocks()`·`mockRestore()` 로. 모의 호출 기록은 `clearMocks`(웹판 기본 켜짐)가 테스트마다 지우고, 구현까지 지우려면 `mockReset` | [Mocking](https://vitest.dev/guide/mocking#mocking), [Config — restoreMocks](https://vitest.dev/config/restoremocks#restoremocks), [clearMocks](https://vitest.dev/config/clearmocks#clearmocks), [mockReset](https://vitest.dev/config/mockreset#mockreset) | 공식 | 2026-12-27 · Vitest 웹 문서 v5.1.2(저장소는 5.0.3) | grep |

### Testing Library

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| TL-1 | 테스트 모양 | 요소는 모두가 접근할 수 있는 쿼리부터 찾는다 — `getByRole`(이름 옵션과 함께)을 먼저, 그다음 `getByLabelText`·`getByPlaceholderText`·`getByText`·`getByDisplayValue`, `getByTestId` 는 마지막 | [About Queries — Priority](https://testing-library.com/docs/queries/about#priority) | 공식 | 2026-12-27 · 판 표시 없는 웹 문서(저장소 @testing-library/react 16.3.3·user-event 14) | grep |
| TL-2 | 테스트 모양 | 사용자 상호작용은 대개 `fireEvent` 대신 `user-event` 로 흉내 낸다 — 실제 상호작용이 내는 여러 이벤트와 확인을 함께 일으킨다 | [user-event — Differences from fireEvent](https://testing-library.com/docs/user-event/intro#differences-from-fireevent), [Firing Events](https://testing-library.com/docs/dom-testing-library/api-events) | 공식 | 2026-12-27 · 판 표시 없는 웹 문서(저장소 @testing-library/react 16.3.3·user-event 14) | grep |

### Playwright

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| PW-1 | 테스트 모양 | 위치 지정은 사용자에게 보이는 속성(`getByRole` 등 로케이터)으로 하고, DOM 구조·CSS 클래스·XPath 에 기대지 않는다 | [Best Practices — Prefer user-facing attributes](https://playwright.dev/docs/best-practices#prefer-user-facing-attributes-to-xpath-or-css-selectors), [Use locators](https://playwright.dev/docs/best-practices#use-locators) | 공식 | 2026-12-27 · 판 표시 없는 웹 문서(저장소는 1.64.0) | grep |
| PW-2 | 테스트 모양 | 단언은 조건이 맞을 때까지 기다렸다 다시 보는 web-first 단언(`await expect(locator).toBeVisible()`)으로 하고, `isVisible()` 결과를 손으로 견주지 않는다 | [Best Practices — Use web first assertions](https://playwright.dev/docs/best-practices#use-web-first-assertions) | 공식 | 2026-12-27 · 판 표시 없는 웹 문서(저장소는 1.64.0) | grep |
| PW-3 | 테스트 모양 | 테스트는 서로 기대지 않고 저마다의 저장소·세션·데이터·쿠키로 돈다 — 겹치는 준비는 before 훅으로 | [Best Practices — Make tests as isolated as possible](https://playwright.dev/docs/best-practices#make-tests-as-isolated-as-possible) | 공식 | 2026-12-27 · 판 표시 없는 웹 문서(저장소는 1.64.0) | 사람 판단 |

### 저장소 결정과 부딪히는 관례

| 관례 | 저장소 결정 | 근거 |
|---|---|---|
| NX-3 동적 경로 조각은 대괄호 폴더로 | 정적 export(`output: 'export'`)로 S3 에서 서빙하므로 동적 라우트 대신 `/posts/view?id=` 같은 쿼리 파라미터 라우팅을 쓴다(`app/` 에 대괄호 폴더 0) | [decision-10 프론트: Next static export + 쿼리 파라미터 라우팅](<../backlog/decisions/decision-10 - 프론트-Next-static-export-Tailwind-shadcn-쿼리-파라미터-라우팅.md>) |
| TL-1 `getByTestId` 는 마지막 | 화면 요소의 `data-testid` 이름을 문서로 정해 E2E 의 기준점으로 쓴다 — 화면(vitest) 테스트도 같은 이름을 쓰는데, 이쪽을 정한 문서는 없다 | [프론트엔드 화면 — E2E용 data-testid](frontend.md) |
| PW-3 테스트마다 격리 | E2E 는 가입→글쓰기→…→삭제 한 흐름을 직렬 시나리오(`mode: "serial"`, `workers: 1`)로 돌며 앞 테스트가 만든 글·세션을 이어 쓴다 | [테스트 경계 지도 — B9](test-boundaries.md), [smoke.spec.ts](../frontend/e2e/smoke.spec.ts) |

결정 문서 없이 지금 코드가 관례와 다른 곳 — 눈에 띈 예만 적고, 전수와 수는 격차 측정 TASK-90 이 잰다: ES-2(`@next/next/no-img-element` 를 끄는 줄 2 곳에 `--` 이유가 없다 — 정적 export 라 이미지 최적화를 끈 것(`images.unoptimized`)과 이어진다), TL-1(`getByTestId` 를 많이 쓴다 — 위 부딪힘 행), TL-2(`fireEvent` 를 쓰는 테스트 파일이 있다), VT-3(`restoreMocks` 같은 설정이 없어 되돌리기는 파일마다 손으로 한다), RE-5(순번 `key` 가 있다).

## 인프라

대상: Terraform 루트 모듈 셋(`infra/bootstrap`·`infra/main`·`infra/platform`)과 그 자식 모듈 9 개(`*.tf` 54·`*.tftest.hcl` 12·`envs/*.hcl`·`*.tfvars`), Kubernetes 매니페스트(`deploy/k8s` 의 Kustomize `base`·`profiles/core`, YAML 7), Compose 파일 4 개(`docker-compose.yml`·`deploy/docker-compose.prod.yml`·`deploy/sonar/compose.yaml`·`frontend/e2e/docker-compose.e2e.yml`), 컨테이너 빌드 파일 2 개(`backend/Dockerfile`·`deploy/sonar/scanner/Containerfile`), GitHub Actions 워크플로 4 개(`.github/workflows`). 기술 목록은 추적 파일 경로를 하나씩 소절이나 '제외'로 나눠 뽑는다(conventions_test 의 `infra_files`·`infra_classify` — 모르는 YAML 이 생기면 검사가 실패한다). Dockerfile·GitHub Actions 는 카드가 적은 셋(Terraform·Kubernetes·Compose) 밖이지만 저장소에 있는 설정 파일이라 유저 결정(2026-12-28)으로 넣었다. 셸 스크립트(`deploy/*.sh`·`scripts/*.sh`)는 셸·Make 절이 다룬다.

소절 없이 두는 것(제외): Infracost 설정(`infracost*.yml` — 비용 측정 도구 설정, [비용 테스트](../scripts/test/cost_test.sh)가 본다), AWS 프로바이더의 리소스별 인자(쓰는 법은 프로바이더 문서의 몫이고 doc-5 의 여섯 갈래에 드는 공식 관례가 없다), Kustomize(따로 관례 문서가 없어 Kubernetes 소절이 매니페스트 쪽으로 다룬다). doc-5 가 인프라에 적은 것 가운데 규칙으로 두지 않은 것: Terraform Standard Module Structure("별도 저장소로 배포하는 재사용 모듈" 용이라 이 저장소의 로컬 모듈에는 맞지 않는다 — 모듈마다 README 도 그쪽 이야기), TFLint(Style Guide 가 '많은 조직이 쓰는 서드파티 린터' 로 이름만 든다 — 도입 제안은 격차 측정 TASK-91 몫), Kubernetes 이름의 DNS 규칙(관례가 아니라 API 가 강제하는 형식 — 어기면 kubeconform·API 서버가 거절한다), 리소스 요청·제한(공식 문서는 동작만 설명하고 '두라' 는 권고가 없다 — 저장소는 [k8s 테스트](../scripts/test/k8s_test.sh)가 모든 컨테이너에 requests/limits 를 강제한다), Compose `docker compose config`(관례가 아니라 파일을 풀어 보는 명령 — [배포 테스트](../scripts/test/deploy_test.sh)가 운영 파일에 돌린다).

Terraform 은 웹 최신판(v1.17.x) 주소를 링크했고 저장소 CLI 판(1.16.0)의 `/terraform/language/v1.16.x/style` 도 같은 절(출력 `type` 포함)인 것을 확인했다. Kubernetes 는 판마다 다른 호스트(`v1-36.docs.kubernetes.io`)라 이 문서의 허용 주소(`kubernetes.io/docs/`)인 웹 최신판(v1.38)을 링크했고, k3s 판(v1.36)의 같은 페이지에도 같은 앵커·`:latest` 경고가 있는 것을 독립 리뷰가 확인했다. Docker·GitHub 문서는 판 표시가 없다. 검사 칸의 `terraform fmt`·`terraform validate`·`terraform test` 는 [`scripts/test.sh`](../scripts/test.sh)가(terraform 이 없으면 경고 후 건너뜀), kubeconform 은 [`scripts/k8s-validate.sh`](../scripts/k8s-validate.sh)가, actionlint 는 배포·비용 테스트가 ci.yml·deploy.yml·cost.yml 에 돌린다.

### Terraform

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| TF-1 | 포맷 | 들여쓰기는 단계마다 두 칸, 같은 단계에 한 줄 값 인자가 이어지면 `=` 를 맞춘다. 블록 안에서는 인자를 위에, 중첩 블록을 아래에 두고 그 사이를 빈 줄 하나로 나누며, 메타 인자(`count`·`for_each`)는 맨 앞, 메타 인자 블록(`lifecycle`)은 맨 뒤 — `terraform fmt` 가 그 일부를 맞춘다 | [Style Guide — Code formatting](https://developer.hashicorp.com/terraform/language/style#code-formatting) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | `terraform fmt -check -recursive infra` |
| TF-2 | 이름 | 리소스 이름은 밑줄로 잇는 설명적인 명사로 짓고, 주소에 이미 있는 리소스 종류를 이름에 넣지 않으며, 종류와 이름을 큰따옴표로 감싼다 — 변수·출력 이름도 같은 꼴 | [Style Guide — Resource naming](https://developer.hashicorp.com/terraform/language/style#resource-naming), [Outputs](https://developer.hashicorp.com/terraform/language/style#outputs) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | grep |
| TF-3 | 구조 | 파일은 `backend.tf`(백엔드)·`main.tf`(리소스·데이터 소스)·`outputs.tf`(출력, 알파벳 순)·`providers.tf`·`terraform.tf`(`required_version`·`required_providers` 를 담은 `terraform` 블록 하나)·`variables.tf`(변수, 알파벳 순)·`locals.tf` 로 나눈다 — 커지면 `network.tf` 처럼 논리 묶음 파일로 더 나눈다 | [Style Guide — File names](https://developer.hashicorp.com/terraform/language/style#file-names) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | `git ls-files` |
| TF-4 | 관용구 | 변수마다 `type` 과 `description` 을 주고, 선택 변수는 알맞은 `default` 를, 비밀번호·개인 키 같은 민감한 변수는 `sensitive = true` 를 준다(그래도 상태 파일에는 평문으로 남는다) | [Style Guide — Variables](https://developer.hashicorp.com/terraform/language/style#variables) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | grep |
| TF-5 | 관용구 | 출력마다 `type`(출력 `type` 인자는 Terraform 1.15 부터)과 `description` 을 주고, 민감한 값은 `sensitive` 를 단다 | [Style Guide — Outputs](https://developer.hashicorp.com/terraform/language/style#outputs) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | grep |
| TF-6 | 관용구 | 프로바이더 판은 `required_providers` 의 판 제약으로, Terraform 판은 `terraform` 블록의 `required_version` 최소 판으로 고정한다 — 레지스트리 모듈은 `version` 으로 | [Style Guide — Version pinning](https://developer.hashicorp.com/terraform/language/style#version-pinning) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | grep |
| TF-7 | 구조 | 로컬 자식 모듈은 `./modules/<모듈 이름>` 에 둔다 | [Style Guide — Local modules](https://developer.hashicorp.com/terraform/language/style#local-modules) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | `git ls-files` |
| TF-8 | 포맷 | 주석은 한 줄·여러 줄 모두 `#` 로 쓴다 — `//`·`/* */` 는 관용이 아니다. 주석은 복잡함을 풀어야 할 때만 | [Style Guide — Comments](https://developer.hashicorp.com/terraform/language/style#comments) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | grep |
| TF-9 | 구조 | 상태 파일(`terraform.tfstate*`)·`.terraform.tfstate.lock.info`·`.terraform/`·`-out` 계획 파일·민감한 `.tfvars` 는 커밋하지 않고, 코드·`.terraform.lock.hcl`·`.gitignore`·README 는 커밋한다 | [Style Guide — .gitignore](https://developer.hashicorp.com/terraform/language/style#gitignore) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | `git ls-files` |
| TF-10 | 오류 처리 | `terraform validate` 로 구문·내부 일관성을 자주 자동으로 본다(편집기 저장 뒤·커밋 전 훅·CI) | [Style Guide — Code validation](https://developer.hashicorp.com/terraform/language/style#code-validation) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | `terraform validate` |
| TF-11 | 테스트 모양 | 모듈마다 `terraform test`(`*.tftest.hcl` 의 `run` 블록과 `assert`)로 테스트를 쓰고, 앱 테스트처럼 병합 전 검사·CI 에서 돌린다 | [Style Guide — Integration and unit testing](https://developer.hashicorp.com/terraform/language/style#integration-and-unit-testing), [Tests — Run blocks](https://developer.hashicorp.com/terraform/language/tests#run-blocks) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | `terraform test` |
| TF-12 | 관용구 | 거의 같은 리소스 여럿은 `count` 로, 정수에서 끌어낼 수 없는 서로 다른 값이 필요하면 `for_each`(맵·집합)로 만든다 | [Style Guide — Dynamic resource count](https://developer.hashicorp.com/terraform/language/style#dynamic-resource-count) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | 사람 판단 |
| TF-13 | 구조 | 리소스 순서는 읽기 좋게 — 데이터 소스는 그것을 참조하는 리소스 곁, 그보다 앞에 둔다(코드가 '스스로 쌓아 올라가게') | [Style Guide — Resource order](https://developer.hashicorp.com/terraform/language/style#resource-order) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | 사람 판단 |
| TF-14 | 관용구 | `locals` 는 아껴 쓰고, 여러 파일에서 쓰면 `locals.tf` 에, 한 파일에서만 쓰면 그 파일 맨 위에 둔다 | [Style Guide — Local values](https://developer.hashicorp.com/terraform/language/style#local-values) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | 사람 판단 |
| TF-15 | 포맷 | 프로바이더 별칭(`alias`)은 그 `provider` 블록의 첫 인자로 적는다 | [Style Guide — Provider aliasing](https://developer.hashicorp.com/terraform/language/style#provider-aliasing) | 공식 | 2026-12-28 · Terraform 웹 문서 v1.17.x(저장소 CLI 1.16.0, `required_version >= 1.10`) | grep |

### Kubernetes

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| K8-1 | 관용구 | 리소스는 그 종류의 최신 안정 API 판(`apiVersion`)으로 적는다 — 옛 API 는 폐기되고 결국 동작하지 않는다 | [Configuration Good Practices — Use the latest stable API version](https://kubernetes.io/docs/concepts/configuration/overview/#use-the-latest-stable-api-version) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | kubeconform(리포에 고정한 스키마에 있는 판만 통과 — '최신 안정' 인지는 사람 판단, `kubectl api-resources`) |
| K8-2 | 구조 | 설정은 JSON 이 아니라 YAML 로 쓰고 버전 관리에 둔다 | [Write configs in YAML not JSON](https://kubernetes.io/docs/concepts/configuration/overview/#write-configs-in-yaml-not-json), [Store configuration in version control](https://kubernetes.io/docs/concepts/configuration/overview/#store-configuration-in-version-control) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | `git ls-files` |
| K8-3 | 관용구 | Kubernetes 가 이미 정하는 기본값은 다시 적지 않아 매니페스트를 작게 둔다 | [Keep configuration simple and minimal](https://kubernetes.io/docs/concepts/configuration/overview/#keep-configuration-simple-and-minimal) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | 사람 판단 |
| K8-4 | 구조 | 한 앱에 속하는 객체(Deployment·Service·ConfigMap 등)는 한 매니페스트 파일에 모은다 | [Group related objects together](https://kubernetes.io/docs/concepts/configuration/overview/#group-related-objects-together) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | 사람 판단 |
| K8-5 | 이름 | 공통 레이블 `app.kubernetes.io/name`·`instance`·`version`·`component`·`part-of`·`managed-by` 를 모든 리소스 객체에 단다 | [Use common Kubernetes labels](https://kubernetes.io/docs/concepts/configuration/overview/#use-common-kubernetes-labels), [Recommended Labels](https://kubernetes.io/docs/concepts/overview/working-with-objects/common-labels/#labels) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | grep |
| K8-6 | 관용구 | 객체가 왜 있는지·무엇을 하는지를 `kubernetes.io/description` 주석(annotation)으로도 적는다 — YAML 주석과 달리 API 에 들어가 배포 뒤에도 보인다 | [Add helpful annotations](https://kubernetes.io/docs/concepts/configuration/overview/#add-helpful-annotations) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | grep |
| K8-7 | 관용구 | DB 마이그레이션처럼 한 번 돌고 끝나는 일은 Job 으로, 늘 떠 있어야 하는 앱은 Deployment 로 돌린다 | [Use Jobs for tasks that should finish](https://kubernetes.io/docs/concepts/configuration/overview/#use-jobs-for-tasks-that-should-finish), [Use Deployments for apps that should always be running](https://kubernetes.io/docs/concepts/configuration/overview/#use-deployments-for-apps-that-should-always-be-running) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | 사람 판단 |
| K8-8 | 관용구 | 운영 배포에서는 이미지 `:latest` 태그를 피하고 의미 있는 태그(`v1.42.0`)나 다이제스트로 적는다 — 어떤 판이 도는지 알기 어렵고 되돌리기 힘들다 | [Images — Updating images](https://kubernetes.io/docs/concepts/containers/images/#updating-images) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | grep |
| K8-9 | 관용구 | 디버깅·네트워크 플러그인이 아니면 `hostPort`·`hostNetwork` 를 쓰지 않는다 — 파드를 특정 노드에 묶어 스케줄·확장이 어렵다(로컬 접근은 `kubectl port-forward`) | [Avoid hostPort and hostNetwork unless absolutely necessary](https://kubernetes.io/docs/concepts/configuration/overview/#avoid-hostport-and-hostnetwork-unless-absolutely-necessary) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | grep |
| K8-10 | 구조 | 워크로드가 기대는 Service 는 그 워크로드(Deployment·StatefulSet)보다 먼저 만든다 — 파드는 이미 있는 Service 의 환경 변수만 받는다 | [Create Services before workloads that use them](https://kubernetes.io/docs/concepts/configuration/overview/#create-services-before-workloads-that-use-them) | 공식 | 2026-12-28 · Kubernetes 웹 문서 v1.38(저장소 k3s v1.36.4·kubectl 1.37.1) | 사람 판단 |

### Compose

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| CO-1 | 이름 | Compose 파일 이름은 `compose.yaml`(권장)이나 `compose.yml` — `docker-compose.yaml`·`docker-compose.yml` 은 옛 판과의 호환으로만 받는다 | [Compose application model — The Compose file](https://docs.docker.com/compose/intro/compose-application-model/#the-compose-file) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서·Compose Specification(운영 EC2 는 `docker compose`, 개발 VM 은 podman compose 의 Docker Compose v5.6.1 공급자) | `git ls-files` |
| CO-2 | 구조 | 최상위 `version` 은 쓰지 않는다 — 정보일 뿐이고 Compose 는 늘 최신 스키마로 검증하며, 적으면 폐기 경고가 난다 | [Version and name — Version top-level element (obsolete)](https://docs.docker.com/reference/compose-file/version-and-name/#version-top-level-element-obsolete) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서·Compose Specification(운영 EC2 는 `docker compose`, 개발 VM 은 podman compose 의 Docker Compose v5.6.1 공급자) | grep |
| CO-3 | 관용구 | Compose 는 의존 서비스가 '떠 있는지' 만 기다린다 — 준비를 기다려야 하면 의존 서비스에 `healthcheck` 를 두고 `depends_on` 의 `condition: service_healthy` 로 건다 | [Control startup order — Control startup](https://docs.docker.com/compose/how-tos/startup-order/#control-startup) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서·Compose Specification(운영 EC2 는 `docker compose`, 개발 VM 은 podman compose 의 Docker Compose v5.6.1 공급자) | grep |
| CO-4 | 구조 | 운영에서 바뀌는 설정(코드 바인드 볼륨 빼기·호스트 포트·환경 변수·재시작 정책 등)은 바뀌는 것만 담은 운영용 Compose 파일을 따로 두고 기본 파일 위에 겹치는 것(`-f compose.yaml -f compose.production.yaml`)을 고려한다 | [Use Compose in production — Modify your Compose file for production](https://docs.docker.com/compose/how-tos/production/#modify-your-compose-file-for-production) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서·Compose Specification(운영 EC2 는 `docker compose`, 개발 VM 은 podman compose 의 Docker Compose v5.6.1 공급자) | 사람 판단 |
| CO-5 | 관용구 | 민감한 값을 환경 변수에 넣는 데 조심하고, 비밀은 Compose `secrets` 를 고려한다 | [Environment variables best practices — Handle sensitive information securely](https://docs.docker.com/compose/how-tos/environment-variables/best-practices/#handle-sensitive-information-securely) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서·Compose Specification(운영 EC2 는 `docker compose`, 개발 VM 은 podman compose 의 Docker Compose v5.6.1 공급자) | 사람 판단 |

### Dockerfile

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| DF-1 | 구조 | 빌드와 실행 이미지를 다단계 빌드(`FROM … AS build` → 최종 스테이지)로 나눠 최종 이미지에는 실행에 필요한 파일만 남긴다 | [Building best practices — Use multi-stage builds](https://docs.docker.com/build/building/best-practices/#use-multi-stage-builds) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서(`backend/Dockerfile` 은 `# syntax=docker/dockerfile:1`, Containerfile 은 syntax 줄 없음) | grep |
| DF-2 | 구조 | 빌드에 상관없는 파일은 `.dockerignore` 로 빌드 컨텍스트에서 뺀다 | [Exclude with .dockerignore](https://docs.docker.com/build/building/best-practices/#exclude-with-dockerignore) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서(`backend/Dockerfile` 은 `# syntax=docker/dockerfile:1`, Containerfile 은 syntax 줄 없음) | `git ls-files` |
| DF-3 | 관용구 | 기반 이미지 태그는 바뀔 수 있다 — 같은 이미지를 보장하려면 `FROM 이미지:태그@sha256:…` 처럼 다이제스트로 고정한다(고정하면 보안 갱신은 스스로 올려야 한다) | [Pin base image versions](https://docs.docker.com/build/building/best-practices/#pin-base-image-versions) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서(`backend/Dockerfile` 은 `# syntax=docker/dockerfile:1`, Containerfile 은 syntax 줄 없음) | grep |
| DF-4 | 관용구 | 권한이 필요 없는 서비스는 `USER` 로 root 아닌 사용자로 바꾸고, UID·GID 가 중요하면 명시한다 | [Dockerfile instructions — USER](https://docs.docker.com/build/building/best-practices/#user) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서(`backend/Dockerfile` 은 `# syntax=docker/dockerfile:1`, Containerfile 은 syntax 줄 없음) | grep |
| DF-5 | 관용구 | 파일 복사는 대개 `COPY` 로 한다 — `ADD` 는 원격 URL 받기·tar 풀기가 필요할 때만 | [Dockerfile instructions — ADD or COPY](https://docs.docker.com/build/building/best-practices/#add-or-copy) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서(`backend/Dockerfile` 은 `# syntax=docker/dockerfile:1`, Containerfile 은 syntax 줄 없음) | grep |
| DF-6 | 관용구 | 서비스 이미지의 `CMD` 는 거의 늘 exec 꼴 `["실행 파일", "인자"]` 로 쓴다 — 이미지의 주 명령을 `ENTRYPOINT` 로 두면 `CMD` 는 그 기본 인자가 된다 | [Dockerfile instructions — CMD](https://docs.docker.com/build/building/best-practices/#cmd) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서(`backend/Dockerfile` 은 `# syntax=docker/dockerfile:1`, Containerfile 은 syntax 줄 없음) | grep |
| DF-7 | 포맷 | 여러 줄 인자(설치 패키지 목록 등)는 알파벳 순으로 줄을 맞추고 `\` 앞에 빈칸을 둔다 | [Sort multi-line arguments](https://docs.docker.com/build/building/best-practices/#sort-multi-line-arguments) | 공식 | 2026-12-28 · 판 표시 없는 Docker 웹 문서(`backend/Dockerfile` 은 `# syntax=docker/dockerfile:1`, Containerfile 은 syntax 줄 없음) | 사람 판단 |

### GitHub Actions

| ID | 갈래 | 규칙 | 출처 | 등급 | 확인 | 검사 |
|---|---|---|---|---|---|---|
| GA-1 | 관용구 | `GITHUB_TOKEN` 은 필요한 최소 권한만 받게 `permissions` 를 워크플로 맨 위나 잡에 적는다 — 기본 권한은 읽기로 두고 필요한 잡에서만 늘린다 | [Workflow syntax — permissions](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#permissions), [Secure use — Use secrets for sensitive information](https://docs.github.com/en/actions/reference/security/secure-use#use-secrets-for-sensitive-information) | 공식 | 2026-12-28 · 판 표시 없는 GitHub Docs(github.com) | grep |
| GA-2 | 관용구 | 남이 만든 액션은 의존 잠금 파일로 묶거나, 그럴 수 없으면 전체 길이 커밋 SHA 로 고정한다 — 태그로 고정하는 것은 만든 이를 믿을 때만 | [Secure use — Using third-party actions](https://docs.github.com/en/actions/reference/security/secure-use#using-third-party-actions) | 공식 | 2026-12-28 · 판 표시 없는 GitHub Docs(github.com) | grep |
| GA-3 | 오류 처리 | 인라인 스크립트(`run`)에 믿을 수 없는 입력(`${{ github.event… }}`)을 바로 넣지 않고 중간 환경 변수(`env:`)로 넘긴다 — 스크립트 주입을 막는다 | [Secure use — Use an intermediate environment variable](https://docs.github.com/en/actions/reference/security/secure-use#use-an-intermediate-environment-variable) | 공식 | 2026-12-28 · 판 표시 없는 GitHub Docs(github.com) | actionlint(`run` 안의 믿을 수 없는 `${{ }}` 를 잡는다 — sonar.yml 은 아직 대상이 아니다) |
| GA-4 | 관용구 | 클라우드 자원에는 오래가는 비밀 대신 OpenID Connect(OIDC)로 직접 인증한다 | [Secure use — Using OpenID Connect to access cloud resources](https://docs.github.com/en/actions/reference/security/secure-use#using-openid-connect-to-access-cloud-resources) | 공식 | 2026-12-28 · 판 표시 없는 GitHub Docs(github.com) | grep |
| GA-5 | 오류 처리 | `pull_request_target`·`workflow_run` 트리거에서 믿을 수 없는 PR 코드를 체크아웃해 돌리지 않는다 — 이 워크플로는 쓰기 권한·비밀을 가질 수 있다 | [Secure use — Mitigating the risks of untrusted code checkout](https://docs.github.com/en/actions/reference/security/secure-use#mitigating-the-risks-of-untrusted-code-checkout) | 공식 | 2026-12-28 · 판 표시 없는 GitHub Docs(github.com) | grep |

### 저장소 결정과 부딪히는 관례

| 관례 | 저장소 결정 | 근거 |
|---|---|---|
| GA-2 남의 액션은 전체 커밋 SHA 로 | 액션은 공식·검증된 배포자 것만 쓰고 메이저 판 태그(`@v7` 등)로 고정한다 — 공급망을 더 조이려면 커밋 SHA 고정과 Dependabot(github-actions)으로 함께 바꾼다(관례의 '믿는 만든 이면 태그' 갈래를 고른 것) | [README — GitHub Actions 설정](../README.md#github-actions-설정), [ci.yml 머리말](../.github/workflows/ci.yml) |

결정 문서 없이 지금 코드가 관례와 다른 곳 — 눈에 띈 예만 적고, 전수와 수는 격차 측정 TASK-91 이 잰다: TF-3(`terraform` 블록을 `terraform.tf` 가 아니라 `versions.tf` 에 둔다, 12 곳), TF-5(출력 99 개에 `type` 이 없다 — 출력 `type` 은 Terraform 1.15 부터라 `required_version = ">= 1.10"` 인 지금은 쓸 수 없다. 최소 판을 올릴지는 결정이 필요하고, 유지하기로 정하면 결정 문서를 남겨 위 표의 행으로 올린다), K8-6(`kubernetes.io/description` 주석 0), CO-1(Compose 파일 4 개 중 3 개가 `docker-compose.*` 이름), CO-4(`deploy/docker-compose.prod.yml` 은 겹치는 파일이 아니라 따로 서는 전체 파일 — `deploy/remote-deploy.sh` 가 `-f` 하나로 쓴다), DF-3(`backend/Dockerfile` 의 `eclipse-temurin` 기반 이미지는 태그만 — sonar 스캐너는 다이제스트로 고정).

격차가 없다고 본 것: TF-8(`//` 는 모두 URL 안, `/*` 는 문자열이나 `#` 주석 안 — 주석은 모두 `#`), TF-9(상태·계획 파일은 `.gitignore` 가 막고 `prod.tfvars` 에는 자리 표시 값뿐이다).
