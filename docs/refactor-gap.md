---
title: docs/refactor-gap
description: 관례 대비 격차 측정 — docs/conventions.md 규칙마다 지금 코드가 몇 곳에서 어긋나는지(다시 돌릴 수 있는 명령·표본), 그 격차를 한 PR 크기로 나눈 리팩토링 후보 단위(예상 파일 수·지킬 테스트·위험·우선순위), 도구 제안
authors: [coralstay]
license: AGPL-3.0-only
status: draft
task: TASK-88
created_date: '2026-12-26'
updated_date: '2026-12-26'
---
# 관례 대비 격차

[코드 관례](conventions.md)의 규칙마다 **지금 코드가 몇 곳에서 어긋나는지**를 재고, 고칠 일을 한 PR 크기로 나눈다. 리팩토링 자체는 여기서 하지 않는다 — 단위마다 유저 승인 뒤 따로 카드를 연다.

- **격차**: 규칙에 어긋나는 곳의 수(단위는 칸에 적는다). 어긋나는 곳이 없으면 `격차 없음`.
- **잰 방법**: 저장소 루트에서 다시 돌릴 수 있는 명령(백틱), 긴 명령은 아래 "잰 명령" 소절의 `명령 M-n`, 도구로 잴 수 없는 규칙은 `표본:` 과 읽은 파일 목록.
- **후보**: 격차를 다루는 리팩토링 후보 단위 ID. 격차가 없으면 `없음`.
- **단위 크기**: 한 단위는 PR 하나, 예상 파일 10개 이하(enclave 승인 창에서 코드를 볼 수 있는 크기). 큰 일은 `S8-1`·`S8-2` 처럼 나눈다.
- 형식은 `scripts/test/conventions_test.sh` 가 검사한다(행이 관례 규칙과 1:1 인지, 칸이 정해진 꼴인지, 후보 단위가 서로 맞는지, 도구 설정 파일이 추가되지 않았는지).

## 셸·Make

잰 날: 2026-12-26, 커밋 `3b4b6a2`(TASK-88 In Progress) 위. 대상: 추적 파일의 `*.sh` 44개와 루트 `Makefile`(193줄). ShellCheck 는 맥의 0.12.0 으로 쟀다(VM·CI 고정판은 0.11.0 — 0.12 에서만 나는 경고는 아래 도구 제안 참고). `shfmt` 는 맥에 있는 3.14.0 을 설정 파일 없이 임시로 돌렸다.

### 격차

