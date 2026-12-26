---
title: docs/conventions
description: 이 저장소가 쓰는 기술의 코드 관례 — 영역(셸·Make·백엔드·프론트·인프라)·기술마다 이름·구조·관용구·오류 처리·테스트 모양·포맷 규칙을 공식·준공식 출처, 확인 날짜·버전, 검사 방법과 함께 모으고, 저장소 결정과 부딪히는 관례를 적는다
authors: [coralstay]
license: AGPL-3.0-only
status: draft
task: TASK-84
created_date: '2026-12-26'
updated_date: '2026-12-26'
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
| SH-6 함수 설명은 함수 바로 위 주석으로 | 머리는 source-header YAML 머리로, 긴 설명은 코드 줄 끝 `# ---- N` 표식과 짝지은 파일 끝 번호 노트(`# N 이름` / `#   설명:`)로 둔다 | [TASK-68 source-header 적용 AC #4](<../backlog/tasks/task-68 - source-header-적용-toy-project-react-next-spring-postgresql-terraform-aws.md>), [표식·노트 검사기](../scripts/test/source_header_check.py) |

결정 문서 없이 지금 코드가 관례와 다른 곳(규칙은 그대로 두고 격차 측정 TASK-88 이 재고 다룬다): SH-1(모든 스크립트가 `#!/usr/bin/env bash` — 맥의 `/bin/bash` 는 3.2 라 `mapfile` 같은 Bash 4 기능이 없다), SH-2(1000줄이 넘는 테스트 스크립트), SH-3(`_` 로 시작하는 라이브러리에 실행 권한), SH-4(하이픈 이름), SH-16(`local-env.sh`·`tf-outputs.sh` 출력을 `eval` 하는 구조), MK-3(내부 변수 대문자).
