---
title: docs/refactor-gap
description: 관례 대비 격차 측정 — docs/conventions.md 규칙마다 지금 코드가 몇 곳에서 어긋나는지(다시 돌릴 수 있는 명령·표본), 그 격차를 한 PR 크기로 나눈 리팩토링 후보 단위(예상 파일 수·지킬 테스트·위험·우선순위), 도구 제안
authors: [coralstay]
license: AGPL-3.0-only
status: draft
task: TASK-88, TASK-89, TASK-90
created_date: '2026-12-26'
updated_date: '2026-12-27'
---
# 관례 대비 격차

[코드 관례](conventions.md)의 규칙마다 **지금 코드가 몇 곳에서 어긋나는지**를 재고, 고칠 일을 한 PR 크기로 나눈다. 리팩토링 자체는 여기서 하지 않는다 — 단위마다 유저 승인 뒤 따로 카드를 연다.

- **격차**: 규칙에 어긋나는 곳의 수(단위는 칸에 적는다). 어긋나는 곳이 없으면 `격차 없음`.
- **잰 방법**: 저장소 루트에서 다시 돌릴 수 있는 명령(백틱), 긴 명령은 아래 "잰 명령" 소절의 `명령 M-n`, 도구로 잴 수 없는 규칙은 `표본:` 과 읽은 파일 목록.
- **후보**: 격차를 다루는 리팩토링 후보 단위 ID. 격차가 없으면 `없음`.
- **단위 크기**: 한 단위는 PR 하나, 예상 파일 10개 이하(enclave 승인 창에서 코드를 볼 수 있는 크기). 큰 일은 `S8-1`·`S8-2` 처럼 나눈다. 단위 ID 머리글은 영역마다 다르다(셸·Make `S`, 백엔드 `B`, 프론트 `F`).
- 형식은 `scripts/test/conventions_test.sh` 가 검사한다(행이 관례 규칙과 1:1 인지, 칸이 정해진 꼴인지, 후보 단위가 서로 맞는지, 도구 설정 파일이 추가되지 않았는지). 명령을 돌려 수가 맞는지, 칸 글이 알맹이 있는지는 검사하지 않는다 — 독립 리뷰가 다시 돌려 본다.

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
| SH-7 | 20 파일(첫 함수와 마지막 함수 사이에 실행 코드가 끼어 있다 — 어림 검사 · 실행 8 · 라이브러리 2 · 테스트 10) | 명령 M-2 | S4, S8-1, S8-2 |
| SH-8 | 36 파일(함수가 있는데 `main "$@"` 가 없다 — 실행 18 · 라이브러리 6 · 테스트 12, `main` 을 쓰는 파일 0개) | `git ls-files -z '*.sh' \| xargs -0 grep -lE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*[[:space:]]*\(\)' \| xargs grep -LE '^main "\$@"' \| wc -l` | S4, S8-1, S8-2 |
| SH-9 | 16 곳(함수 안에서 대문자 이름에 값을 넣는 문장, 15 변수 6 파일 — `PROC_LAST` 같은 바뀌는 전역과, 테스트가 스크립트에 넘길 환경 변수(`AWS_REGION` 등)를 정하는 것이 섞인 어림 값 · 함수 이름은 격차 없음 — 잰 값 2 는 `deploy_test.sh` 히어독 안 파이썬 메서드) | 명령 M-3 | S4 |
| SH-10 | 39 파일(맨 위 대문자 상수가 있는데 `readonly` 가 하나도 없다 — 실행 21 · 라이브러리 6 · 테스트 12) | `git ls-files -z '*.sh' \| xargs -0 grep -lE '^[A-Z][A-Z0-9_]*=' \| xargs grep -L '^readonly ' \| wc -l` | S4, S8-1, S8-2 |
| SH-11 | 격차 없음(SC2155 0건) | `git ls-files -z '*.sh' \| xargs -0 shellcheck -x -f gcc -i SC2155 \| grep -c SC2155` | 없음 |
| SH-12 | 10 곳(`# shellcheck disable=SC2086` 로 따옴표 없는 펼침을 일부러 쓴다 — 빈칸으로 이은 목록을 쪼개려고) | `git ls-files -z '*.sh' \| xargs -0 grep -o 'disable=[A-Z0-9,]*SC2086' \| wc -l` | S5 |
| SH-13 | 격차 없음(SC2006 0건 — 백틱은 문자열·주석 안 마크다운뿐) | `git ls-files -z '*.sh' \| xargs -0 shellcheck -x -f gcc -i SC2006 \| grep -c SC2006` | 없음 |
| SH-14 | 806 줄(40 파일이 `[ … ]` 를 쓴다 — 한 줄에 여럿이어도 1 · `[[ … ]]` 는 26 줄 · 그중 `sh -c`·ssh·원격 명령 문자열 안으로 보이는 47 줄은 POSIX `sh`(CI 의 dash)라 `[[` 로 못 바꾼다 · 명령 인자로 쓰는 `test …` 는 세지 않는다) | 명령 M-4 | S7-1, S7-2, S7-3, S7-4, S7-5, S7-6 |
| SH-15 | 8 곳(빈칸으로 이은 문자열을 `for x in $VAR` 로 쪼갠다, 6 파일: `PASS_VARS`·`SHARE_OVERLAYS`·`VM_OVERLAY_DIRS` 등) | `git ls-files -z '*.sh' \| xargs -0 grep -nE 'for +[a-z_]+ +in +\$\{?[A-Za-z_]+\}? *(;\|$)' \| wc -l` | S5 |
| SH-16 | 5 곳(`Makefile` 의 `LOCAL_ENV`·`DEV_HOST_ENV` 가 스크립트 출력을 `eval` — 2, 테스트 안 `eval` — 3) | 명령 M-5 | S4 |
| SH-17 | 5 파일(make test 의 shellcheck 가 돌지 않는다: `deploy/rocky/*.sh` 2 · `scripts/ci/*.sh` 1 · `infra/platform/modules/k3s_node/files/*.sh` 2 — `deploy_test.sh` 의 glob 이 `scripts/*.sh deploy/*.sh scripts/test/*.sh` 뿐) | `git ls-files '*.sh' \| grep -vcE '^(scripts\|deploy\|scripts/test)/[^/]+\.sh$'` | S1 |
| SH-18 | 격차 없음(저장소 전체에서 끄는 `.shellcheckrc`·`-e` 옵션 0, 지시문 28 개는 모두 줄 위 지시문) | `git ls-files '.shellcheckrc' '*/.shellcheckrc' \| wc -l; grep -rnE 'shellcheck [^#]*(-e \|--exclude)' scripts .github Makefile \| wc -l` | 없음 |
| SH-19 | 격차 없음(표본에서 오류는 모두 `die`·`>&2` · 테스트의 `FAIL` 줄은 검사 보고라 표준 출력이 맞다 · 오류 낱말을 찍는데 `>&2` 가 없는 줄 3 개는 `sonar_test.sh` 가짜 서버의 JSON 응답 2 개와 `tools_test.sh` 검사 실패 이유 1 개 — 검사 보고) | 표본: `scripts/k8s.sh`, `scripts/cost-guard.sh`, `deploy/rocky/install.sh`, `scripts/_vm.sh`, `scripts/test/repo_test.sh` | 없음 |
| SH-20 | 격차 없음(표본에서 명령 치환은 `\|\| die` 로 확인 · 코드에서 `PIPESTATUS` 를 쓰는 `scripts/_vm.sh` 한 곳은 바로 옮긴다) | 표본: `scripts/k8s.sh`, `scripts/cost-guard.sh`, `deploy/rocky/install.sh`, `scripts/_vm.sh`, `scripts/test/repo_test.sh` | 없음 |
| SH-21 | 격차 없음(`set -e` 를 켠 25 파일 중 표본 3 개에서 조건·`\|\|` 안 실패를 직접 확인한다 — 테스트 파일은 `set -uo pipefail` 로 `-e` 를 쓰지 않는다) | 표본: `scripts/k8s.sh`, `scripts/cost-guard.sh`, `deploy/rocky/install.sh` | 없음 |
| SH-22 | 1 곳(`scripts/k8s.sh:148` — ShellCheck 0.12 에서만 잡힌다) | `git ls-files -z '*.sh' \| xargs -0 shellcheck -x -f gcc -i SC2337 \| grep -c SC2337` | S1, S9 |
| SH-23 | 격차 없음(코드 들여쓰기는 모두 빈칸 짝수 칸 · 탭 11 줄은 `vm_test.sh` 의 `<<'EOF'` 표본 데이터, 홀수 칸은 여러 줄 문자열 안·`\` 로 이은 줄의 세로 맞춤·히어독 안 파이썬이라 뺐다 · `shfmt -i 2` 로 보면 41 파일에 차이가 있지만 들여쓰기 밖 모양) | 명령 M-6 | 없음 |
| SH-24 | 3527 줄(80 자 넘음, 44 파일 모두 · 그중 주석 920 줄) | 명령 M-7 | S3 |
| MK-1 | 격차 없음(타깃 48 개 모두 `.PHONY`, `.PHONY` 에만 있는 이름도 0) | 명령 M-8 | 없음 |
| MK-2 | 격차 없음(기본 목표가 첫 타깃 `help` — 타깃 목록을 보여 주는 뜻한 대로) | `make -qp 2>/dev/null \| grep '^.DEFAULT_GOAL'` | 없음 |
| MK-3 | 3 변수(명령 줄에서 덮어쓰지 않는 내부 변수가 대문자: `LOCAL_ENV`·`DEV_HOST_ENV`·`TF_OUTPUTS`) | `grep -cE '^[A-Z_]+ *:?= ' Makefile` | S6 |
| MK-4 | 격차 없음(`?=` 는 사용자가 덮어쓰는 값 6 개, `=` 는 레시피에서 펼칠 조각 2 개, `:=` 는 상수 1 개) | 표본: `Makefile` | 없음 |
| MK-5 | 격차 없음(`cd` 를 쓰는 레시피 줄 6 개 모두 같은 줄(또는 `\` 로 이은 한 논리 줄)에서 `&&` 로 잇는다) | `grep -nE '^[[:blank:]]+([^@]*[^a-z])?cd ' Makefile` | 없음 |
| MK-6 | 격차 없음(파일을 만드는 규칙이 없다 — 모든 타깃이 `.PHONY`) | 명령 M-8 | 없음 |

### 잰 명령

저장소 루트에서 `bash` 로 돈다(맥 zsh 는 `$F` 를 낱말로 쪼개지 않으니 `bash -c` 나 스크립트로 돌린다). 수는 잰 커밋 `3b4b6a2` 의 것이다 — 그 뒤 커밋은 셸 파일이 바뀌어 수가 달라질 수 있으니, 같은 수를 보려면 `git worktree add --detach /tmp/gap 3b4b6a2 && cd /tmp/gap` 에서 돌린다. 표 안 명령의 `\|` 는 `|` 로 읽는다.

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
fn = var = 0; names = set(); files = set()
for f in sys.argv[1:]:
    code = open(f, encoding="utf-8").read().split("# ======== 노트")[0]
    for i, l in enumerate(code.splitlines(), 1):
        m = re.match(r"\s*(?:function\s+)?([A-Za-z_][\w:.-]*)\s*\(\)", l)
        if m and not re.fullmatch(r"[a-z_][a-z0-9_]*", m.group(1)):
            fn += 1; print(f"fn {f}:{i}:{m.group(1)}")
        # 함수 안(들여쓴 줄)에서 대문자 이름에 값만 넣는 문장 — 'VAR=x cmd' 처럼 명령 앞 환경 대입은 뺀다
        m = re.match(r"\s+([A-Z][A-Z0-9_]*)=(\"[^\"]*\"|'[^']*'|\$\([^)]*\)|[^\s;]*)\s*(;|$|#|&&|\|\|)", l)
        if m:
            var += 1; names.add(m.group(1)); files.add(f)
print("fn", fn, "var", var, "names", len(names), "files", len(files)); print(" ".join(sorted(names)))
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
tab = odd = 0; where = []
for f in sys.argv[1:]:
    end = None; open_q = False; cont = False
    for i, l in enumerate(open(f, encoding="utf-8"), 1):
        if end is not None:                      # 히어독 본문은 데이터라 뺀다
            if l.strip() == end: end = None
            continue
        code = l
        if not open_q and not cont:              # 여러 줄 문자열·`\` 로 이은 줄(세로 맞춤)도 뺀다
            if l.startswith("\t"): tab += 1; where.append(f"{f}:{i}")
            m = re.match(r"( +)\S", l)
            if m and len(m.group(1)) % 2 and not l.lstrip().startswith("#"):
                odd += 1; where.append(f"{f}:{i}")
        s = re.sub(r"'[^']*'", "", code.split(" #")[0]) if not open_q else code
        open_q ^= len(re.findall(r'(?<!\\)"', s)) % 2 == 1
        cont = l.rstrip("\n").endswith("\\")
        h = re.search(r"<<-?\s*['\"]?([A-Za-z_]+)['\"]?", code)
        if h and not open_q: end = h.group(1)
print("tab", tab, "odd", odd); print(" ".join(where))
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
| S1 | make test 의 shellcheck 를 추적 `*.sh` 전부로 넓히고(`git ls-files` 로 — 새로 들어오는 5 파일은 0.12 경고 0), `k8s.sh:148` 의 SC2337 을 `<<<` 로 고친다 | SH-17, SH-22 | 2 | `scripts/test/deploy_test.sh`, `scripts/test/k8s_test.sh` | 낮음 | 1 |
| S2 | 라이브러리 `_hosts.sh`·`_k8s.sh`·`_lib.sh` 의 실행 권한을 빼고(모두 `source` 로만 읽는다 — 직접 실행하는 곳 없음), 라이브러리에 실행 권한이 없는지 보는 검사를 `repo_test.sh` 에 더한다 | SH-3 | 4 | `scripts/test/repo_test.sh`, `scripts/test/k8s_test.sh` | 낮음 | 1 |
| S3 | 결정: 파일 모양 — `env bash`(맥 Bash 3.2), 100줄 상한(테스트·라이브러리), 하이픈 파일 이름(Makefile·문서·CI 가 부르는 이름), 줄 길이(한국어 주석) 중 무엇을 관례대로 고치고 무엇을 저장소 결정으로 남길지 | SH-1, SH-2, SH-4, SH-24 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 1 |
| S4 | 결정: 구조 예외 — 함수 설명을 어디까지 요구할지(표식·노트 결정과 함께), 함수 위치·`main`·`readonly` 를 실행 스크립트에만 요구할지(라이브러리 6 · 테스트 12 는 예외로 둘지), 함수 안에서 바꾸는 전역의 이름, `LOCAL_ENV` 의 `eval` 을 남길지 | SH-6, SH-7, SH-8, SH-9, SH-10, SH-16 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 1 |
| S5 | 빈칸으로 이은 목록(`PASS_VARS`·`SHARE_OVERLAYS`·`MUT_CORE` 등)을 배열로 바꾸고 SC2086 지시문을 걷는다 — ssh 로 넘기는 명령 문자열은 `vm_q` 로 따옴표 친다 | SH-12, SH-15 | 7 | `scripts/test/vm_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/test_layers_test.sh` | 중간 | 2 |
| S6 | `Makefile` 내부 변수 `LOCAL_ENV`·`DEV_HOST_ENV`·`TF_OUTPUTS` 를 소문자로 바꾼다(S4 의 `eval` 결정 뒤) | MK-3 | 2 | `scripts/test/k8s_test.sh`, `scripts/test/repo_test.sh` | 낮음 | 3 |
| S7-1 | `[ … ]` → `[[ … ]]`: `deploy/`·`infra/`·`scripts/ci/` (6 파일, 42 줄) | SH-14 | 6 | `scripts/test/deploy_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/cost_test.sh`, `scripts/test/platform_test.sh`, `scripts/test/vm_test.sh` | 중간 | 3 |
| S7-2 | `[ … ]` → `[[ … ]]`: 라이브러리 `scripts/_*.sh` (6 파일, 120 줄) | SH-14 | 6 | `scripts/test/vm_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/sonar_test.sh` | 중간 | 3 |
| S7-3 | `[ … ]` → `[[ … ]]`: `scripts/[a-k]*.sh` (10 파일, 83 줄) | SH-14 | 10 | `scripts/test/deploy_test.sh`, `scripts/test/cost_test.sh`, `scripts/test/k8s_test.sh` | 중간 | 3 |
| S7-4 | `[ … ]` → `[[ … ]]`: `scripts/[l-z]*.sh` (6 파일, 57 줄) | SH-14 | 6 | `scripts/test/deploy_test.sh`, `scripts/test/sonar_test.sh`, `scripts/test/test_layers_test.sh` | 중간 | 3 |
| S7-5 | `[ … ]` → `[[ … ]]`: 테스트 앞 6 파일(이름순 — 바꾸는 파일 자신과 그 안의 뒤집기 검사가 녹색이어야 한다) | SH-14 | 6 | `scripts/test/conventions_test.sh`, `scripts/test/cost_test.sh`, `scripts/test/deploy_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/platform_test.sh`, `scripts/test/repo_test.sh` | 중간 | 3 |
| S7-6 | `[ … ]` → `[[ … ]]`: 테스트 뒤 6 파일(같은 조건) | SH-14 | 6 | `scripts/test/smoke_test.sh`, `scripts/test/sonar_test.sh`, `scripts/test/source_header_test.sh`, `scripts/test/test_layers_test.sh`, `scripts/test/tools_test.sh`, `scripts/test/vm_test.sh` | 중간 | 3 |
| S8-1 | 실행 스크립트(라이브러리·테스트 밖, 함수가 있는 18 파일) 앞 9 파일: 함수를 상수 아래로 모으고 `main "$@"`, 바꾸지 않는 상수에 `readonly` (S4 결정 뒤) | SH-7, SH-8, SH-10 | 9 | `scripts/test/deploy_test.sh`, `scripts/test/k8s_test.sh`, `scripts/test/vm_test.sh` | 중간 | 3 |
| S8-2 | 같은 일, 뒤 9 파일 | SH-7, SH-8, SH-10 | 9 | `scripts/test/sonar_test.sh`, `scripts/test/cost_test.sh`, `scripts/test/test_layers_test.sh` | 중간 | 3 |
| S9 | ShellCheck 고정판을 0.11 → 0.12 로 올리고(아래 도구 제안), 0.12 에서 새로 나는 `tools_test.sh` SC2115 7 곳을 `${var:?}` 로 고친다 — S1 뒤 | SH-22 | 3 | `scripts/test/deploy_test.sh`, `scripts/test/vm_test.sh`, `scripts/test/tools_test.sh` | 중간 | 2 |

위험 `중간` 인 단위는 동작이 바뀔 수 있는 곳이 있다.
- S7: `[[ $a = $b ]]` 는 오른쪽에 따옴표가 없으면 글자 비교가 아니라 패턴 비교가 된다. `sh -c '…'`·`sudo sh -c`·ssh 로 넘기는 원격 명령 문자열 안의 `[ … ]` 는 POSIX `sh`(CI Ubuntu 는 dash)에서 돌아 `[[` 가 없으니 그대로 둔다.
- S5: 배열은 ssh 로 넘길 때 다시 문자열로 펴야 한다.
- S8: `main` 으로 감싸면 스크립트를 `source` 하거나 함수를 `sed` 로 떼어 읽는 테스트(예: `k8s_test.sh` 가 `remote_cmd` 를 떼어 읽는 곳)가 깨질 수 있다.
- S9: VM 의 도구를 갈아 끼우거나 다시 설치해야 한다.

단위마다 지킬 테스트에 더해 make test(VM) 전체가 녹색이어야 한다. 들여쓰기(SH-23)는 격차가 없어 단위를 두지 않았다.

### 새 도구 제안

셸·Make 영역에서 지금 고정한 도구로 못 재는 규칙은 둘이다. 저장소에는 도구 설정 파일을 더하지 않았다(이번 측정은 맥에 있는 도구를 설정 없이 임시로 돌렸다). 도입은 유저가 정한다.

| 도구 | 왜 (Why) | 어떻게 (How) | 확인 (Verify) | 한계 (Limit) | 규칙 |
|---|---|---|---|---|---|
| ShellCheck 0.11 → 0.12 고정판 올리기 | VM·CI 가 0.11 로 고정돼 있어 SC2337(파이프 + `grep -q` 경쟁) 같은 0.12 검사를 못 한다 — TASK-81 에서 SC2337 28 곳을 손으로 고쳤고, 그때 범위 밖으로 남긴 `k8s.sh:148` 이 아직 있다 | 고정값 두 곳을 0.12.0 으로 바꾼다: `deploy/rocky/install.sh` 의 `SHELLCHECK_VERSION`·`SHELLCHECK_SHA256`(VM, aarch64 tarball)와 `.github/workflows/ci.yml` 의 고정값(CI, x86_64 tarball) — SHA 는 아키텍처마다 다르다. In: 추적 `*.sh` → Out: 0.12 경고(설정 파일 없음) | 두 고정값이 같은지 보는 기존 검사(`deploy_test.sh` 의 로컬 판 ↔ `ci.yml`, `vm_test.sh` 의 `install.sh` ↔ `ci.yml`)가 녹색인지, make test(VM) 의 shellcheck 가 녹색인지, 일부러 넣은 SC2337 표본을 잡는지 | 0.12 에서 새로 나는 경고(`tools_test.sh` SC2115 7 곳 · `k8s.sh` SC2337 1 곳)를 같이 고쳐야 한다 — S1·S9 로 나눴다 · VM 의 도구를 갈아 끼우거나(`install.sh` 다시 돌리기) VM 을 다시 만들어야 한다 | SH-22 |
| shfmt | 들여쓰기(SH-23)는 지금 격차가 없지만 사람 눈으로만 지킨다 — 새 코드에서 어긋나는 것을 기계로 막으려고 | `shfmt -i 2 -d <파일>` 로 차이만 보인다(검사). In: `*.sh` → Out: 차이(diff). 설정은 명령 인자로 줘 `.editorconfig` 를 더하지 않는다 | 들여쓰기만 보는 옵션이 없어 지금 41 파일에 차이가 난다(`case` 정렬·리다이렉션 빈칸 등 diff 1948 줄) — 도입하려면 그 모양 차이를 먼저 받아들일지 정해야 한다 | 저장소 모양을 shfmt 기본 모양으로 통째로 바꾸는 일이다 · VM 에 shfmt 가 없어 설치판 고정이 필요하다 | SH-23 |

추천: ShellCheck 0.12 는 S1 다음 단위 S9 로 도입한다(경고 8 곳, 파일 3 개). shfmt 는 들여쓰기 격차가 없어 지금은 들이지 않는다 — 다른 모양 규칙(SH-24 줄 길이 등)을 정하는 S3 결정 때 다시 본다.

## 백엔드

잰 날: 2026-12-27, 커밋 `d0158fd`(TASK-89 In Progress) 위. 대상: 추적 `backend/*.java` 379개(main 181 · test 198 — 카드의 391 은 만들 때 센 값), `build.gradle.kts`·`settings.gradle.kts`, Flyway SQL 16개. 도구는 설치하지 않고 `git grep`·`python3` 어림 스크립트로 쟀다(주석·문자열 글자는 지우고 센다) — 어림이라 놓치는 꼴이 있을 수 있다(아래 새 도구 제안). GR-3 만 Gradle 판 목록·플러그인 포털을 네트워크로 읽는다. 결정 문서(관례 문서의 "저장소 결정과 부딪히는 관례" 행)가 있는 어긋남은 격차로 세지 않고 칸에 적어만 둔다 — 결정 문서 없이 "눈에 띈 예"로만 적힌 것(JV-3·JV-4·JV-5·GR-4·GR-5·GR-7 등)은 센다.

### 격차

| ID | 격차 | 잰 방법 | 후보 |
|---|---|---|---|
| JV-1 | 격차 없음(패키지·타입·메서드·상수 이름이 모두 맞다 — 어긋나 보이는 `serialVersionUID` 11 곳은 JDK 가 정한 이름, `static final Logger log` 는 Google 스타일이 상수로 치지 않아 뺐다) | 명령 M-1 | 없음 |
| JV-2 | 격차 없음(와일드카드 import 0) | `git grep -nE '^import (static )?[A-Za-z0-9_.]+\.\*;' -- 'backend/*.java' \| wc -l` | 없음 |
| JV-3 | 329 파일(import 가 있는 368 파일 중 — `java`·`jakarta`·`org` 처럼 여러 묶음으로 나눈다, Spring 쪽 모양) | 명령 M-2 | B5 |
| JV-4 | 27947 줄(374 파일이 탭으로 들여쓴다 — Spring 쪽 모양) | `git grep -hP '^\t' -- 'backend/*.java' \| wc -l` | B5 |
| JV-5 | 2824 줄(100자 넘음, 331 파일 · 그중 주석 683 줄 — 탭 하나를 2칸으로 센 길이, `package`·`import`·텍스트 블록·긴 URL 줄은 뺐다) | 명령 M-3 | B5 |
| JV-6 | 격차 없음(중괄호 없는 `if`·`else`·`for`·`while`·`do` 0 — 조건이 여러 줄인 것은 어림 검사가 넘긴다) | 명령 M-4 | 없음 |
| JV-7 | 격차 없음(어림: `equals`·`hashCode`·`toString`, 같은 저장소에 선언된 인터페이스의 구현 메서드, 레코드 접근자 재정의 모두 `@Override` — JDK·Spring 인터페이스 구현은 컴파일러 정보 없이 못 잰다, 아래 도구 제안) | 명령 M-5 | 없음 |
| JV-8 | 격차 없음(빈 `catch` 0 · 몸통이 주석뿐인 2 곳은 이유를 적었다 — 규칙이 허용) | 명령 M-6 | 없음 |
| JV-9 | 격차 없음(`Optional` 필드 0 · 인자 0 · `Optional` 을 돌려주는 메서드의 `return null` 0) | 명령 M-7 | 없음 |
| JV-10 | 207 메서드(main 의 public 메서드(재정의 뺌) 313 중, 72 파일 — 저장소 결정은 멤버 Javadoc 을 남긴다고 했다 · 그중 `get`·`is` 접근자 93 은 규칙이 빼도 된다는 "뻔한 멤버"일 수 있다 · public 생성자 70 중 69 도 없지만 규칙이 따로 말하지 않아 세지 않았다 · 최상위 타입 172/175 는 저장소 결정(YAML 머리·설계 메모, 관례 문서 JV-10 행)이라 세지 않았다) | 명령 M-8 | B6 |
| SB-1 | 격차 없음(`@SpringBootApplication` 은 루트 패키지 `com.example.board` 의 `BoardApplication` 하나 · 패키지 없는 파일 0) | `git grep -l '@SpringBootApplication' -- 'backend/src/main/*.java'`; `git grep -L '^package ' -- 'backend/*.java' \| wc -l` | 없음 |
| SB-2 | 격차 없음(main 의 `@Autowired` 2 곳은 생성자 · 테스트 클래스의 필드 주입 305 곳은 Spring TestContext 가 테스트 클래스에 허용하는 방식이라 뺐다) | `git grep -n -A1 '@Autowired' -- 'backend/src/main/*.java'` | 없음 |
| SB-3 | 7 곳(자기 설정 키 `app.*` 를 `@Value` 로 하나씩 받는다, 7 파일 · `@ConfigurationProperties` 타입은 이미 8 개 — `server.error.path` 는 Boot 키라 뺐고, `ProductionMode`·`ProductionSafetyCheck` 의 `Environment.getProperty("app.…")` 는 바인딩 전 단계(빈 팩토리 후처리·기동 검사)라 뺐다) | `git grep -nE '@Value\("\$\{app\.' -- 'backend/src/main/*.java' \| wc -l` | B2-1, B2-2 |
| SB-4 | 격차 없음(`spring.jpa.open-in-view=false`) | `git grep -n 'spring.jpa.open-in-view' -- backend/src/main/resources` | 없음 |
| SB-5 | 격차 없음(통합 테스트 91 개가 `@IntegrationTest` 로 컨텍스트 하나를 같이 쓴다(TASK-2) · 표본 5 개 모두 MVC 한 조각이 아니라 보안 필터·DB·픽스처·시계 빈을 같이 본다 — 슬라이스로 바꿀 만한 것이 표본에 없다 · 슬라이스 14 개(`@WebMvcTest` 8 · `@DataJpaTest` 6)는 따로 있다) | 표본: `backend/src/test/java/com/example/board/common/ParameterErrorTest.java`, `backend/src/test/java/com/example/board/common/PagingLimitTest.java`, `backend/src/test/java/com/example/board/common/RequestBodyStrictnessTest.java`, `backend/src/test/java/com/example/board/common/ClockBeanTest.java`, `backend/src/test/java/com/example/board/HealthEndpointTest.java` | 없음 |
| SB-6 | 격차 없음(`@ExceptionHandler` 는 `@RestControllerAdvice` 인 `ApiExceptionHandler` 한 곳에만) | `git grep -l '@ExceptionHandler' -- 'backend/src/main/*.java'` | 없음 |
| JPA-1 | 격차 없음(저장소 11 개 모두 `JpaRepository` 를 확장한 인터페이스 — 규칙은 CRUD 를 줄이고 싶을 때 `Repository` 를 고르라는 것이고, 표본에서 지우면 안 된다고 정한 엔티티(감사 로그 등)의 결정 문서는 없다) | 표본: `backend/src/main/java/com/example/board/admin/AdminActionRepository.java`, `backend/src/main/java/com/example/board/attachment/AttachmentRepository.java`, `backend/src/main/java/com/example/board/user/UserRepository.java` | 없음 |
| JPA-2 | 격차 없음(파생 조회 15 개 · `@Query` 26 개 — 낱말 9 개 넘는 파생 이름 3 개는 `…OrderByCreatedAtDescIdDesc` 같은 정렬 조건이라 읽을 만하다) | 명령 M-9 | 없음 |
| JPA-3 | 38 메서드(저장소 인터페이스에 선언한 41 개(`@Query` 26 · 파생 15) 중 트랜잭션 설정이 없다, 10 파일 — 읽기 29 · 잠금 조회(`FOR UPDATE`·`FOR SHARE`) 6 · `@Modifying` 쓰기 3 · 잠금·쓰기를 부르는 곳은 모두 `@Transactional`(`MANDATORY` 포함)·`TransactionTemplate` 안이라 지금은 돈다(부르는 곳을 확인했다) — 트랜잭션 밖에서 부르면 쓰기는 `TransactionRequiredException`) | 명령 M-10 | B1 |
| SS-1 | 격차 없음(`SecurityConfig` 의 필터 체인 하나가 `authorizeHttpRequests` 로 좁은 경로부터 적고 `anyRequest().authenticated()` 로 끝낸다) | 표본: `backend/src/main/java/com/example/board/security/SecurityConfig.java` | 없음 |
| SS-2 | 격차 없음(`ignoring()` 0) | `git grep -n 'ignoring()' -- 'backend/src/main/*.java' \| wc -l` | 없음 |
| SS-3 | 격차 없음(`csrf.spa()` 로 켜 두고, 빼는 것은 Bearer 요청·본문에 refresh 토큰을 싣는 갱신·`token=jwt` 모드 로그인·로그인 모드의 `token=jwt` 휴대폰 확인뿐 — 브라우저 쿠키 인증 요청은 모두 보호) | 표본: `backend/src/main/java/com/example/board/security/SecurityConfig.java` | 없음 |
| SS-4 | 격차 없음(`PasswordEncoderFactories.createDelegatingPasswordEncoder()` 하나만 쓴다) | `git grep -nE 'PasswordEncoder\(\|createDelegatingPasswordEncoder' -- 'backend/src/main/*.java'` | 없음 |
| BV-1 | 1 곳(`AuthController.logout` 의 선택 본문 `@RequestBody(required = false) RefreshRequest` 에 `@Valid` 가 없다 — 달면 빈 토큰을 보낸 로그아웃이 400 이 돼 동작이 바뀐다 · 나머지 18 개는 `@Valid`) | 명령 M-11 | B6 |
| BV-2 | 격차 없음(컨트롤러 밖 빈의 메서드 인자에 제약 애너테이션 0) | 명령 M-12 | 없음 |
| GR-1 | 격차 없음(Groovy `*.gradle` 0 — `build.gradle.kts`·`settings.gradle.kts`) | `git ls-files '*.gradle' \| wc -l` | 없음 |
| GR-2 | 격차 없음(`buildscript`·`apply(plugin…)` 0) | `grep -cE 'buildscript\|apply\(plugin' backend/build.gradle.kts backend/settings.gradle.kts` | 없음 |
| GR-3 | 3 개(2026-12-27 기준 — Gradle 9.7.1 → 9.x 최신 9.9.4 · Boot 플러그인 4.1.1 → 4.1 줄 최신 4.1.4 · sonarqube 7.5.0.8588 → 7.6.0.18749, dependency-management 1.1.7·pitest 1.19.0 은 최신 · Boot 4.2 는 메이저 판 결정이라 세지 않았다) | 명령 M-13 | B4 |
| GR-4 | 1 파일(버전 카탈로그 `gradle/libs.versions.toml` 이 없고 판 12 줄이 `build.gradle.kts` 에 흩어져 있다) | `git ls-files '*libs.versions.toml' \| wc -l`; `grep -cE 'version "\|:[0-9][^"]*"\)' backend/build.gradle.kts` | B7 |
| GR-5 | 1 곳(`repositories { mavenCentral() }` 가 `build.gradle.kts` 에 있다 — 프로젝트가 하나라 실제 차이는 없다) | `grep -n '^repositories' backend/build.gradle.kts` | B7 |
| GR-6 | 격차 없음(`exclude` 4 개 모두 AWS SDK 두 의존성에만 `group`·`module` 을 함께 걸었다) | `grep -n 'exclude(' backend/build.gradle.kts` | 없음 |
| GR-7 | 4 곳(설정 단계에서 `Provider` 의 값을 `getOrElse`·`orNull` 로 꺼낸다: 최상위 `val` 3 · `jacoco` 확장의 `isEnabled` 1 — `isEnabled` 는 `Provider` 를 받지 않는 boolean 이라 늦게 꺼낼 수 없다, 관례 문서도 눈에 띈 예로 적었다) | `grep -nE '\.(get\|getOrElse\|orNull)\b' backend/build.gradle.kts` | B7 |
| FW-1 | 격차 없음(16 파일 모두 `V<n>__<설명>.sql`) | `git ls-files 'backend/src/main/resources/db/migration/*' \| grep -vcE '/V[0-9]+__[a-z0-9_]+\.sql$'` | 없음 |
| FW-2 | 격차 없음(V1~V16 빠짐·겹침 없이 1씩 는다 — 0 을 앞에 채우지 않았지만 Flyway 는 숫자 순으로 적용한다) | 명령 M-14 | 없음 |
| FW-3 | 격차 없음(마이그레이션 파일을 고친 커밋 0 — 운영에 적용됐는지와 무관하게 한 번도 안 고쳤다) | `git log --oneline --diff-filter=M -- backend/src/main/resources/db/migration \| wc -l` | 없음 |
| JU-1 | 격차 없음(`public` 테스트 클래스·메서드 0, `private` 생명주기·테스트 메서드 0) | 명령 M-15 | 없음 |
| JU-2 | 격차 없음(`try { … fail() } catch` 꼴 0 · `@Test(expected)` 0 — 예외 단언 139 개가 AssertJ·`assertThrows`) | 명령 M-15 | 없음 |
| TC-1 | 5 곳(모두 `DockerImageName` 생성자이고 운영 판과 같은 `postgres:18-alpine` 이지만, 그 글자를 5 파일이 따로 적는다 — 상수 하나가 아니다) | `git grep -n '"postgres:18-alpine"' -- 'backend/src/test/*.java' \| wc -l` | B3 |
| TC-2 | 격차 없음(저장소 결정: JPA 슬라이스 테스트 4 파일이 컨테이너 `@Bean` 을 따로 둬 컨텍스트마다 컨테이너가 뜬다 — 관례 문서 SB-5(TC-2) 행·테스트 경계 지도가 근거, 결정이 있는 어긋남이라 세지 않는다) | `git grep -l 'new PostgreSQLContainer' -- 'backend/src/test/*.java' \| grep -vc TestcontainersConfiguration` | 없음 |
| TC-3 | 격차 없음(`@ServiceConnection` 5 곳, `@DynamicPropertySource` 0) | `git grep -l '@DynamicPropertySource' -- 'backend/src/test/*.java' \| wc -l` | 없음 |

### 잰 명령

저장소 루트에서 돈다. 수는 잰 커밋 `d0158fd` 의 것이다 — 같은 수를 보려면 `git worktree add --detach /tmp/gap d0158fd && cd /tmp/gap` 에서 돌린다. 표 안 명령의 `\|` 는 `|` 로 읽는다. 블록마다 앞 여섯 줄(`code`·`files`)은 같다: 주석·문자열을 지우고 줄 번호는 남기는 도우미다.

#### M-1

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
bad = []
for f in files("backend/*.java"):
    t = code(f)
    if not re.search(r"^package com\.example\.[a-z.]+;", t, re.M): bad.append(f"package {f}")
    bad += [f"type {f}:{n}" for n in re.findall(r"\b(?:class|interface|enum|record)\s+(\w+)", t) if not re.fullmatch(r"[A-Z][A-Za-z0-9]*", n)]
    for m in re.finditer(r"static\s+final\s+([\w<>\[\], ?]+?)\s+(\w+)\s*=", t):
        if m.group(1) not in ("Logger", "Log") and m.group(2) != "serialVersionUID" and not re.fullmatch(r"[A-Z][A-Z0-9_]*", m.group(2)):  # 로거는 상수가 아니다(Google 5.2.4), serialVersionUID 는 JDK 가 정한 이름
            bad.append(f"const {f}:{m.group(2)}")
    for m in re.finditer(r"^\s*(?:(?:public|protected|private|static|final|synchronized|abstract|default)\s+)*([\w<>\[\], ?]+?)\s+(\w+)\s*\([^;{]*\)\s*(?:throws [\w., ]+)?\{", t, re.M):
        if m.group(1).split()[-1] in ("public", "protected", "private", "new", "return", "else", "record", "class", "interface", "enum"): continue
        if not re.fullmatch(r"[a-z][A-Za-z0-9]*" if "/main/" in f else r"[a-z][A-Za-z0-9_]*", m.group(2)): bad.append(f"method {f}:{m.group(2)}")
print(len(bad)); print("\n".join(bad))
PY
```

#### M-2

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
bad = []; n = 0
for f in files("backend/*.java"):
    lines = open(f, encoding="utf-8").read().splitlines()
    at = [i for i, l in enumerate(lines) if l.startswith("import ")]
    if not at: continue
    n += 1
    groups = [g.split("\n") for g in "\n".join(lines[at[0]:at[-1] + 1]).split("\n\n")]
    key = lambda l: l.rstrip(";")
    st = sorted((l for l in lines if l.startswith("import static ")), key=key)
    ns = sorted((l for l in lines if l.startswith("import ") and not l.startswith("import static ")), key=key)
    if groups != [g for g in (st, ns) if g]: bad.append(f)  # static 한 묶음 + non-static 한 묶음, 묶음 안 ASCII 순
print(len(bad), "of", n)
PY
```

#### M-3

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
n = 0; com = 0; fs = set()
for f in files("backend/*.java"):
    block = False
    for l in open(f, encoding="utf-8").read().splitlines():
        if l.count('"""') % 2: block = not block; continue
        s = l.replace("\t", "  ")  # 탭 하나 = 들여쓰기 2칸(JV-4 로 바꾼 뒤의 길이)
        if block or len(s) <= 100 or re.match(r"(package|import) ", l) or re.search(r"https?://\S{40,}", l): continue
        n += 1; fs.add(f); com += l.lstrip().startswith(("//", "*", "/*"))
print(n, "lines", len(fs), "files", com, "comment")
PY
```

#### M-4

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
bad = []
for f in files("backend/*.java"):
    t = code(f).splitlines()
    for i, l in enumerate(t):
        s = l.strip()
        m = re.match(r"(?:\}\s*)?(if|for|while)\s*\(", s)
        if m:
            d = 0
            for k in range(s.index("("), len(s)):
                d += (s[k] == "(") - (s[k] == ")")
                if d == 0: break
            if d: continue  # 조건이 여러 줄 — 어림 검사라 넘긴다
            rest = s[k + 1:].strip()
            if (m.group(1) == "while" and rest == ";") or rest.startswith("{") or (rest == "" and i + 1 < len(t) and t[i + 1].strip().startswith("{")): continue
            bad.append(f"{f}:{i + 1}")
        elif re.match(r"(?:\}\s*)?else\b(?!\s*(\{|if\b))", s) or s == "do":
            bad.append(f"{f}:{i + 1}")
print(len(bad)); print("\n".join(bad))
PY
```

#### M-5

어림: implements·extends 가 있는 타입과 레코드에서, 부모 쪽 메서드 이름(Object 셋 + 같은 패키지·JDK·Spring 의 흔한 것은 모른다)을 알 수 없으니 "같은 파일에 선언된 인터페이스 메서드"와 Object·레코드 구성 요소 이름으로 재정의를 판정한다.

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
bad = []
iface = {}
for f in files("backend/src/main/*.java"):
    t = code(f)
    for m in re.finditer(r"\binterface\s+(\w+)[^{]*\{", t):
        iface[m.group(1)] = set(re.findall(r"^\t+(?:default\s+)?[\w<>\[\], ?]+\s+(\w+)\s*\([^)]*\)\s*(?:;|\{)", t[m.end():], re.M))
for f in files("backend/*.java"):
    lines = open(f, encoding="utf-8").read().splitlines(); t = code(f)
    supers = set(re.findall(r"\b(?:implements|extends)\s+([\w<>, .]+?)\s*\{", t))
    names = {"equals", "hashCode", "toString"}
    for s in supers:
        for n in re.findall(r"\b([A-Z]\w*)", s): names |= iface.get(n, set())
    rec = re.search(r"\brecord\s+\w+\s*\(([^)]*)\)", t)
    if rec: names |= set(re.findall(r"(\w+)\s*(?:,|$)", rec.group(1).strip()))
    for i, l in enumerate(lines):
        m = re.match(r"\s+public\s+(?!static|class|record|interface|enum)[\w<>\[\], ?]+\s+(\w+)\s*\(", l)
        if m and m.group(1) in names and "@Override" not in "\n".join(lines[max(0, i - 3):i]):
            bad.append(f"{f}:{i + 1}")
print(len(bad)); print("\n".join(bad))
PY
```

#### M-6

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
empty = []; noted = []
for f in files("backend/*.java"):
    t = open(f, encoding="utf-8").read()
    for m in re.finditer(r"catch\s*\([^)]*\)\s*\{([^{}]*)\}", t):
        at = f"{f}:{t[:m.start()].count(chr(10)) + 1}"
        if not m.group(1).strip(): empty.append(at)
        elif not T.sub("", m.group(1)).strip(): noted.append(at)  # 주석으로 이유만 적은 것 — 규칙이 허용
print("empty", len(empty), empty, "comment-only", len(noted), noted)
PY
```

#### M-7

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
fld = []; par = []; nul = []
for f in files("backend/*.java"):
    t = code(f)
    at = lambda m: f"{f}:{t[:m.start()].count(chr(10)) + 1}"
    fld += [at(m) for m in re.finditer(r"^\t(?:private|protected|public)\s+(?:static\s+)?(?:final\s+)?Optional<[^;()]*>\s+\w+\s*(=[^;]*)?;", t, re.M)]
    par += [at(m) for m in re.finditer(r"\(([^()]*\bOptional<[^()]*)\)\s*(?:throws [\w., ]+)?\{", t)]
    for m in re.finditer(r"Optional<[^>]*(?:<[^>]*>)?>\s+\w+\s*\([^)]*\)\s*\{", t):
        d = 0
        for k in range(m.end() - 1, len(t)):
            d += (t[k] == "{") - (t[k] == "}")
            if d == 0: break
        if re.search(r"return\s+null\s*;", t[m.end():k]): nul.append(at(m))
print("field", len(fld), "param", len(par), "return-null", len(nul)); print(fld, par, nul)
PY
```

#### M-8

최상위 타입 설명은 저장소 결정(YAML 머리·설계 메모)이라 세지 않고 참고로만 찍는다. 재정의 메서드는 규칙이 뺀다.

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
nt = tt = nm = tm = acc = nc = tc = 0; mf = set()
for f in files("backend/src/main/*.java"):
    lines = open(f, encoding="utf-8").read().splitlines()
    for i, l in enumerate(lines):
        top = re.match(r"public\s+(?:final\s+|abstract\s+|sealed\s+)*(class|interface|enum|record)\b", l)
        meth = re.match(r"\s+public\s+(?!class|interface|enum|record)[\w<>\[\], ?]+\s+(\w+)\s*\(", l)
        ctor = re.match(r"\s+public\s+([A-Z]\w*)\s*\(", l)
        if not (top or meth or ctor) or (meth and "@Override" in "\n".join(lines[max(0, i - 3):i])): continue
        j = i - 1
        while j >= 0 and (lines[j].strip().startswith("@") or not lines[j].strip()): j -= 1
        doc = j >= 0 and lines[j].strip().endswith("*/") and "/**" in "\n".join(lines[max(0, j - 40):j + 1])
        if top: tt += 1; nt += not doc
        elif ctor: tc += 1; nc += not doc
        else:
            tm += 1
            if not doc:
                nm += 1; mf.add(f); acc += bool(re.fullmatch(r"(get|is)[A-Z]\w*", meth.group(1)))
print("methods", nm, "of", tm, "in", len(mf), "files", "accessors", acc, "| ctors", nc, "of", tc, "| types(결정)", nt, "of", tt)
PY
```

#### M-9

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
names = []
for f in files("backend/src/main/*Repository.java"):
    L = code(f).splitlines()
    for i, l in enumerate(L):
        m = re.match(r"\s+[\w<>\[\], ?]+\s+((?:find|exists|count|delete|read|get|query|search|stream|remove)\w*?By\w+)\s*\(", l)
        j = i
        while j > 0 and L[j - 1].strip().startswith(("@", '"', "+", ")")): j -= 1
        if m and not any(x.strip().startswith("@Query") for x in L[j:i]): names.append(m.group(1))  # @Query 가 붙은 것은 파생이 아니다
long = [n for n in names if len(re.findall(r"[A-Z]", n)) > 8]  # 낱말 9개 넘는 이름
print(len(names), "derived", len(long), "long", long)
PY
```

#### M-10

인터페이스에 선언한 메서드(@Query·파생·default) 가운데 트랜잭션 설정이 없는 것. 물려받은 CRUD 는 SimpleJpaRepository 설정을 쓰니 세지 않는다.

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
rd = []; wr = []; lk = []; tot = 0; fs = set()
for f in files("backend/src/main/*Repository.java"):
    L = code(f).splitlines()
    if not re.search(r"\binterface\s+\w+\s+extends\s+[^{]*Repository\b", "\n".join(L)): continue  # Spring Data 저장소만
    if any(l.startswith("@Transactional") for l in L): continue  # 인터페이스 전체에 걸었다
    for i, l in enumerate(L):
        if not re.match(r"\t(?:default\s+)?[\w<>\[\], ?]+\s+\w+\s*\(", l) or re.match(r"\t(record|class|enum|interface)\s", l): continue
        j = i
        while j > 0 and L[j - 1].strip().startswith(("@", '"', "+", ")")) or (j > 0 and L[j - 1].strip() == '""'): j -= 1
        ann = [x.strip() for x in L[j:i]]
        tot += 1
        if any(a.startswith("@Transactional") for a in ann): continue
        at = f"{f}:{i + 1}"; fs.add(f)
        if any(a.startswith("@Modifying") for a in ann): wr.append(at)
        elif any(a.startswith("@Lock") for a in ann) or re.search(r"For(Update|Share)", l): lk.append(at)
        else: rd.append(at)
print("no-tx read", len(rd), "lock", len(lk), "write", len(wr), "of", tot, "declared, files", len(fs)); print("\n".join(rd + lk + wr))
PY
```

#### M-11

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
bad = []; tot = 0
for f in files("backend/src/main/*.java"):
    t = code(f)
    if not re.search(r"@(Rest)?Controller\b", t): continue
    for m in re.finditer(r"@(RequestBody|ModelAttribute|RequestPart)\b[^,)]*", t):
        tot += 1
        if not re.search(r"@(Valid|Validated)\b", t[max(0, m.start() - 60):m.end()]): bad.append(f"{f}:{t[:m.start()].count(chr(10)) + 1}")
print(len(bad), "of", tot, bad)
PY
```

#### M-12

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
CON = r"@(NotNull|NotBlank|NotEmpty|Size|Min|Max|Pattern|Email|Positive|PositiveOrZero|Negative|Past|Future|Valid|Digits|DecimalMin|DecimalMax)\b"
bad = []
for f in files("backend/src/main/*.java"):
    t = code(f)
    if re.search(r"@(Rest)?Controller\b", t) or re.search(r"^@Validated", t, re.M): continue
    for m in re.finditer(r"\b\w+\s*\(", t):  # 괄호 깊이를 따라가 인자 목록 전체를 본다(@Size(max = …) 같은 괄호 포함), 레코드 머리는 뺀다
        d = 0
        for k in range(m.end() - 1, len(t)):
            d += (t[k] == "(") - (t[k] == ")")
            if d == 0: break
        if not re.search(r"\brecord\s+$", t[max(0, m.start() - 8):m.start()]) and re.match(r"\s*(?:throws [\w., ]+)?\{", t[k + 1:]) and re.search(CON, t[m.end():k]):
            bad.append(f); break
print(len(bad), bad)
PY
```

#### M-13

```bash
python3 - <<'PY'
import json, re, urllib.request
get = lambda u: urllib.request.urlopen(u, timeout=20).read().decode()
v = [x["version"] for x in json.loads(get("https://services.gradle.org/versions/all"))
     if not (x["snapshot"] or x["nightly"] or x["broken"] or x["rcFor"] or x["milestoneFor"])]
key = lambda s: [int(p) for p in re.findall(r"\d+", s)]
print("gradle", re.search(r"gradle-([\d.]+)-bin", open("backend/gradle/wrapper/gradle-wrapper.properties").read()).group(1),
      "latest 9.x", max((x for x in v if x.startswith("9.")), key=key))
build = open("backend/build.gradle.kts").read()
for pid, now in re.findall(r'id\("([\w.-]+)"\) version "([^"]+)"', build):
    meta = get(f"https://plugins.gradle.org/m2/{pid.replace('.', '/')}/{pid}.gradle.plugin/maven-metadata.xml")
    line = ".".join(now.split(".")[:2]) + "."  # 같은 메이저·마이너 줄의 최신
    same = [x for x in re.findall(r"<version>([\d.]+)</version>", meta) if x.startswith(line)]
    print(pid, now, "latest-in-line", max(same, key=key), "latest", re.search(r"<release>([^<]+)", meta).group(1))
PY
```

#### M-14

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
vs = sorted(int(re.match(r"V(\d+)__", f.split("/")[-1]).group(1)) for f in files("backend/src/main/resources/db/migration/*.sql"))
print(len(vs), "files", "gaps", sorted(set(range(1, vs[-1] + 1)) - set(vs)), "dups", len(vs) - len(set(vs)))
PY
```

#### M-15

```bash
python3 - <<'PY'
import re, subprocess
T = re.compile(r'"""[\s\S]*?"""|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])+\'|/\*[\s\S]*?\*/|//[^\n]*')
def code(f):  # 주석·문자열 글자를 지우고 줄 번호는 남긴다
    return T.sub(lambda m: ("" if m.group(0)[0] == "/" else '""') + "\n" * m.group(0).count("\n"), open(f, encoding="utf-8").read())
def files(p):
    return subprocess.run(["git", "ls-files", p], capture_output=True, text=True).stdout.split()
pub = []; priv = []; tryfail = []; expected = 0; aj = 0
for f in files("backend/src/test/*.java"):
    t = code(f)
    if not re.search(r"@(Test|ParameterizedTest|RepeatedTest|TestFactory)\b", t): continue
    at = lambda m: f"{f}:{t[:m.start()].count(chr(10)) + 1}"
    pub += [at(m) for m in re.finditer(r"^public\s+(?:final\s+)?class", t, re.M)]
    for m in re.finditer(r"@(Test|ParameterizedTest|RepeatedTest|TestFactory|BeforeEach|AfterEach|BeforeAll|AfterAll)\b[^\n]*\n(?:\s*@[^\n]*\n)*\s*(public|private)\s", t):
        (pub if m.group(2) == "public" else priv).append(at(m))
    tryfail += [at(m) for m in re.finditer(r"\btry\s*\{([^{}]*)\}\s*catch", t) if re.search(r"\bfail\s*\(", m.group(1))]
    expected += len(re.findall(r"@Test\s*\(\s*expected", t))
    aj += len(re.findall(r"\b(assertThrows\w*|assertThatThrownBy|assertThatExceptionOfType|catchThrowable\w*)\s*\(", t))
print("JU-1 public", len(pub), "private", len(priv), "| JU-2 try-fail", len(tryfail), "expected", expected, "asserts", aj)
PY
```

### 리팩토링 후보 단위

우선순위는 셸·Make 절과 같다(1 = 먼저, 3 = 나중). 백엔드 단위 ID 는 `B` 로 시작한다. 결정 단위(B5·B6·B7)는 코드를 바꾸지 않고 저장소 결정을 남겨 관례 문서의 "저장소 결정과 부딪히는 관례"에 올린다 — 결정이 관례를 따르기로 하면 그때 리팩토링 단위를 새로 연다(B5 를 관례대로 정하면 파일 370 개 안팎이라 패키지별로 나눈다).

| 단위 | 하는 일 | 규칙 | 예상 파일 수 | 지킬 테스트 | 위험 | 우선순위 |
|---|---|---|---|---|---|---|
| B1 | 선언 메서드의 트랜잭션: 선언 메서드가 있는 저장소 10 개에 읽기 기본 `@Transactional(readOnly = true)` 를 걸고, 잠금 조회 6·`@Modifying` 쓰기 3 에는 읽기-쓰기 `@Transactional` 을 메서드에 단다 | JPA-3 | 10 | `backend/src/test/java/com/example/board/admin/AdminRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/attachment/AttachmentRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/post/PostRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/comment/CommentRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/category/CategoryRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/user/AccountRepositoriesJpaTest.java`, `backend/src/test/java/com/example/board/auth/RefreshTest.java`, `backend/src/test/java/com/example/board/auth/phone/OtpChallengeLifecycleTest.java`, `backend/src/test/java/com/example/board/auth/LoginSuspensionRaceTest.java`, `backend/src/test/java/com/example/board/post/PostLikeVisibilityLockTest.java`, `backend/src/test/java/com/example/board/post/PostConcurrentModificationTest.java`, `backend/src/test/java/com/example/board/attachment/OrphanAttachmentCleanupRaceTest.java` | 중간 | 1 |
| B2-1 | 보안 쪽 자기 키(`app.security.cookie-secure` 2 곳·`app.client-ip.header`)를 `@ConfigurationProperties` 로 모아 주입한다 — 접두어가 달라 레코드 둘이거나 `app` 아래 중첩 레코드 | SB-3 | 6 | `backend/src/test/java/com/example/board/post/ViewerKeysTest.java`, `backend/src/test/java/com/example/board/security/ClientIpResolverTest.java`, `backend/src/test/java/com/example/board/security/CsrfTest.java` | 중간 | 2 |
| B2-2 | 나머지 자기 키(`app.admin.email`·`app.public-base-url`·`app.request.max-body-size`·`app.db.lock-timeout`)를 같은 방식으로 | SB-3 | 6 | `backend/src/test/java/com/example/board/auth/AdminBootstrapTest.java`, `backend/src/test/java/com/example/board/common/RequestBodyLimitTest.java`, `backend/src/test/java/com/example/board/auth/oauth/OAuth2LoginTest.java`, `backend/src/test/java/com/example/board/common/MigrationJobTest.java` | 중간 | 2 |
| B3 | PostgreSQL 이미지 이름을 `TestcontainersConfiguration` 의 상수 하나로 모으고 JPA 테스트 3 개와 슬라이스 설정 `BoardJpaSliceConfiguration` 이 그것을 쓴다 | TC-1 | 5 | `backend/src/test/java/com/example/board/admin/AdminRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/attachment/AttachmentRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/user/AccountRepositoriesJpaTest.java`, `backend/src/test/java/com/example/board/post/PostRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/category/CategoryRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/comment/CommentRepositoryJpaTest.java`, `backend/src/test/java/com/example/board/support/IntegrationTestSupportTest.java` | 낮음 | 1 |
| B4 | Gradle 9.7.1 → 9.9.x(래퍼 4 파일), Boot 플러그인 4.1.1 → 4.1 줄 최신, sonarqube 플러그인 7.5 → 7.6, 관례 문서의 판 목록·`docs.gradle.org/9.7.1` 링크 | GR-3 | 6 | `scripts/test/sonar_test.sh`, `scripts/test/repo_test.sh`, `scripts/test/conventions_test.sh`, `backend/src/test/java/com/example/board/HealthEndpointTest.java` | 중간 | 2 |
| B5 | 결정: 포맷 — 탭 들여쓰기·여러 import 묶음·100자 줄을 관례(Google)대로 바꿀지(거의 모든 파일), Spring 쪽 모양을 저장소 결정으로 남길지 | JV-3, JV-4, JV-5 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 1 |
| B6 | 결정: 예외 범위 — public 메서드 Javadoc 을 어디까지 요구할지(207 개, 접근자 93 과 생성자 69 를 뺄지), `logout` 의 선택 본문을 검증할지 | JV-10, BV-1 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 1 |
| B7 | 결정: 빌드 구성 — 버전 카탈로그를 들일지(파일 하나 더, 판 12 줄을 옮긴다), `repositories` 를 settings 로 옮길지(그 API 는 incubating), 설정 단계의 `getOrElse`·`orNull` 4 곳을 `Provider` 로 이을지(`isEnabled` 처럼 못 잇는 곳은 결정으로) | GR-4, GR-5, GR-7 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 3 |

위험 `중간` 인 단위는 동작이 바뀔 수 있는 곳이 있다.
- B1: 인터페이스에 건 `readOnly` 가 물려받은 `save`·`delete` 에도 걸리는지 먼저 확인한다(걸린다면 읽기 메서드마다 단다). 잠금 조회(`findForUpdate…`·`findForShareById`·네이티브 `lockStatusForShare`)가 `readOnly` 를 물려받으면, 트랜잭션 밖에서 불렸을 때 연결이 읽기 전용이 되고 PostgreSQL 은 읽기 전용 트랜잭션의 `SELECT … FOR UPDATE/SHARE` 를 거절한다 — 그래서 잠금 조회에는 읽기-쓰기 `@Transactional` 을 따로 단다(지금은 부르는 곳이 모두 트랜잭션 안이라 안전하다). `readOnly` 트랜잭션은 Hibernate 가 플러시하지 않으니, 읽기 메서드 안에서 엔티티를 바꾸는 곳이 있으면 저장되지 않는다.
- B2: 키 이름은 그대로 두고 받는 쪽만 바꾼다 — `@IntegrationTest` 의 속성 덮어쓰기(`app.admin.email` 등)가 같은 키로 계속 먹는지 본다. 레코드는 필드 기본값을 못 가지니 기본값(`:false`·`:64KB` 등)은 생성자 바인딩의 `@DefaultValue` 로 옮긴다. 지금 기본값 없는 `${app.public-base-url}`·`${app.db.lock-timeout}` 은 값이 없으면 기동이 실패하는데, 레코드는 조용히 `null` 로 묶으니 `@Validated` + `@NotBlank` 로 같은 동작을 지킨다.
- B4: Gradle 마이너 판은 폐기 경고가 오류로 바뀔 수 있고 래퍼 jar 가 바뀐다. make test 에 걸리지 않는 pitest(`make test-mutation`)·jacoco(`make test-coverage`) 플러그인 호환도 따로 돌려 본다. Boot 패치 판은 의존성 판 묶음(BOM)이 같이 오른다 — 계약 테스트(`contract/openapi.json`)와 springdoc 3.2.0 의 Boot 4.1 줄 맞춤(`build.gradle.kts` 주석)을 다시 본다.

단위마다 지킬 테스트에 더해 make test(VM) 전체가 녹색이어야 한다.

### 새 도구 제안

백엔드 영역에서 어림 스크립트로만 잰 규칙을 기계로 재는 도구 둘이다. 저장소에는 도구 설정 파일도, `build.gradle.kts` 의 품질 도구 플러그인도 더하지 않았다(이번 측정은 도구 없이 스크립트로 쟀다). 도입은 유저가 정한다.

| 도구 | 왜 (Why) | 어떻게 (How) | 확인 (Verify) | 한계 (Limit) | 규칙 |
|---|---|---|---|---|---|
| Checkstyle(내장 `google_checks.xml`) | import 순서(JV-3)·중괄호(JV-6)·줄 길이(JV-5)를 지금은 어림 파이썬으로만 잰다 — 여러 줄 조건·텍스트 블록에서 놓칠 수 있다 | Gradle 플러그인을 더하지 않고, 판을 고정한 `checkstyle-<판>-all.jar` 를 VM 에서 `java -jar … -c /google_checks.xml backend/src` 로 임시 실행(설정은 jar 안 내장 파일). In: `*.java` → Out: 위반 목록 | 일부러 넣은 표본(중괄호 없는 `if`·순서가 어긋난 import·100자 넘는 줄)을 잡는지 — 어림 스크립트와 수를 견주려면 제외 조건(탭 폭·URL 줄)을 먼저 맞춘다 · 내장 설정의 심각도는 경고라 위반이 있어도 종료 코드가 0 일 수 있어, 종료 코드가 아니라 `[WARN]` 줄 수로 본다 | 내장 설정은 탭·import 묶음에서 거의 모든 파일에 경고를 낸다 — B5 결정 뒤 고른 규칙만 켜야 하는데, 설정 파일을 저장소에 두지 않으려면 임시 파일로 넘겨야 한다 · jar 내려받기는 유저 승인 | JV-3, JV-5, JV-6 |
| Error Prone(`MissingOverride` 만) | `@Override` 빠짐(JV-7)은 `equals`·`hashCode`·`toString` 만 어림으로 봤다 — 인터페이스 구현 메서드는 컴파일러가 아는 정보가 있어야 잰다 | javac 플러그인으로 `-XepDisableAllChecks -Xep:MissingOverride:WARN` 만 켠 임시 컴파일(VM, 빌드 파일은 그대로 — 옵션은 `/tmp` 의 init 스크립트로). In: main·test 소스 → Out: 경고 목록 | 일부러 `@Override` 를 뺀 표본 클래스를 잡는지, 경고 수 | JDK 25 와 맞는 판을 골라야 하고 `--add-exports` 옵션이 길다 · 한 번 도는 컴파일 시간이 는다 · 내려받기는 유저 승인 | JV-7 |

추천: 지금은 들이지 않는다. Checkstyle 은 B5 포맷 결정 뒤, 관례대로 바꾸기로 했을 때 고른 규칙만 켜서 다시 본다. Error Prone 은 JV-7 을 실제로 재야 할 때 임시 실행 한 번(내려받기 유저 승인)으로 충분하다.

## 프론트

잰 날: 2026-12-27, 커밋 `0d73969`(TASK-90 In Progress) 위. 대상: 추적 `frontend/src` 의 `*.tsx` 95·`*.ts` 47(만든 파일 `api-schema.gen.ts` 는 뺐다 — M-1 이 읽는 범위)과 `frontend/e2e`·설정 파일(이쪽의 `!`·순번 key 는 따로 봐 0), 설정 파일(`eslint.config.mjs`·`tsconfig.json`·`vitest.config.mts`·`globals.css`). 도구는 새로 설치하지 않고 저장소에 있는 ESLint(저장소 설정 그대로, `npx --no-install`)·TypeScript 컴파일러 API(`frontend/node_modules/typescript` 로 구문 트리를 읽는 어림 스크립트)·`git grep` 으로 쟀다 — 그래서 `frontend/node_modules` 가 있어야 한다(`make test` 가 `npm ci` 로 만든다). ESLint 는 이 규칙들 밖에서 경고 5(`a11y-axe.test.tsx` 의 일부러 틀린 `<img>`)만 낸다. 결정 문서(관례 문서의 "저장소 결정과 부딪히는 관례" 행)가 있는 어긋남은 격차로 세지 않고 칸에 적어만 둔다(NX-3·PW-3, TL-1 의 E2E 쪽). 사람 판단 규칙은 표본을 읽었다(RE-6) — 도구로 셀 수 있는 꼴(TS-5·TL-2·VT-3·TW-2)은 센 뒤 하나씩 읽어 갈랐고, 판단으로 뺀 것은 격차 수에서 빼고 칸에 적었다.

ESLint 는 지금 `make test` 에도 CI 에도 돌지 않는다(`frontend-test` 는 vitest, CI 는 `npm run build` 만 — Next 16 의 build 는 린트하지 않는다). 그래서 ESLint 로 잰 '격차 없음'(NX-7·RE-2·RE-3·TS-2·TS-3)은 잰 때의 값이고 새 위반을 막는 장치는 없다 — `make test` 에 `npx eslint` 를 넣는 일은 설정 파일 없이 되지만 테스트 경로를 바꾸는 일이라 이 문서의 단위가 아니라 따로 카드로 연다(유저가 정한다).

### 격차

| ID | 격차 | 잰 방법 | 후보 |
|---|---|---|---|
| NX-1 | 격차 없음(`app/` 의 파일은 경로 파일(`page`·`layout`·`error`·`global-error`·`not-found`)과 같은 폴더에 둔 화면(`*-view.tsx`)·테스트·`globals.css`·`favicon.ico` 뿐 — `route` 파일 없음) | `git ls-files frontend/src/app` | 없음 |
| NX-2 | 격차 없음(저장소 방식은 한 가지다 — 경로마다 화면 `*-view.tsx` 만 `app/<경로>/` 에 같이 두고, 조각은 `src/components/<영역>`(board·admin·auth·ui)·`src/lib`·`src/hooks` 에 둔다. `app/` 에 화면·경로 파일 아닌 조각 0, 밑줄 폴더 0) | `git ls-files frontend/src/app \| grep -vE '\.test\.\|/page\.tsx$\|-view\.tsx$\|/(layout\|error\|global-error\|not-found)\.tsx$\|globals\.css\|favicon'` | 없음 |
| NX-3 | 격차 없음(대괄호 폴더 0 — 쿼리 파라미터 라우팅은 저장소 결정 decision-10, 관례 문서 NX-3 부딪힘 행) | `git ls-files frontend/src/app \| grep -c '\['` | 없음 |
| NX-4 | 4 파일(`'use client'` 39 파일 중 Hook·이벤트 핸들러가 없는 것 — 모두 shadcn 이 만든 `components/ui` 의 `alert-dialog`·`label`·`separator`·`tabs`. 셋은 Base UI 부품을 감싸는데 Base UI 파일이 스스로 `'use client'` 를 달고 있어 감싸는 쪽엔 없어도 되고, `label` 은 `<label>` 만 그린다) | 명령 M-1 | F4 |
| NX-5 | 격차 없음(`process.env` 는 빌드 설정 `next.config.ts`(`BACKEND_URL`, 서버 쪽)와 테스트 도우미에만 — 브라우저 코드는 환경 변수를 읽지 않는다) | `git grep -n 'process\.env' -- frontend/src frontend/next.config.ts` | 없음 |
| NX-6 | 격차 없음(`app/error.tsx`·`app/global-error.tsx` 가 있다 — 경로 조각마다 따로 두지 않고 루트 하나가 받는다) | `git ls-files frontend/src/app \| grep -E '(global-)?error\.tsx$'` | 없음 |
| NX-7 | 격차 없음(`@next/next/no-html-link-for-pages` 위반 0 — 앱 안 경로는 `<Link>`, `<a>` 는 첨부·백엔드 OAuth 처럼 페이지째 옮기는 곳뿐) | 명령 M-2 | 없음 |
| NX-8 | 격차 없음(`useSearchParams` 를 쓰는 화면 8 개와 `useCurrentPath` 를 쓰는 배너가 모두 `<Suspense>` 안 — 9 개 `page.tsx` 가 화면을, `layout.tsx` 가 `SessionExpiredBanner` 를 감싼다 — 명령은 `<Suspense` 수만 세고, 감싸는지는 읽어서 봤다) | `git grep -c '<Suspense' -- 'frontend/src/app/*page.tsx' frontend/src/app/layout.tsx` | 없음 |
| RE-1 | 격차 없음(Hook 을 부르고 JSX 를 돌려주는 소문자 함수 0 — 어림: JSX 없는 컴포넌트는 못 본다) | 명령 M-1 | 없음 |
| RE-2 | 격차 없음(`react-hooks/rules-of-hooks` 위반 0) | 명령 M-2 | 없음 |
| RE-3 | 격차 없음(`react-hooks/purity`·`immutability`·`globals` 위반 0 — 이 규칙들이 못 보는 꼴은 재지 않았다) | 명령 M-2 | 없음 |
| RE-4 | 격차 없음(대문자 함수를 직접 부르는 곳 0 — `layout.tsx` 의 `Geist(…)` 는 next/font 로더라 뺐다 · 뒷부분 'Hook 을 값처럼 넘기지 않는다' 는 M-1 이 재지 않아 `git grep` 으로 따로 봐 0) | 명령 M-1 | 없음 |
| RE-5 | 1 곳(`components/board/post-editor.tsx:724` `<li key={index}>` — 폼 칸에 없는 필드 오류 목록. 서로 다른 필드가 같은 메시지를 낼 수 있어 메시지는 key 로 못 쓴다) | `git grep -nE 'key=\{(i\|idx\|index\|n)\}\|key=\{Math' -- frontend/src` | F1 |
| RE-6 | 1 곳(화면 코드 Effect 17 개(12 파일)를 모두 읽었다 — `pager.tsx:41` 만 렌더에서 아는 '쪽 범위 밖' 을 Effect 에서 부모 `onChange(last)` 로 알린다. 나머지 16 개는 URL 바꾸기·정리, 캐시 세기, 업로드 끊기, 포커스, `fetchMe`·`sessionStorage`, `console` 기록, 타이머·`pagehide`·`beforeunload`·문서 클릭처럼 바깥 시스템과 맞추는 것이다. `react-hooks/set-state-in-effect` 위반 0) | 표본: `frontend/src/components/admin/pager.tsx`, `frontend/src/app/post-list-view.tsx`, `frontend/src/components/guards.tsx`, `frontend/src/components/board/post-editor.tsx`, `frontend/src/components/auth/phone-otp-form.tsx`, `frontend/src/app/account/account-view.tsx`, `frontend/src/app/auth/callback/callback-view.tsx`, `frontend/src/app/error.tsx`, `frontend/src/app/global-error.tsx`, `frontend/src/hooks/use-countdown.ts`, `frontend/src/hooks/use-draft-autosave.ts`, `frontend/src/hooks/use-leave-guard.ts` | F2 |
| RE-7 | 격차 없음(`use` 로 시작하는데 Hook 을 안 부르는 함수 0, Hook 을 부르는 소문자 함수가 `use` 로 시작하지 않는 곳 0) | 명령 M-1 | 없음 |
| TS-1 | 격차 없음(`frontend/tsconfig.json` 에 `"strict": true`) | `grep -n '"strict"' frontend/tsconfig.json` | 없음 |
| TS-2 | 격차 없음(`@typescript-eslint/no-explicit-any` 위반 0 — 만든 파일 `api-schema.gen.ts` 는 린트에서 빠져 있어 세지 않았다) | 명령 M-2 | 없음 |
| TS-3 | 격차 없음(`@typescript-eslint/no-wrapper-object-types` 위반 0) | 명령 M-2 | 없음 |
| TS-4 | 격차 없음(`=> any` 0) | `git grep -nE '=>[[:space:]]*any\b' -- frontend/src` | 없음 |
| TS-5 | 격차 없음(`!` 21 곳 — 화면·lib 3 곳(`post-editor.tsx:696` 확인 대기 항목의 `confirmId`, `board-query.ts:51` 한 글자의 `codePointAt(0)`, `uploads.ts:156` `signal` 이 있을 때만 거는 abort 처리기)은 읽어서 값이 있는 자리임을 확인했고, 테스트 18 곳은 방금 찾은 요소·응답) | 명령 M-1 | 없음 |
| TW-1 | 격차 없음(`className` 템플릿 글자에서 클래스 이름을 잇는 곳 0 — 조건은 `cn(…)` 에 완전한 이름으로 넘긴다) | 명령 M-1 | 없음 |
| TW-2 | 11 묶음(M-3 이 찾은 15 묶음 — 클래스 넷 이상의 같은 `className` 이 두 파일 이상 — 가운데 모양이 같은 것: 화면 바깥 틀 3 꼴(`page.tsx` 9 개), 오류 화면 3 개의 틀·링크 2, 배너 3 개의 안쪽 틀 1, 관리 탭의 빈 목록 글 1·날짜 칸 1, 네이티브 `<select>` 모양 1(`post-list-view.tsx`·`users-tab.tsx`), 글 목록 페이저가 `admin/pager.tsx` 의 틀을 되풀이하는 2. 뺀 4 묶음은 배치만 같은 `flex …` 조합) | 명령 M-3 | F3-1, F3-2, F3-3, F3-4 |
| TW-3 | 격차 없음(`globals.css` 에 `@theme` 이 있고, 임의 색 값(`bg-[#…]` 등) 0) | `git grep -nE '(bg\|text\|border\|ring\|fill\|stroke)-\[(#\|rgb\|hsl\|oklch)' -- frontend/src` | 없음 |
| TW-4 | 격차 없음(inline `style` 0 — 동적 출처에서 오는 모양 값이 없다) | `git grep -n 'style={{' -- frontend/src` | 없음 |
| TW-5 | 250 곳(화면 코드에서 클래스가 둘 이상인 `className="…"` 글자 — 순서가 틀릴 수 있는 곳의 상한이다. 정렬 도구가 없어 실제로 틀린 곳은 재지 못했다(맨눈 반례: `layout.tsx` 의 `min-h-full flex flex-col`). `cn(…)`·`cva(…)` 안의 글자(38 호출, 대부분 `components/ui`)는 세지 않았다 — 새 도구 제안) | `git grep -hoE 'className="[^"]+"' -- 'frontend/src/*.tsx' ':!*.test.tsx' \| awk 'NF > 1' \| wc -l` | F6 |
| ES-1 | 격차 없음(`frontend/eslint.config.mjs` 하나, 옛 `.eslintrc*` 0) | `git ls-files frontend \| grep -E 'eslint\.config\.\|\.eslintrc'` | 없음 |
| ES-2 | 2 곳(`@next/next/no-img-element` 를 끄는 줄에 `--` 이유가 없다 — `posts/view/post-detail-view.tsx:118`·`board/post-editor.tsx:669`, 정적 export 라 `next/image` 최적화를 못 쓰는 것이 이유) | `git grep -n 'eslint-disable' -- frontend/src frontend/e2e` | F1 |
| TQ-1 | 격차 없음(쿼리 키는 모두 맨 위가 배열 — `lib/query.ts` 의 `queryKeys`·`SESSION_LOST_NOTICES_KEY`·`LOGGED_OUT_KEY`·`SESSION_EXPIRED_KEY` 를 쓰거나 바로 적은 배열(`post-editor.tsx:279` `["tags"]` 등). M-1 은 배열이 아닌 키만 찾는다) | 명령 M-1 | 없음 |
| TQ-2 | 격차 없음(`useQuery` 11 곳의 `queryFn` 이 쓰는 바뀌는 값(`query`·`id`·`page`·`postId`)이 모두 키에 있다 — `tags("")` 는 고정 `limit: 20` 만 쓴다) | `git grep -n -B1 -A1 'queryFn' -- frontend/src ':!*.test.*'` | 없음 |
| VT-1 | 격차 없음(vitest·Playwright 를 import 하는 파일 중 `*.test.*`·`*.spec.*` 가 아닌 것은 도우미 5 개(`src/test/*` 4·`e2e/helpers.ts`)뿐 — 프로젝트별 `include` 는 [테스트 경계 지도](test-boundaries.md)가 정한다) | `bash -c 'git ls-files frontend/src frontend/e2e \| grep -E "\.tsx?$" \| xargs grep -lE "from .(vitest\|@playwright/test)." \| grep -vE "\.(test\|spec)\.tsx?$"'` | 없음 |
| VT-2 | 격차 없음(테스트 파일 62 개가 모두 `vitest` 에서 import 한다 — `globals: false` 라 없으면 돌지도 않는다) | `bash -c 'for f in $(git ls-files "frontend/src/*.test.*"); do grep -q "from \"vitest\"" "$f" \|\| echo "$f"; done'` | 없음 |
| VT-3 | 1 곳(`vi.spyOn` 을 쓰는 16 파일 중 되돌리지 않는 3 파일의 6 곳 가운데 전역을 바꾸는 것 — `app/posts/post-prg.test.tsx:214` `window.confirm`. 나머지 5 곳은 테스트마다 새로 만든 `QueryClient`·`AbortController` 에 건다. 설정에 `restoreMocks` 없음. M-4 는 파일에 되돌림이 하나라도 있으면 넘기는데, `step-up.test.tsx:149·169·189`(`window.confirm`)·`admin-edges.test.tsx:251·270`(`console.warn`)은 테스트 끝에서만 되돌려 단언이 실패하면 모의가 다음 테스트로 남는다 — 이 5 곳은 칸에만 적고 F1 의 `afterEach` 정리로 함께 덮는다) | 명령 M-4 | F1 |
| TL-1 | 539 곳(vitest 테스트 30 파일의 `getByTestId`·`queryByTestId`·`findByTestId` — `ByRole` 은 281 곳. E2E 의 61 곳은 저장소 결정(관례 문서 TL-1 부딪힘 행)이라 세지 않았다) | `git grep -hoE '(get\|query\|find)(All)?ByTestId\(' -- 'frontend/src/*.test.*' \| wc -l` | F5 |
| TL-2 | 4 곳(`fireEvent` 14 곳(4 파일) 중 `user-event` 로 바꿀 수 있는 것 — `leave-guard.test.tsx:96·107·123·168` 은 링크 클릭의 반환값을 쓰지 않고 확인 창도 동기 모의다. 나머지 10 곳은 못 바꾼다: 같은 틱 연타·중복 제출(`post-prg`·`signup-session`), 막힌 버튼을 지나는 폼 제출(`step-up`·`post-prg:156`), 이벤트 반환값 확인(`leave-guard:90`)) | `git grep -n 'fireEvent\.' -- frontend/src` | F1 |
| PW-1 | 격차 없음(`locator(…)`·CSS·XPath 선택자 0 — `getByRole`·`getByLabel` 과 결정된 `getByTestId` 만) | `git grep -nE '\.locator\(\|waitForSelector\|page\.\$' -- frontend/e2e` | 없음 |
| PW-2 | 격차 없음(`expect(await ….isVisible())` 처럼 손으로 견주는 단언 0) | `git grep -nE 'expect\(await [^)]*\.(isVisible\|isHidden\|textContent\|innerText\|count)\(' -- frontend/e2e` | 없음 |
| PW-3 | 격차 없음(직렬 시나리오 한 흐름은 저장소 결정 — 관례 문서 PW-3 부딪힘 행, `test-boundaries.md` B9) | `grep -n 'serial' frontend/e2e/smoke.spec.ts` | 없음 |

### 잰 명령

저장소 루트에서 돈다. 수는 잰 커밋 `0d73969` 의 것이다. 표 안 명령의 `\|` 는 `|` 로 읽는다. M-1 은 구문 트리를 읽는 어림이라(이름·모양으로 가른다) 놓치는 꼴이 있을 수 있다.

#### M-1

```bash
node - <<'JS'
const ts = require(process.cwd() + "/frontend/node_modules/typescript");
const { execSync } = require("child_process");
const fs = require("fs");
const files = execSync("git ls-files 'frontend/src/*.ts' 'frontend/src/*.tsx'").toString().split("\n").filter((f) => f && !f.endsWith("api-schema.gen.ts"));
const hit = {};
const add = (k, v) => (hit[k] = hit[k] || []).push(v);
for (const f of files) {
  const text = fs.readFileSync(f, "utf8");
  const sf = ts.createSourceFile(f, text, ts.ScriptTarget.Latest, true, f.endsWith("x") ? ts.ScriptKind.TSX : ts.ScriptKind.TS);
  const test = /\.test\.|\/test\//.test(f);
  const at = (n) => `${f}:${sf.getLineAndCharacterOfPosition(n.getStart()).line + 1}`;
  let hooks = 0, handlers = 0;
  const visit = (n, fn) => {
    if (n.kind === ts.SyntaxKind.NonNullExpression) add(test ? "TS-5 테스트" : "TS-5 화면·lib", at(n));
    if (ts.isCallExpression(n)) {
      const e = n.expression, name = ts.isIdentifier(e) ? e.text : ts.isPropertyAccessExpression(e) ? e.name.text : "";
      if (/^use([A-Z0-9]|$)/.test(name)) { hooks++; if (fn) fn.hook = true; }
      // 대문자 함수를 직접 부른다 — 내장 생성자·next/font 로더(Geist)는 컴포넌트가 아니다
      if (ts.isIdentifier(e) && /^[A-Z][a-z]/.test(name) && !/^(Error|Object|Array|Number|String|Boolean|Promise|Date|Math|JSON|Set|Map|URL|URLSearchParams|Response|Headers|FormData|Blob|File|RegExp|Geist|Geist_Mono)$/.test(name)) add("RE-4", `${at(n)} ${name}(`);
    }
    if (!test && ts.isPropertyAssignment(n) && n.name.getText() === "queryKey" && !ts.isArrayLiteralExpression(n.initializer) && !/^(queryKeys\.|SESSION_LOST_NOTICES_KEY$|key$)/.test(n.initializer.getText())) add("TQ-1", at(n));
    if (ts.isJsxAttribute(n)) {
      if (/^on[A-Z]/.test(n.name.getText())) handlers++;
      if (n.name.getText() === "className" && n.initializer && ts.isJsxExpression(n.initializer)) {
        const walk = (x) => {
          if (ts.isTemplateExpression(x)) {
            const parts = [x.head.text, ...x.templateSpans.map((s) => s.literal.text)];
            if (parts.some((p, i) => (i < parts.length - 1 && /[\w-]$/.test(p)) || (i > 0 && /^[\w-]/.test(p)))) add("TW-1", at(x));
          }
          ts.forEachChild(x, walk);
        };
        walk(n.initializer);
      }
    }
    if ((ts.isFunctionDeclaration(n) || ts.isVariableDeclaration(n)) && n.name && ts.isIdentifier(n.name)) {
      const isFn = ts.isFunctionDeclaration(n) || (n.initializer && (ts.isArrowFunction(n.initializer) || ts.isFunctionExpression(n.initializer)));
      if (isFn) {
        const me = { hook: false, jsx: false };
        ts.forEachChild(n, (c) => visit(c, me));
        const name = n.name.text;
        if (!test && /^use[A-Z]/.test(name) && !me.hook) add("RE-7 use 인데 Hook 을 안 부른다", at(n));
        if (!test && /^[a-z]/.test(name) && !/^use[A-Z]/.test(name) && me.hook && !me.jsx && !(fn && fn.jsx)) add("RE-7 Hook 을 부르는데 use 가 아니다", `${at(n)} ${name}`);
        if (!test && /^[a-z]/.test(name) && me.jsx && me.hook) add("RE-1 소문자 컴포넌트", `${at(n)} ${name}`);
        if (fn) { fn.hook ||= me.hook; fn.jsx ||= me.jsx; }
        return;
      }
    }
    if (fn && (ts.isJsxElement(n) || ts.isJsxSelfClosingElement(n) || ts.isJsxFragment(n))) fn.jsx = true;
    ts.forEachChild(n, (c) => visit(c, fn));
  };
  visit(sf, null);
  if (!test && /^["']use client["'];?\s*$/m.test(text)) { add("NX-4 'use client' 파일", f); if (!hooks && !handlers) add("NX-4 Hook·이벤트 핸들러가 없는 'use client'", f); }
}
for (const k of ["NX-4 'use client' 파일", "NX-4 Hook·이벤트 핸들러가 없는 'use client'", "RE-1 소문자 컴포넌트", "RE-4", "RE-7 use 인데 Hook 을 안 부른다", "RE-7 Hook 을 부르는데 use 가 아니다", "TS-5 화면·lib", "TS-5 테스트", "TW-1", "TQ-1"]) {
  const v = hit[k] || [];
  console.log(`${k}: ${v.length}`);
  if (v.length && v.length <= 5) console.log("  " + v.join("\n  "));
}
JS
```

#### M-2

```bash
bash -c 'cd frontend && npx --no-install eslint src e2e -f json' | python3 -c '
import json, sys, collections
rules = ["@next/next/no-html-link-for-pages", "react-hooks/rules-of-hooks", "react-hooks/purity", "react-hooks/immutability", "react-hooks/globals",
         "react-hooks/set-state-in-effect", "react/jsx-key", "@typescript-eslint/no-explicit-any", "@typescript-eslint/no-wrapper-object-types"]
c = collections.Counter(m.get("ruleId") for f in json.load(sys.stdin) for m in f["messages"])
for r in rules: print(r, c.get(r, 0))
print("그 밖의 규칙:", {k: v for k, v in c.items() if k not in rules})'
```

#### M-3

```bash
python3 - <<'PY'
import re, subprocess, collections
fs = [f for f in subprocess.run(["git", "ls-files", "frontend/src/*.tsx"], capture_output=True, text=True).stdout.split() if ".test." not in f and "/test/" not in f]
seen = collections.defaultdict(set)
for f in fs:
    for m in re.finditer(r'className="([^"]+)"', open(f, encoding="utf-8").read()):
        if len(m.group(1).split()) >= 4: seen[m.group(1).strip()].add(f)  # 클래스 넷 이상인 같은 글자
dup = {c: s for c, s in seen.items() if len(s) >= 2}
print(len(dup))
for c, s in sorted(dup.items(), key=lambda x: -len(x[1])): print(len(s), c, "|", " ".join(sorted(s)))
PY
```

#### M-4

```bash
bash -c 'for f in $(git grep -l "vi\.spyOn" -- frontend/src); do grep -qE "restoreAllMocks|mockRestore|restoreMocks" "$f" || grep -n "vi\.spyOn" "$f" | sed "s#^#$f:#"; done'
```

### 리팩토링 후보 단위

우선순위는 셸·Make 절과 같다(1 = 먼저, 3 = 나중). 프론트 단위 ID 는 `F` 로 시작한다. 결정 단위(F4·F5·F6)는 코드를 바꾸지 않고 저장소 결정을 남겨 관례 문서의 "저장소 결정과 부딪히는 관례"에 올린다 — 결정이 관례를 따르기로 하면 그때 리팩토링 단위를 새로 연다.

| 단위 | 하는 일 | 규칙 | 예상 파일 수 | 지킬 테스트 | 위험 | 우선순위 |
|---|---|---|---|---|---|---|
| F1 | 작은 손질 넷: 폼 칸에 없는 필드 오류를 `[필드 키, 메시지]` 쌍으로 모아 key 를 필드 키로(RE-5), 이미지 규칙을 끄는 줄 2 곳에 `-- 정적 export 라 next/image 최적화 없음` 이유(ES-2 — 이 고침은 vitest 가 보지 않으니 M-2 와 `npx eslint --report-unused-disable-directives` 로 확인), 전역 모의(`window.confirm`·`console.warn`)를 `afterEach` 에서 되돌림(VT-3), `leave-guard` 의 반환값 안 쓰는 클릭 4 곳을 `userEvent` 로(TL-2) | RE-5, ES-2, VT-3, TL-2 | 6 | `frontend/src/app/posts/editor-errors.test.tsx`, `frontend/src/app/posts/view/post-detail.test.tsx`, `frontend/src/app/posts/post-prg.test.tsx`, `frontend/src/app/posts/leave-guard.test.tsx`, `frontend/src/components/step-up.test.tsx`, `frontend/src/app/admin/admin-edges.test.tsx` | 낮음 | 1 |
| F2 | 관리 페이저의 '쪽 범위 밖' 을 Effect 대신 렌더에서 맞춘다 — 쪽 상태(`useState`)를 가진 탭 셋이 렌더 중 `if (outOfRange) setPage(last)`(prop 이 바뀔 때 상태 맞추기)로 고치거나 페이저가 자른 쪽을 그린다 | RE-6 | 4 | `frontend/src/app/admin/admin.test.tsx`, `frontend/src/app/admin/admin-edges.test.tsx`, `frontend/src/components/a11y-axe.test.tsx` | 중간 | 2 |
| F3-1 | 화면 바깥 틀 컴포넌트: `page.tsx` 9 개의 세 꼴(`max-w-5xl … py-12`·`max-w-3xl … py-8`·`max-w-5xl … py-8`)을 `PageShell` 같은 컴포넌트 하나(폭·여백 props)로 | TW-2 | 10 | `frontend/src/app/page.test.tsx`, `frontend/src/app/admin/admin-guard.test.tsx`, `frontend/e2e/smoke.spec.ts` | 낮음 | 3 |
| F3-2 | 오류 화면 3 개(`error`·`global-error`·`not-found`)의 틀·링크와 배너 3 개(오프라인·세션 만료·step-up)의 안쪽 틀을 컴포넌트 둘로 | TW-2 | 8 | `frontend/src/app/error-pages.test.tsx`, `frontend/src/components/offline.test.tsx`, `frontend/src/components/session-expiry.test.tsx`, `frontend/src/components/step-up.test.tsx` | 낮음 | 3 |
| F3-3 | 관리 탭 4 개의 빈 목록 글·날짜 칸과 네이티브 `<select>` 모양(관리 사용자 탭·글 목록 정렬)을 작은 컴포넌트로 | TW-2 | 7 | `frontend/src/app/admin/admin.test.tsx`, `frontend/src/app/admin/admin-edges.test.tsx`, `frontend/src/app/post-list.test.tsx` | 낮음 | 3 |
| F3-4 | 글 목록 페이저(`post-list-view.tsx`, 링크로 쪽을 옮긴다)와 관리 페이저(`admin/pager.tsx`, `onChange`)의 같은 틀을 함께 쓰는 컴포넌트로 — 쪽 옮기는 방식은 각자 둔다 | TW-2 | 3 | `frontend/src/app/post-list.test.tsx`, `frontend/src/app/post-list-edges.test.tsx`, `frontend/src/app/admin/admin.test.tsx`, `frontend/src/components/a11y-axe.test.tsx` | 낮음 | 3 |
| F4 | 결정: shadcn 생성 파일 — `components/ui` 는 생성기 출력 그대로 두고(다시 만들면 `'use client'` 가 돌아온다) 관례 문서 NX-4 부딪힘 행에 올릴지, 손으로 지울지 | NX-4 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 3 |
| F5 | 결정: 화면 테스트의 찾기 — `data-testid` 이름 문서(docs/frontend.md)를 vitest 에도 기준으로 정할지(539 곳 그대로), `getByRole` 쪽으로 옮길지(그러면 파일 30 개라 화면 묶음별로 단위를 새로 연다) | TL-1 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 1 |
| F6 | 결정: Tailwind 클래스 순서 — 아래 도구 제안(prettier-plugin-tailwindcss)을 들여 한 번에 정렬할지, 순서를 관례에서 빼고 사람 판단으로 둘지 | TW-5 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 3 |

위험 `중간` 인 단위는 동작이 바뀔 수 있는 곳이 있다.
- F2: 처리·재조회로 결과가 줄어 지금 쪽이 범위 밖이 되면 마지막 쪽으로 옮기는 동작(TASK-33#3·#4, FE-33)과, `keepPreviousData` 로 이전 쪽 데이터를 보이는 동안은 옮기지 않는 조건을 그대로 지켜야 한다 — 탭의 쪽 값은 URL 이 아니라 `useState`(`actions-tab`·`posts-tab`·`users-tab`)라, 렌더 중에 맞추면 쿼리 키가 같은 렌더에서 따라가는지, 빈 목록(0건)에서 첫 쪽으로 가는지 테스트로 본다. 페이저 props 를 바꾸면 페이저를 직접 그리는 `a11y-axe.test.tsx` 가 먼저 깨진다.

위험 `낮음` 이어도 덮는 테스트가 얇은 단위: F3-1 의 `page.tsx` 9 개 중 vitest 로 그리는 것은 2 개(`page.test.tsx`·`admin-guard.test.tsx`)뿐이고 나머지는 E2E(`smoke.spec.ts`)와 `next build` 가 본다. F3-3 의 빈 목록 글 4 곳 중 테스트가 보는 것은 `admin-users-empty` 하나다.

단위마다 지킬 테스트에 더해 make test(VM) 전체가 녹색이어야 한다.

### 새 도구 제안

관례 문서가 `(제안)` 으로 적은 검사를 기계로 재는 도구 셋이다. 저장소에는 도구 설정 파일도, `package.json` 의 패키지도 더하지 않았다(conventions_test 가 본다). 도입은 유저가 정한다 — 모두 npm 패키지라 임시 실행에도 내려받기(유저 승인)가 든다.

| 도구 | 왜 (Why) | 어떻게 (How) | 확인 (Verify) | 한계 (Limit) | 규칙 |
|---|---|---|---|---|---|
| prettier-plugin-tailwindcss | 클래스 순서(TW-5)는 도구 없이 잴 수 없어 지금은 클래스가 둘 이상인 250 곳을 상한으로 센다 | Prettier 와 이 플러그인을 판을 고정해 VM 의 `/tmp/fe-tools` 에 `npm i` 로 받고, 설정 파일 없이 `prettier --check --plugin /tmp/fe-tools/node_modules/prettier-plugin-tailwindcss/dist/index.mjs --tailwind-stylesheet frontend/src/app/globals.css 'frontend/src/**/*.tsx'` 로 임시 실행(플러그인은 절대 경로로 — 이름으로 주면 현재 폴더 기준으로 찾는다). In: `*.tsx` → Out: 순서가 다른 파일 목록 | 순서를 일부러 섞은 표본 파일 하나가 목록에 나오고, 플러그인이 정렬한 파일은 다시 돌려도 안 나온다. `--tailwind-stylesheet` 를 빼면 `@theme` 의 사용자 색(`text-muted-foreground` 등)을 몰라 순서가 달라지는지도 본다 | Prettier 의 다른 포맷 규칙(따옴표·줄 바꿈)도 같이 보므로 순서만 보려면 그 차이를 걸러야 한다 — 저장소는 Prettier 를 안 써서 처음엔 거의 모든 파일이 나온다. `cn(…)`·`cva(…)` 안 글자는 `--tailwind-functions cn,cva` 없이는 안 본다. Tailwind v4 는 스타일시트를 줘야 사용자 테마를 안다 | TW-5 |
| @tanstack/eslint-plugin-query | 쿼리 함수가 쓰는 값이 키에 있는지(TQ-2)를 지금은 11 곳을 눈으로 봤다 — 쿼리가 늘면 놓친다 | 플러그인을 `frontend/` 에서 찾을 수 있게 VM 작업 사본에서만 `npm i --no-save @tanstack/eslint-plugin-query`(ESLint 는 명령줄 `--plugin` 을 현재 폴더 기준으로 찾는다), 저장소 설정을 끄고 `npx eslint --no-config-lookup --ext .ts,.tsx --parser @typescript-eslint/parser --plugin @tanstack/query --rule '@tanstack/query/exhaustive-deps: error' src/lib src/components` 로 임시 실행(설정을 끄면 TypeScript 파서도 빠져 `--parser` 가 있어야 구문을 읽는다). In: `src/lib`·`src/components` → Out: 위반 목록 | 키에서 `id` 를 뺀 표본에 위반이 나오고, 지금 코드는 0 이 나온다. 구문 해석 실패(fatal)가 0 인지도 본다 | 키를 `queryKeys.post(id)` 같은 함수로 만드는 저장소 꼴에서는 함수 인자를 따라가지 못해 놓치거나 잘못 잡을 수 있다(먼저 표본으로 본다). `--no-save` 라도 작업 사본의 `node_modules` 가 바뀌니 끝나면 `npm ci` 로 되돌린다 | TQ-2 |
| eslint-plugin-testing-library | `getByTestId`(TL-1)·`fireEvent`(TL-2)·`screen` 쓰기를 지금은 `git grep` 으로 센다 — 이유 있는 예외를 줄마다 가를 수 없다 | 같은 방식(`npm i --no-save`, `--no-config-lookup --ext .ts,.tsx --parser @typescript-eslint/parser`)으로 `--plugin testing-library --rule 'testing-library/prefer-user-event: error' --rule 'testing-library/prefer-screen-queries: error' --rule 'testing-library/no-node-access: error'` 만 켜 임시 실행. In: `src/**/*.test.tsx` → Out: 위반 목록 | 표본 테스트 하나에 `fireEvent.click` 을 넣으면 나오고, 빼면 0 | F5 결정 전에는 `getByTestId` 를 막는 규칙이 없다(우선순위는 권고) — TL-1 은 결정 문제라 도구가 답을 주지 않는다. `prefer-user-event` 는 같은 틱 연타처럼 못 바꾸는 10 곳도 잡으니 줄마다 끄는 주석이 든다 | TL-1, TL-2 |

추천: 지금은 들이지 않는다. prettier-plugin-tailwindcss 는 F6 에서 순서를 관례대로 맞추기로 했을 때, Prettier 를 들일지와 함께 정한다. 나머지 둘은 지금 격차가 없거나 적고(TQ-2 0·TL-2 4) 결정 문제라(TL-1) 임시 실행 한 번이면 충분하다.