| ID | 격차 | 잰 방법 | 후보 |
|---|---|---|---|
| SH-1 | 44 파일(모두 `#!/usr/bin/env bash` — 맥 `/bin/bash` 3.2 를 피하려는 것) | `git ls-files -z '*.sh' \| xargs -0 -n1 head -n1 \| sort \| uniq -c` | S3 |
| SH-2 | 28 파일(100줄 넘음, 가장 긴 것 `scripts/test/vm_test.sh` 1847줄 · 테스트 아닌 것 `scripts/_vm.sh` 807줄) | `git ls-files -z '*.sh' \| xargs -0 wc -l \| awk '$2!="total" && $1>100' \| wc -l` | S3 |
| SH-3 | 3 파일(라이브러리 `_hosts.sh`·`_k8s.sh`·`_lib.sh` 에 실행 권한) | `git ls-files -s 'scripts/_*.sh' \| grep -c '^100755'` | S2 |
| SH-4 | 18 파일(하이픈 이름, 예: `scripts/dev-stack.sh`) | `git ls-files '*.sh' \| grep -c '/[^/]*-[^/]*$'` | S3 |
| SH-5 | 격차 없음(44 파일 모두 source-header `description` 머리가 있다 — `[왜][동작][확인][한계]` 절 검사(Q001)는 TASK-78 몫) | `git ls-files -z '*.sh' \| xargs -0 grep -L '^# description:' \| wc -l` | 없음 |
| SH-6 | 443 함수(여러 줄 함수인데 바로 위 주석도 `# ---- N` 표식도 없다, 28 파일 · 전체 함수 794개) | 명령 M-1 | S4 |
| SH-7 | 20 파일(첫 함수와 마지막 함수 사이에 실행 코드가 끼어 있다 — 어림 검사) | 명령 M-2 | S9-1, S9-2 |
| SH-8 | 36 파일(함수가 있는데 `main "$@"` 가 없다 — `main` 을 쓰는 파일 0개) | `git ls-files -z '*.sh' \| xargs -0 grep -lE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*\(\)' \| xargs grep -LE '^main "\$@"' \| wc -l` | S4, S9-1, S9-2 |
| SH-9 | 격차 없음(잰 값 2 는 `deploy_test.sh` 히어독 안 파이썬 메서드 `self.end_headers`·`s.serve_forever`) | 명령 M-3 | 없음 |
| SH-10 | 39 파일(맨 위 대문자 상수가 있는데 `readonly` 가 하나도 없다) | `git ls-files -z '*.sh' \| xargs -0 grep -lE '^[A-Z][A-Z0-9_]*=' \| xargs grep -L '^readonly ' \| wc -l` | S4, S9-1, S9-2 |
| SH-11 | 격차 없음(SC2155 0건) | `git ls-files -z '*.sh' \| xargs -0 shellcheck -x -f gcc -i SC2155 \| grep -c SC2155` | 없음 |
| SH-12 | 10 곳(`# shellcheck disable=SC2086` 로 따옴표 없는 펼침을 일부러 쓴다 — 빈칸으로 이은 목록을 쪼개려고) | `git ls-files -z '*.sh' \| xargs -0 grep -o 'disable=[A-Z0-9,]*SC2086' \| wc -l` | S6 |
| SH-13 | 격차 없음(SC2006 0건 — 백틱은 문자열·주석 안 마크다운뿐) | `git ls-files -z '*.sh' \| xargs -0 shellcheck -x -f gcc -i SC2006 \| grep -c SC2006` | 없음 |
| SH-14 | 806 줄(40 파일이 `[ … ]` 를 쓴다 · `[[ … ]]` 는 26 줄) | 명령 M-4 | S8-1, S8-2, S8-3, S8-4, S8-5, S8-6 |
| SH-15 | 8 곳(빈칸으로 이은 문자열을 `for x in $VAR` 로 쪼갠다, 6 파일: `PASS_VARS`·`SHARE_OVERLAYS`·`VM_OVERLAY_DIRS` 등) | `git ls-files -z '*.sh' \| xargs -0 grep -nE 'for +[a-z_]+ +in +\$\{?[A-Za-z_]+\}? *(;\|$)' \| wc -l` | S6 |
| SH-16 | 5 곳(`Makefile` 의 `LOCAL_ENV`·`DEV_HOST_ENV` 가 스크립트 출력을 `eval` — 2, 테스트 안 `eval` — 3) | 명령 M-5 | S4 |
| SH-17 | 5 파일(make test 의 shellcheck 가 돌지 않는다: `deploy/rocky/*.sh` 2 · `scripts/ci/*.sh` 1 · `infra/platform/modules/k3s_node/files/*.sh` 2 — `deploy_test.sh` 의 glob 이 `scripts/*.sh deploy/*.sh scripts/test/*.sh` 뿐) | `git ls-files '*.sh' \| grep -vcE '^(scripts\|deploy\|scripts/test)/[^/]+\.sh$'` | S1 |
| SH-18 | 격차 없음(저장소 전체에서 끄는 `.shellcheckrc`·`-e` 옵션 0, 지시문 28 개는 모두 줄 위 지시문) | `git ls-files '.shellcheckrc' '*/.shellcheckrc' \| wc -l; grep -rnE 'shellcheck [^#]*(-e \|--exclude)' scripts .github Makefile \| wc -l` | 없음 |
| SH-19 | 격차 없음(표본에서 오류는 모두 `die`·`>&2` · 테스트의 `FAIL` 줄은 검사 보고라 표준 출력이 맞다 · 오류 낱말을 찍는데 `>&2` 가 없는 줄 3 개는 `sonar_test.sh` 가짜 서버의 JSON 응답 2 개와 `tools_test.sh` 검사 실패 이유 1 개 — 검사 보고) | 표본: `scripts/k8s.sh`, `scripts/cost-guard.sh`, `deploy/rocky/install.sh`, `scripts/_vm.sh`, `scripts/test/repo_test.sh` | 없음 |
| SH-20 | 격차 없음(표본에서 명령 치환은 `\|\| die` 로 확인 · `PIPESTATUS` 는 2 파일에서 바로 옮긴다) | 표본: `scripts/k8s.sh`, `scripts/cost-guard.sh`, `deploy/rocky/install.sh`, `scripts/_vm.sh`, `scripts/test/repo_test.sh` | 없음 |
| SH-21 | 격차 없음(`set -e` 를 켠 25 파일 중 표본 3 개에서 조건·`\|\|` 안 실패를 직접 확인한다 — 테스트 파일은 `set -uo pipefail` 로 `-e` 를 쓰지 않는다) | 표본: `scripts/k8s.sh`, `scripts/cost-guard.sh`, `deploy/rocky/install.sh` | 없음 |
| SH-22 | 1 곳(`scripts/k8s.sh:148` — ShellCheck 0.12 에서만 잡힌다) | `git ls-files -z '*.sh' \| xargs -0 shellcheck -x -f gcc -i SC2337 \| grep -c SC2337` | S1 |
| SH-23 | 32 줄(탭 들여쓰기 11 줄 1 파일 · 홀수 칸 들여쓰기 21 줄 5 파일 — `shfmt -i 2` 로 보면 41 파일에 차이가 있지만 대부분 들여쓰기 밖 모양) | 명령 M-6 | S5 |
| SH-24 | 3527 줄(80 자 넘음, 44 파일 모두 · 그중 주석 920 줄) | 명령 M-7 | S3 |
| MK-1 | 격차 없음(타깃 48 개 모두 `.PHONY`, `.PHONY` 에만 있는 이름도 0) | 명령 M-8 | 없음 |
| MK-2 | 격차 없음(기본 목표가 첫 타깃 `help` — 타깃 목록을 보여 주는 뜻한 대로) | `make -qp 2>/dev/null \| grep '^.DEFAULT_GOAL'` | 없음 |
| MK-3 | 3 변수(명령 줄에서 덮어쓰지 않는 내부 변수가 대문자: `LOCAL_ENV`·`DEV_HOST_ENV`·`TF_OUTPUTS`) | `grep -cE '^[A-Z_]+ *:?= ' Makefile` | S7 |
| MK-4 | 격차 없음(`?=` 는 사용자가 덮어쓰는 값 6 개, `=` 는 레시피에서 펼칠 조각 2 개, `:=` 는 상수 1 개) | 표본: `Makefile` | 없음 |
| MK-5 | 격차 없음(`cd` 를 쓰는 레시피 줄 6 개 모두 같은 줄(또는 `\` 로 이은 한 논리 줄)에서 `&&` 로 잇는다) | `grep -nE '^[[:blank:]][^@]*(^\|[^a-z])cd ' Makefile` | 없음 |
| MK-6 | 격차 없음(파일을 만드는 규칙이 없다 — 모든 타깃이 `.PHONY`) | 명령 M-8 | 없음 |

### 잰 명령

저장소 루트에서 `bash` 로 돈다(맥 zsh 는 `$F` 를 낱말로 쪼개지 않으니 `bash -c` 나 스크립트로 돌린다).

#### M-1

```bash
python3 - $(git ls-files '*.sh') <<'PY'
import re, sys
bad = tot = 0
for f in sys.argv[1:]:
    ls = open(f, encoding="utf-8").read().split("# ======== 노트")[0].splitlines()
    for i, l in enumerate(ls):
        if re.match(r"\s*[A-Za-z_]\w*\s*\(\)\s*\{", l):
            tot += 1
            if re.search(r"\{.*\}\s*(#.*)?$", l):
                continue  # 한 줄 함수는 뻔하고 짧은 함수로 본다
            if not (i and ls[i - 1].strip().startswith("#")) and "# ----" not in l:
                bad += 1
print(bad, "of", tot)
PY
```

#### M-2

```bash
python3 - $(git ls-files '*.sh') <<'PY'
import re, sys
hits = []
for f in sys.argv[1:]:
    ls = open(f, encoding="utf-8").read().split("# ======== 노트")[0].splitlines()
    depth, kinds = 0, []
    for l in ls:
        s = l.strip()
        if depth == 0:
            if re.match(r"[A-Za-z_]\w*\s*\(\)\s*\{", l):
                kinds.append("F")
                if not re.search(r"\}\s*(#.*)?$", s) or s.endswith("{"):
                    depth = 1
                continue
            if not s or s.startswith("#") or re.match(r"[A-Za-z_]\w*=", s) or s.startswith(
                    ("set ", "source ", ". ", "readonly", "export", "trap", "cd ", "mapfile", "shopt")):
                continue
            kinds.append("C")
        elif l.startswith("}"):
            depth = 0
    if re.search(r"F+C+F", "".join(kinds)):
        hits.append(f)
print(len(hits)); print(" ".join(hits))
PY
```

#### M-3

```bash
python3 - $(git ls-files '*.sh') <<'PY'
import re, sys
for f in sys.argv[1:]:
    for i, l in enumerate(open(f, encoding="utf-8"), 1):
        m = re.match(r"\s*(?:function\s+)?([A-Za-z_][\w:.-]*)\s*\(\)", l)
        if m and not re.fullmatch(r"[a-z_][a-z0-9_]*", m.group(1)):
            print(f"{f}:{i}:{m.group(1)}")
PY
```

#### M-4

```bash
bash -c 'git ls-files -z "*.sh" | xargs -0 grep -nE "(^|[;&|({!]|then|do|[[:space:]])\[ " \
  | grep -vE "^[^:]+:[0-9]+:[[:space:]]*#" | wc -l'
```

#### M-5

```bash
bash -c 'git ls-files -z "*.sh" | xargs -0 grep -nwE eval | grep -vE "^[^:]+:[0-9]+:[[:space:]]*#"; grep -nw eval Makefile'
```

#### M-6

```bash
python3 - $(git ls-files '*.sh') <<'PY'
import re, sys
tab = odd = 0
for f in sys.argv[1:]:
    for l in open(f, encoding="utf-8"):
        tab += l.startswith("\t")
        m = re.match(r"( +)\S", l)
        odd += bool(m and len(m.group(1)) % 2)
print("tab", tab, "odd", odd)
PY
```

#### M-7

```bash
python3 - $(git ls-files '*.sh') <<'PY'
import sys
lines = [l for f in sys.argv[1:] for l in open(f, encoding="utf-8").read().splitlines()]
print(sum(len(l) > 80 for l in lines), "comment", sum(len(l) > 80 and l.lstrip().startswith("#") for l in lines))
PY
```

#### M-8

```bash
python3 - <<'PY'
import re
t = open("Makefile").read()
phony = set(re.search(r"^\.PHONY:(.*?)(?<!\\)\n", t, re.S | re.M).group(1).replace("\\\n", " ").split())
targets = [m.group(1) for m in re.finditer(r"^([A-Za-z0-9_.-]+):(?!=)", t, re.M) if not m.group(1).startswith(".")]
print(len(targets), [x for x in targets if x not in phony], [x for x in phony if x not in targets])
PY
```

### 리팩토링 후보 단위

우선순위 1 = 먼저(값이 크고 위험이 낮거나, 뒤 단위의 범위를 정한다), 3 = 나중(크고 기계적이거나 결정을 기다린다). 결정 단위(S3·S4)는 코드를 바꾸지 않고 저장소 결정을 남겨 관례 문서의 "저장소 결정과 부딪히는 관례"에 올린다 — 결정이 관례를 따르기로 하면 그때 리팩토링 단위를 새로 연다.

| 단위 | 하는 일 | 규칙 | 예상 파일 수 | 지킬 테스트 | 위험 | 우선순위 |
|---|---|---|---|---|---|---|
| S1 | make test 의 shellcheck 를 추적 `*.sh` 전부로 넓히고(`git ls-files` 로), 0.12 에서 잡힌 `k8s.sh:148` SC2337 을 `<<<` 로 고친다 | SH-17, SH-22 | 2 | `scripts/test/deploy_test.sh`, `scripts/test/k8s_test.sh` | 낮음 | 1 |
| S2 | 라이브러리 `_hosts.sh`·`_k8s.sh`·`_lib.sh` 의 실행 권한을 뺀다(모두 `source` 로만 읽는다) | SH-3 | 3 | `scripts/test/repo_test.sh`, `scripts/test/k8s_test.sh` | 낮음 | 1 |
| S3 | 결정: 파일 모양 — `env bash`(맥 Bash 3.2), 100줄 상한(테스트·라이브러리), 하이픈 파일 이름(Makefile·문서·CI 가 부르는 이름), 줄 길이(한국어 주석) 중 무엇을 관례대로 고치고 무엇을 저장소 결정으로 남길지 | SH-1, SH-2, SH-4, SH-24 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 1 |
| S4 | 결정: 구조 예외 — 함수 설명을 어디까지 요구할지(표식·노트 결정과 함께), `main`·`readonly` 를 실행 스크립트에만 둘지, `LOCAL_ENV` 의 `eval` 을 남길지 | SH-6, SH-8, SH-10, SH-16 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 1 |
| S5 | 탭·홀수 칸 들여쓰기를 빈칸 2칸으로 맞춘다(`<<-` 히어독 본문은 그대로) | SH-23 | 6 | `scripts/test/source_header_test.sh`, `scripts/test/deploy_test.sh` | 낮음 | 2 |
| S6 | 빈칸으로 이은 목록(`PASS_VARS`·`SHARE_OVERLAYS` 등)을 배열로 바꾸고 SC2086 지시문을 걷는다 — ssh 로 넘기는 명령 문자열은 `vm_q` 로 따옴표 친다 | SH-12, SH-15 | 7 | `scripts/test/vm_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/platform_test.sh` | 중간 | 2 |
| S7 | `Makefile` 내부 변수 `LOCAL_ENV`·`DEV_HOST_ENV`·`TF_OUTPUTS` 를 소문자로 바꾼다(S4 의 `eval` 결정 뒤) | MK-3 | 2 | `scripts/test/k8s_test.sh`, `scripts/test/repo_test.sh` | 낮음 | 3 |
| S8-1 | `[ … ]` → `[[ … ]]`: `deploy/`·`infra/`·`scripts/ci/` (6 파일, 42 줄) | SH-14 | 6 | `scripts/test/platform_test.sh`, `scripts/test/vm_test.sh` | 중간 | 3 |
| S8-2 | `[ … ]` → `[[ … ]]`: 라이브러리 `scripts/_*.sh` (6 파일, 120 줄) | SH-14 | 6 | `scripts/test/vm_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/sonar_test.sh` | 중간 | 3 |
| S8-3 | `[ … ]` → `[[ … ]]`: `scripts/[a-k]*.sh` (10 파일, 83 줄) | SH-14 | 10 | `scripts/test/deploy_test.sh`, `scripts/test/cost_test.sh`, `scripts/test/k8s_test.sh` | 중간 | 3 |
| S8-4 | `[ … ]` → `[[ … ]]`: `scripts/[l-z]*.sh` (6 파일, 57 줄) | SH-14 | 6 | `scripts/test/deploy_test.sh`, `scripts/test/sonar_test.sh`, `scripts/test/test_layers_test.sh` | 중간 | 3 |
| S8-5 | `[ … ]` → `[[ … ]]`: `scripts/test/` 앞 6 파일(이름순) | SH-14 | 6 | `scripts/test/repo_test.sh` | 중간 | 3 |
| S8-6 | `[ … ]` → `[[ … ]]`: `scripts/test/` 뒤 6 파일(이름순) | SH-14 | 6 | `scripts/test/repo_test.sh` | 중간 | 3 |
| S9-1 | 실행 스크립트(라이브러리·테스트 밖, 함수가 있는 18 파일) 앞 9 파일: 함수를 상수 아래로 모으고 `main "$@"`, 바꾸지 않는 상수에 `readonly` (S4 결정 뒤) | SH-7, SH-8, SH-10 | 9 | `scripts/test/deploy_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/vm_test.sh` | 중간 | 3 |
| S9-2 | 같은 일, 뒤 9 파일 | SH-7, SH-8, SH-10 | 9 | `scripts/test/sonar_test.sh`, `scripts/test/cost_test.sh`, `scripts/test/test_layers_test.sh` | 중간 | 3 |

위험 `중간` 인 단위(S6·S8·S9)는 동작이 바뀔 수 있는 곳이 있다: `[[ $a = $b ]]` 는 오른쪽 따옴표가 없으면 글자 비교가 아니라 패턴 비교가 되고, 배열은 ssh 로 넘길 때 다시 문자열로 펴야 하며, `main` 으로 감싸면 `source` 로 읽는 테스트(예: `k8s_test.sh` 가 `remote_cmd` 를 `sed` 로 떼어 읽는 곳)가 깨질 수 있다. 단위마다 지킬 테스트에 더해 make test(VM) 전체가 녹색이어야 한다.

### 새 도구 제안

셸·Make 영역에서 지금 도구로 못 재는 규칙은 둘이다. 저장소에는 도구 설정 파일을 더하지 않았다(이번 측정은 맥에 있는 도구를 설정 없이 임시로 돌렸다). 도입은 유저가 정한다.

| 도구 | 왜 (Why) | 어떻게 (How) | 확인 (Verify) | 한계 (Limit) | 규칙 |
|---|---|---|---|---|---|
| ShellCheck 0.11 → 0.12 고정판 올리기 | VM·CI 가 0.11 로 고정돼 있어 SC2337(파이프 + `grep -q` 경쟁) 같은 0.12 검사를 못 한다 — TASK-84 에서 이 패턴을 손으로 두 번 고쳤다 | `deploy/rocky/install.sh` 의 `SHELLCHECK_VERSION`·`SHA256` 과 `ci.yml` 고정값을 0.12.0 으로 바꾼다. In: 추적 `*.sh` → Out: 0.12 경고(설정 파일 없음) | 올린 뒤 make test(VM) 의 shellcheck 가 녹색인지, 일부러 넣은 SC2337 표본을 잡는지 | 0.12 에서 새로 나는 경고(지금 `tools_test.sh` SC2115 7곳·SC2337 1곳)를 같은 PR 에서 고쳐야 한다 · VM 을 다시 설치(`make vm-create`)하거나 도구만 갈아 끼우는 절차가 필요하다 | SH-22, SH-17 |
| shfmt | 들여쓰기(SH-23)를 사람이 보지 않고 기계로 맞추고 지키려고 | `shfmt -i 2 -d <파일>` 로 차이만 보이고(검사), `-w` 로 고친다. In: `*.sh` → Out: 차이(diff). 설정은 명령 인자로 줘 `.editorconfig` 를 더하지 않는다 | 지금 41 파일에 차이가 있다 — 들여쓰기 밖 모양(`case` 정렬·리다이렉션 빈칸)까지 바꾸므로 한 번에 고치면 diff 가 1948 줄이다. 들여쓰기만 다루는 S5 뒤 남는 차이를 다시 잰다 | 저장소 모양을 shfmt 기본 모양으로 통째로 바꾸는 일이라 S5 보다 크다 · VM 에 shfmt 가 없어 설치판 고정이 필요하다 | SH-23 |

추천: ShellCheck 0.12 는 S1 과 함께 도입(경고 8곳, 작다), shfmt 는 S5 를 먼저 하고 남는 차이를 본 뒤 정한다.
