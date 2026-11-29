#!/usr/bin/env python3
# ---
# title: source_header_check
# description: 소스 헤더·본문 노트 표식·코드 불변을 source-header 도구 없이 검사하는 TASK-68 테스트 도우미
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# task: TASK-68
# created_date: '2026-11-21'
# updated_date: '2026-11-29'
# ---
"""소스 헤더(TASK-68) 검사 도우미. scripts/test/source_header_test.sh 가 부른다.

source-header 실행 파일은 맥(~/githubs/bin)에만 있고 개발 VM·CI 에는 없다. 그래서 대상 선택(.source-header.json 글롭),
헤더 추출, 표식·노트 규칙을 표준 라이브러리만으로 다시 구현한다. VM(Rocky 9)의 python3 는 3.9 라 그 문법만 쓴다.

대상 파일은 git 이 아는 파일(추적 + 추적 안 됐지만 무시되지 않은 새 파일)이다. 빌드 산출물처럼 무시된 파일은 보지 않는다.

하위 명령(종료 코드 0 = 통과, 1 = 실패, 실패 내용은 stdout):
  selected                 대상 파일 목록
  headers                  필수 필드(description 제외) — title·authors·license=AGPL-3.0-only·status·created_date·updated_date
  desc-missing             description 이 빈 파일 수를 출력(항상 0 으로 끝난다. 판정은 셸이 개수로)
  markers                  줄 끝 표식 1..k 연속 + 하단 노트 1..k 일대일, 표식 없는 파일엔 노트 구역 없음
  code-unchanged BASE [END]  BASE 대비 주석·헤더·노트·빈 줄을 뺀 코드 줄이 같다(줄 끝 주석은 떼어 낸 앞부분이 같으면 허용)
  directives BASE [END]      shebang 첫 줄, 'use client'/'use server' 가 첫 문장, 지시 주석(shellcheck·eslint 등) 보존
  flyway BASE              Flyway 마이그레이션에 헤더가 없고 BASE 와 바이트가 같다
  selftest                 위 규칙을 합성 입력으로 확인(검사기 자체 테스트)

code-unchanged·directives 의 END: 주면 BASE..END 두 커밋끼리 비교한다 — 새 쪽 내용은 디스크가 아니라 END 의 git 블롭이고,
대상 파일은 END 의 `git ls-tree -r` 목록에 END 의 .source-header.json 을 적용해 고른다. 그래서 작업 트리를 아무리 고쳐도
결과가 같다(지난 카드의 고정된 증명용). END 를 빼면 BASE 와 작업 트리를 비교한다(지금 진행 중인 주석 전용 작업용).

TSX/JSX 표식 결정: JSX 자식 위치에서는 `//` 줄 끝 주석을 쓸 수 없으므로 .tsx·.jsx 는 `// ---- N` 과 함께
`{/* ---- N */}` 도 줄 끝 표식으로 인정한다. 하단 노트 구역은 언제나 `//` 접두사다.

셸 heredoc 본문은 주석처럼 보여도(예: `#cloud-config`, python 주석) 데이터라 코드로 다룬다 — 표식 변환 대상이 아니다.
YAML 블록 스칼라 안의 `#` 줄은 주석으로 본다(워크플로 run: 의 셸 주석) — 검사기가 구분하지 못하는 한계다.
"""
from __future__ import annotations

import difflib
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path, PurePath

COMMENT_PREFIX = {}  # ---- 1
for _ext in (".py", ".sh", ".bash", ".yaml", ".yml", ".toml", ".rb"):
    COMMENT_PREFIX[_ext] = "#"
for _ext in (".js", ".ts", ".tsx", ".jsx", ".go", ".rs", ".java", ".c", ".h", ".cpp", ".hpp",
             ".kt", ".swift"):
    COMMENT_PREFIX[_ext] = "//"
for _ext in (".sql", ".lua"):
    COMMENT_PREFIX[_ext] = "--"
COMMENT_PREFIX[".md"] = ""

DEFAULT_INCLUDE = ["**"]
DEFAULT_EXCLUDE = ["**/node_modules/**", "**/.venv/**", "**/venv/**", "**/__pycache__/**",
                   "**/opensource/**", "**/.opensource/**", "**/backlog/**"]
STATUSES = ("draft", "review", "published", "deprecated", "archived")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}( \d{2}:\d{2})?$")
ENCODING_RE = re.compile(r"^[ \t\f]*#.*?coding[:=]")
KEY_RE = re.compile(r"^([A-Za-z_][\w-]*):\s*(.*)$")
LICENSE = "AGPL-3.0-only"
NOTES_TITLE = "======== 노트 ========"
MIGRATIONS = "backend/src/main/resources/db/migration/"
DIRECTIVE_RE = re.compile(r"shellcheck |eslint-disable|eslint-enable|@ts-(ignore|expect-error|nocheck)|"  # ---- 2
                          r"noqa|NOSONAR|prettier-ignore|@vitest-environment|@jest-environment|"
                          r"/// <reference|(istanbul|c8|v8) ignore|type: ignore")
USE_DIRECTIVE_RE = re.compile(r"""^(['"])use (client|server)\1;?$""")
INTENDED_CODE_CHANGES = {  # ---- 3
    "scripts/test.sh": ((), ('echo "==> source-header"', '"$ROOT/scripts/test/source_header_test.sh"')),
    "scripts/test/k8s_test.sh": (
        ("for s in repo_test deploy_test tools_test k8s_test vm_test platform_test cost_test sonar_test; do",),
        ("for s in repo_test source_header_test deploy_test tools_test k8s_test vm_test platform_test "
         + "cost_test sonar_test; do",)),
}
HEREDOC_RE = re.compile(r"(?<![<\w])<<(-?)\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\2")


def git_root() -> Path:
    out = subprocess.run(["git", "rev-parse", "--show-toplevel"], stdout=subprocess.PIPE,
                         text=True, check=True)
    return Path(out.stdout.strip())


ROOT = git_root()


def glob_re(pattern: str):
    """source-header.py 의 glob_re 와 같다. `**` 는 / 를 넘고(`**/` 는 0단계도), `*`·`?` 는 넘지 않는다."""
    out, i = [], 0
    while i < len(pattern):
        if pattern.startswith("**/", i):
            out.append("(?:.*/)?")
            i += 3
        elif pattern.startswith("**", i):
            out.append(".*")
            i += 2
        elif pattern[i] == "*":
            out.append("[^/]*")
            i += 1
        elif pattern[i] == "?":
            out.append("[^/]")
            i += 1
        else:
            out.append(re.escape(pattern[i]))
            i += 1
    return re.compile("".join(out) + r"\Z")


def prefix_for(rel: str):
    return COMMENT_PREFIX.get(PurePath(rel).suffix.lower())


def config(end=None):
    """END 를 주면 END 커밋의 .source-header.json 을, 아니면 작업 트리의 것을 읽는다."""
    if end is None:
        path = ROOT / ".source-header.json"
        raw = path.read_bytes() if path.is_file() else None
    else:
        raw = blob_bytes(end, ".source-header.json")
    data = json.loads(raw.decode("utf-8")) if raw is not None else {}
    include = [glob_re(g) for g in data.get("include", DEFAULT_INCLUDE)]
    exclude = [glob_re(g) for g in data.get("exclude", DEFAULT_EXCLUDE) + [".git/**", "**/.git/**"]]
    return include, exclude


def is_selected(rel: str, include, exclude) -> bool:
    if prefix_for(rel) is None:
        return False
    if not any(p.match(rel) for p in include):
        return False
    return not any(p.match(rel) for p in exclude)


def git_files():
    out = subprocess.run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                         cwd=str(ROOT), stdout=subprocess.PIPE, check=True).stdout.decode("utf-8")
    return sorted({p for p in out.split("\0") if p and (ROOT / p).is_file()})


def selected_files():
    include, exclude = config()
    return [p for p in git_files() if is_selected(p, include, exclude)]


def selected_files_at(end: str):
    """END 커밋에서 고른 대상 파일. 작업 트리는 보지 않는다."""
    out = subprocess.run(["git", "ls-tree", "-r", "-z", "--name-only", end], cwd=str(ROOT),
                         stdout=subprocess.PIPE, check=True).stdout.decode("utf-8")
    include, exclude = config(end)
    return sorted(p for p in out.split("\0") if p and is_selected(p, include, exclude))


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8", errors="replace")


_CAT = None


def blob_bytes(rev: str, rel: str):
    """커밋 rev 의 파일 바이트. 없으면 None. 파일마다 git show 를 띄우면 느려서 cat-file --batch 하나를 계속 쓴다."""
    global _CAT
    if _CAT is None:
        _CAT = subprocess.Popen(["git", "cat-file", "--batch"], cwd=str(ROOT), stdin=subprocess.PIPE,
                                stdout=subprocess.PIPE)
    _CAT.stdin.write(f"{rev}:{rel}\n".encode())
    _CAT.stdin.flush()
    head = _CAT.stdout.readline().split()
    if len(head) != 3 or head[1] != b"blob":
        return None  # "<obj> missing"
    data = _CAT.stdout.read(int(head[2]))
    _CAT.stdout.read(1)  # 내용 뒤 줄바꿈
    return data


# --- 헤더 (source-header.py 의 extract_header·parse_frontmatter 와 같은 해석) ---


def _unprefix(line: str, prefix: str):
    if not prefix:
        return line
    s = line.rstrip("\r")
    if s == prefix:
        return ""
    if s.startswith(prefix + " "):
        return s[len(prefix) + 1:]
    return None


def header_start(lines, prefix: str) -> int:
    i = 0
    if prefix and i < len(lines) and lines[i].startswith("#!"):
        i += 1
    while prefix == "#" and i < len(lines) and i < 2 and ENCODING_RE.match(lines[i]):
        i += 1
    return i


def strip_yaml_comment(line: str) -> str:
    if line.lstrip().startswith("#"):
        return ""
    quote = None
    i = 0
    while i < len(line):
        ch = line[i]
        if quote:
            if ch == quote == "'" and line[i + 1:i + 2] == "'":
                i += 1
            elif ch == quote:
                quote = None
        elif ch in "'\"" and (i == 0 or line[i - 1] in " \t[,:-"):
            quote = ch
        elif ch == "#" and i > 0 and line[i - 1] in " \t":
            return line[:i].rstrip()
        i += 1
    return line


def unquote(value: str) -> str:
    if len(value) >= 2 and value[0] == value[-1] == "'":
        return value[1:-1].replace("''", "'")
    if len(value) >= 2 and value[0] == value[-1] == '"':
        return value[1:-1]
    return value


def parse_fields(body):
    """Backlog.md 가 쓰는 YAML 부분집합: 스칼라, 따옴표 문자열, `[a, b]`, `- item` 블록 리스트."""
    fields, key = {}, None
    for line in body:
        m = KEY_RE.match(line)
        if m:
            key, value = m.group(1), m.group(2).strip()
            if value.startswith("[") and value.endswith("]"):
                inner = value[1:-1].strip()
                fields[key] = [unquote(v.strip()) for v in inner.split(",")] if inner else []
            elif value in (">-", ">", "|", "|-"):
                fields[key] = ""
            else:
                fields[key] = unquote(value)
            continue
        item = line.strip()
        if key is None or not item:
            continue
        if item == "-" or item.startswith("- "):
            if not isinstance(fields[key], list):
                fields[key] = []
            fields[key].append(unquote(item[2:].strip()))
        elif isinstance(fields[key], str):
            fields[key] = (fields[key] + " " + item).strip()
    return fields


def extract_header(text: str, rel: str):
    """(fields, 여는 줄 index, 닫는 줄 index) 또는 None. index 는 0부터."""
    prefix = prefix_for(rel)
    if prefix is None:
        return None
    lines = text.split("\n")
    i = header_start(lines, prefix)
    if i >= len(lines) or (_unprefix(lines[i], prefix) or "").strip() != "---":
        return None
    body = []
    for j in range(i + 1, len(lines)):
        inner = _unprefix(lines[j], prefix)
        if inner is None:
            return None
        if inner.strip() == "---":
            return parse_fields(body), i, j
        body.append(strip_yaml_comment(inner))
    return None


def split_notes(lines, prefix: str):
    """(본문 줄, 노트 구역 줄 또는 None, 구분선 개수)."""
    sep = f"{prefix} {NOTES_TITLE}"
    idx = [i for i, line in enumerate(lines) if line.strip() == sep]
    if not idx:
        return lines, None, 0
    return lines[:idx[0]], lines[idx[0] + 1:], len(idx)


def marker_res(rel: str):
    p = re.escape(prefix_for(rel))
    res = [re.compile(r"\s" + p + r" ---- (\d+)\s*$")]
    if PurePath(rel).suffix.lower() in (".tsx", ".jsx"):
        res.append(re.compile(r"\s*\{/\* ---- (\d+) \*/\}\s*$"))
    return res


# == AC/DoD ==
# AC #3 헤더 필드, AC #4 표식·노트 일대일과 코드 불변, Flyway 불변. 표식(TASK-68#n)은 셸 쪽 테스트 이름에 단다.


def header_problems(text: str, rel: str):
    h = extract_header(text, rel)
    if h is None:
        return ["헤더 없음"]
    f = h[0]
    probs = []
    for key in ("title", "authors", "license", "status", "created_date", "updated_date"):
        if key not in f or f[key] in ("", []):
            probs.append(f"{key} 없음")
    if "description" not in f:
        probs.append("description 필드 없음")
    if "authors" in f and not isinstance(f["authors"], list):
        probs.append("authors 가 리스트가 아님")
    if f.get("license") and f["license"] != LICENSE:
        probs.append(f"license={f['license']} (≠ {LICENSE})")
    if f.get("status") and f["status"] not in STATUSES:
        probs.append(f"status={f['status']}")
    for key in ("created_date", "updated_date"):
        v = f.get(key)
        if v and not (isinstance(v, str) and DATE_RE.match(v)):
            probs.append(f"{key}={v} 형식")
    return probs


def description_empty(text: str, rel: str) -> bool:
    h = extract_header(text, rel)
    return h is None or not str(h[0].get("description", "")).strip()


def marker_problems(text: str, rel: str):
    prefix = prefix_for(rel)
    if not prefix:
        return []
    lines = text.split("\n")
    h = extract_header(text, rel)
    start = h[2] + 1 if h else 0
    body, notes, nsep = split_notes(lines, prefix)
    probs = []
    if nsep > 1:
        probs.append(f"노트 구분선이 {nsep}개")
    found = []  # (줄 번호, N)
    for i in range(start, len(body)):
        for r in marker_res(rel):
            m = r.search(body[i])
            if m:
                found.append((i + 1, int(m.group(1))))
                break
    nums = [n for _, n in found]
    if nums != list(range(1, len(nums) + 1)):
        probs.append("표식 번호가 1부터 연속이 아님: " + ", ".join(f"{ln}줄={n}" for ln, n in found))
    if notes is None:
        if found:
            probs.append(f"표식 {len(found)}개인데 노트 구역 없음")
        return probs
    if not found:
        probs.append("표식이 없는데 노트 구역이 있음")
    entry_re = re.compile(r"^" + re.escape(prefix) + r" (\d+) \S")
    detail = prefix + "   "
    entries = []
    for k, line in enumerate(notes):
        s = line.rstrip("\r")
        m = entry_re.match(s)
        if m:
            entries.append(int(m.group(1)))
        elif s.startswith(detail) and s[len(detail):].strip():
            if not entries:
                probs.append(f"노트 첫 항목 앞에 설명 줄(구분선 뒤 {k + 1}번째 줄)")
        elif s.strip():
            probs.append(f"노트 구역에 형식 밖 줄: {s.strip()[:60]}")
    if entries != list(range(1, len(entries) + 1)):
        probs.append(f"노트 번호가 1부터 연속이 아님: {entries}")
    if len(entries) != len(found):
        probs.append(f"표식 {len(found)}개 : 노트 {len(entries)}개 — 일대일이 아님")
    return probs


def code_lines(text: str, rel: str):
    """주석·헤더·노트·빈 줄을 뺀 (줄 번호, 줄) 목록. 줄 끝 표식은 떼어 낸다.

    접두사 주석 줄, `/* */`·`/** */` 블록(이어지는 ` * ` 줄 포함), JSX `{/* */}` 줄을 주석으로 본다.
    셸(.sh·.bash)은 heredoc 본문을 주석처럼 보여도 코드로 남긴다."""
    prefix = prefix_for(rel)
    lines = text.split("\n")
    h = extract_header(text, rel)
    skip = set(range(h[1], h[2] + 1)) if h else set()
    body, _, _ = split_notes(lines, prefix)
    mres = marker_res(rel)
    shell = PurePath(rel).suffix.lower() in (".sh", ".bash")
    out = []
    block = None  # 여러 줄 블록 주석의 끝 표시('*/' 또는 '*/}')
    heredocs = []  # 셸 heredoc 종료 구분자 대기열 [(구분자, <<- 여부)]
    for i, raw in enumerate(body):
        if i in skip:
            continue
        line = raw.rstrip("\r")
        s = line.strip()
        if heredocs:
            delim, dash = heredocs[0]
            if (line.lstrip("\t") if dash else line) == delim:
                heredocs.pop(0)
            out.append((i + 1, line.rstrip()))
            continue
        if block:
            if block in s:
                block = None
            continue
        if not s:
            continue
        if s.startswith(prefix):
            continue
        if prefix != "#":
            if s.startswith("{/*"):
                if "*/}" not in s:
                    block = "*/}"
                continue
            if s.startswith("/*"):
                if "*/" not in s[2:]:
                    block = "*/"
                continue
        for r in mres:
            line = r.sub("", line)
        out.append((i + 1, line.rstrip()))
        if shell:
            for m in HEREDOC_RE.finditer(line):
                heredocs.append((m.group(3), m.group(1) == "-"))
    return out


def trailing_comment_re(rel: str):
    prefix = prefix_for(rel)
    alts = [r"\s+" + re.escape(prefix) + r"(\s.*)?$"]
    if prefix != "#":
        alts.append(r"\s*/\*.*\*/$")
        alts.append(r"\s*\{/\*.*\*/\}$")
    return re.compile("^(?:" + "|".join(alts) + ")")


def same_code(old: str, new: str, tre) -> bool:
    if old == new:
        return True
    return bool(new.strip()) and old.startswith(new) and bool(tre.match(old[len(new):]))  # ---- 4


def code_problems(old_text: str, new_text: str, rel: str):
    if prefix_for(rel) == "":  # ---- 5
        h = extract_header(new_text, rel)
        body = "\n".join(new_text.split("\n")[h[2] + 1:]) if h else new_text
        return [] if body == old_text else [f"{rel}: 프론트매터 밖 본문이 BASE 와 다름"]
    drop_old, drop_new = INTENDED_CODE_CHANGES.get(rel, ((), ()))
    a = [(n, t) for n, t in code_lines(old_text, rel) if t.strip() not in drop_old]
    b = [(n, t) for n, t in code_lines(new_text, rel) if t.strip() not in drop_new]
    tre = trailing_comment_re(rel)
    probs = []
    sm = difflib.SequenceMatcher(None, [t for _, t in a], [t for _, t in b], autojunk=False)
    for op, i1, i2, j1, j2 in sm.get_opcodes():
        if op == "equal":
            continue
        if op == "replace" and i2 - i1 == j2 - j1:
            for (la, ta), (lb, tb) in zip(a[i1:i2], b[j1:j2]):
                if not same_code(ta, tb, tre):
                    probs.append(f"{rel}:{lb}: 코드가 바뀜 (BASE {la}줄 {ta.strip()[:80]!r} → {tb.strip()[:80]!r})")
            continue
        for la, ta in a[i1:i2]:
            probs.append(f"{rel}: BASE {la}줄 코드가 사라짐: {ta.strip()[:80]!r}")
        for lb, tb in b[j1:j2]:
            probs.append(f"{rel}:{lb}: 코드 줄이 새로 생김: {tb.strip()[:80]!r}")
    return probs


def _first_stmt(lines):
    block = False
    for line in lines:
        s = line.strip()
        if block:
            block = "*/" not in s
            continue
        if not s or s.startswith("//"):
            continue
        if s.startswith("/*"):
            block = "*/" not in s[2:]
            continue
        return s
    return None


def directive_problems(old_text: str, new_text: str, rel: str):
    probs = []
    old_lines, new_lines = old_text.split("\n"), new_text.split("\n")
    if old_lines[0].startswith("#!") and new_lines[0] != old_lines[0]:
        probs.append(f"{rel}:1: shebang 이 첫 줄이 아님")
    prefix = prefix_for(rel)
    if prefix == "//":
        old_first = _first_stmt(old_lines)
        if old_first and USE_DIRECTIVE_RE.match(old_first) and _first_stmt(new_lines) != old_first:
            probs.append(f"{rel}: {old_first} 가 첫 문장이 아님")
    if prefix:
        def directives(lines):
            return sorted(t.strip() for t in lines if DIRECTIVE_RE.search(t) and (
                t.strip().startswith((prefix, "{/*", "/*"))))
        old_d, new_d = directives(old_lines), directives(new_lines)
        if old_d != new_d:
            probs.append(f"{rel}: 지시 주석이 바뀜 {sorted(set(old_d) ^ set(new_d))}")
    return probs


def per_file(fn, base=None, end=None):
    probs, n = [], 0
    files = selected_files() if end is None else selected_files_at(end)  # ---- 6
    for rel in files:
        if end is None:
            new = read(rel)
        else:
            raw = blob_bytes(end, rel)
            if raw is None:
                continue  # 서브모듈 등 블롭이 아닌 항목
            new = raw.decode("utf-8", errors="replace")
        if base is None:
            probs.extend(f"{rel}: {p}" for p in fn(new, rel))
        else:
            old = blob_bytes(base, rel)
            if old is None:
                continue  # BASE 에 없던 새 파일
            probs.extend(fn(old.decode("utf-8", errors="replace"), new, rel))
        n += 1
    return probs, n


def report(probs, n, what):
    for p in probs[:200]:
        print(p)
    if len(probs) > 200:
        print(f"... 외 {len(probs) - 200}건")
    print(f"{what}: 파일 {n}개, 문제 {len(probs)}건")
    return 1 if probs else 0


def cmd_flyway(base: str) -> int:
    probs = []
    out = subprocess.run(["git", "ls-tree", "-r", "--name-only", base, MIGRATIONS], cwd=str(ROOT),
                         stdout=subprocess.PIPE, text=True, check=True).stdout.split()
    if not out:
        probs.append(f"BASE {base} 에 마이그레이션이 없다")
    for rel in out:
        path = ROOT / rel
        if not path.is_file() or path.read_bytes() != blob_bytes(base, rel):
            probs.append(f"{rel}: BASE 와 바이트가 다름")
    for rel in git_files():
        if rel.startswith(MIGRATIONS) and rel.endswith(".sql") and extract_header(read(rel), rel):
            probs.append(f"{rel}: 헤더가 있음(Flyway 체크섬이 바뀐다)")
    return report(probs, len(out), "flyway")


# == Coverage ==


def _use_root(root: Path) -> Path:
    """검사 대상 저장소를 바꾼다(selftest 의 임시 저장소용). 열려 있던 cat-file 은 닫는다. 이전 ROOT 를 돌려준다."""
    global ROOT, _CAT
    if _CAT is not None:
        _CAT.stdin.close()
        _CAT.wait()
        _CAT = None
    old, ROOT = ROOT, root
    return old


def _selftest_end(hdr: str):
    """END 모드를 임시 git 저장소로 확인한다. BASE → END(헤더만 추가) → END2(코드 변경) 커밋 뒤 작업 트리에 코드 줄을 더한다."""
    saved_env = {k: os.environ.pop(k) for k in list(os.environ) if k.startswith("GIT_")}  # ---- 7
    with tempfile.TemporaryDirectory() as tmp:
        repo = Path(tmp)
        git = ["git", "-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false",
               "-c", "core.hooksPath=/dev/null"]

        def commit(text: str) -> str:
            (repo / "a.sh").write_text(text, encoding="utf-8")
            subprocess.run(git + ["add", "a.sh"], cwd=tmp, check=True, stdout=subprocess.DEVNULL)
            subprocess.run(git + ["commit", "-q", "-m", "x"], cwd=tmp, check=True, stdout=subprocess.DEVNULL)
            return subprocess.run(git + ["rev-parse", "HEAD"], cwd=tmp, check=True, stdout=subprocess.PIPE,
                                  text=True).stdout.strip()

        old_root = _use_root(repo)
        try:
            subprocess.run(git + ["init", "-q"], cwd=tmp, check=True)
            base = commit("x=1\n")
            end = commit(hdr + "x=1\n")
            end2 = commit(hdr + "x=2\n")
            (repo / "a.sh").write_text(hdr + "x=2\ny=3\n", encoding="utf-8")  # 이후 작업의 코드 변경
            cases = [
                ("END 모드는 작업 트리 변경을 무시", per_file(code_problems, base, end) == ([], 1)),
                ("END 모드도 BASE..END 사이 코드 변경 감지", per_file(code_problems, base, end2)[0] != []),
                ("END 생략 시 작업 트리와 비교(코드 변경 감지)", per_file(code_problems, base)[0] != []),
                ("END 모드 directives 도 작업 트리 무시", per_file(directive_problems, base, end) == ([], 1)),
            ]
        finally:
            _use_root(old_root)
            os.environ.update(saved_env)
    return cases


def selftest() -> int:
    """검사기 규칙 자체를 합성 입력으로 확인한다. 통과해야 하는 것과 걸려야 하는 것을 같이 본다."""
    hdr = ("# ---\n# title: x\n# description: d\n# authors: [coralstay]\n# license: AGPL-3.0-only\n"
           "# status: draft\n# created_date: '2026-11-21'\n# updated_date: '2026-11-21'\n# ---\n")
    sep = "# " + NOTES_TITLE
    mk = "# " + "-" * 4  # ---- 8
    good = ("#!/bin/sh\n" + hdr + f"run  {mk} 1\nx=1\nstop  {mk} 2\n\n" + sep
            + "\n# 1 a\n#   설명: b\n# 2 c\n")
    tsx = "<a/>  {/* " + "-" * 4 + " 1 */}\n// " + NOTES_TITLE + "\n// 1 t\n"
    ts_mk = "// " + "-" * 4
    cases = [
        ("헤더 정상", header_problems(good, "a.sh") == []),
        ("헤더 없음 감지", header_problems("echo\n", "a.sh") == ["헤더 없음"]),
        ("license 다름 감지", any("license" in p for p in header_problems(hdr.replace(LICENSE, "MIT"), "a.sh"))),
        ("description 빈 값 감지", description_empty(hdr.replace("description: d", "description: ''"), "a.sh")),
        ("표식·노트 정상", marker_problems(good, "a.sh") == []),
        ("번호 건너뜀 감지", marker_problems(good.replace(f"{mk} 2", f"{mk} 3"), "a.sh") != []),
        ("노트 누락 감지", marker_problems(good.replace("# 2 c\n", ""), "a.sh") != []),
        ("표식 없는 노트 감지", marker_problems(hdr + "x\n" + sep + "\n", "a.sh") != []),
        ("표식 있는데 노트 없음 감지", marker_problems(hdr + f"x  {mk} 1\n", "a.sh") != []),
        ("JSX 표식 인정", marker_problems(tsx, "a.tsx") == []),
        ("표식·헤더·노트만 더하면 코드 불변",
         code_problems("#!/bin/sh\nrun  # 설명\n# 위 주석\nx=1\nstop\n", good, "a.sh") == []),
        ("코드 변경 감지", code_problems("run\nx=2\nstop\n", good, "a.sh") != []),
        ("코드 줄 삭제 감지", code_problems("run\nx=1\ny=1\nstop\n", good, "a.sh") != []),
        ("문자열 안 // 는 주석이 아님", code_problems('u = "http://a" // c\n', 'u = "http:\n', "a.ts") != []),
        ("줄 끝 주석 → 표식 허용",
         code_problems('u = "http://a"; // c\n', f'u = "http://a";  {ts_mk} 1\n', "a.ts") == []),
        ("Javadoc·블록 주석 무시", code_problems("/**\n * a\n */\nclass A {}\n", "class A {}\n", "A.java") == []),
        ("heredoc 안 # 줄은 코드", code_problems("cat <<EOF\n#cloud-config\nEOF\n", "cat <<EOF\nEOF\n", "a.sh") != []),
        ("'use client' 첫 문장 유지",
         directive_problems("'use client';\nx\n", "// ---\n// ---\n'use client';\nx\n", "a.tsx") == []),
        ("'use client' 밀림 감지", directive_problems("'use client';\nx\n", "import a;\n'use client';\nx\n", "a.tsx") != []),
        ("shebang 밀림 감지", directive_problems("#!/bin/sh\nx\n", "# ---\n#!/bin/sh\nx\n", "a.sh") != []),
        ("지시 주석 삭제 감지", directive_problems("# shellcheck disable=SC1\nx\n", "x\n", "a.sh") != []),
        ("md 본문 불변", code_problems("# T\n", "---\ntitle: t\n---\n# T\n", "a.md") == []),
        ("md 본문 변경 감지", code_problems("# T\n", "---\ntitle: t\n---\n# U\n", "a.md") != []),
    ]
    cases.extend(_selftest_end(hdr))
    bad = [name for name, ok in cases if not ok]
    for name in bad:
        print(f"selftest 실패: {name}")
    print(f"selftest: {len(cases) - len(bad)}/{len(cases)}")
    return 1 if bad else 0


def main(argv) -> int:
    cmd = argv[0] if argv else ""
    if cmd == "selected":
        for rel in selected_files():
            print(rel)
        return 0
    if cmd == "headers":
        return report(*per_file(header_problems), "headers")
    if cmd == "desc-missing":
        files = [rel for rel in selected_files() if description_empty(read(rel), rel)]
        for rel in files[:20]:
            print(rel, file=sys.stderr)
        print(len(files))
        return 0
    if cmd == "markers":
        return report(*per_file(marker_problems), "markers")
    if cmd == "code-unchanged" and len(argv) in (2, 3):
        return report(*per_file(code_problems, *argv[1:]), "code-unchanged")
    if cmd == "directives" and len(argv) in (2, 3):
        return report(*per_file(directive_problems, *argv[1:]), "directives")
    if cmd == "flyway" and len(argv) == 2:
        return cmd_flyway(argv[1])
    if cmd == "selftest":
        return selftest()
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

# ======== 노트 ========
# 1 주석 접두사 표
#   설명: source-header.py 와 같은 확장자 → 주석 접두사 표다. 도구와 다르면 헤더·표식을 다른 곳에서 찾아 검사 결과가 어긋난다. md 는 1번 줄의 일반 --- 블록이라 빈 접두사로 둔다.
# 2 지시 주석 패턴
#   설명: 도구가 읽는 주석이라 지우거나 옮기면 린트·타입 검사 동작이 바뀐다. 그래서 BASE 에 있던 개수만큼 그대로 남았는지 이 패턴으로 센다.
# 3 이 카드가 일부러 바꾼 코드 줄
#   설명: 새 스위트를 scripts/test.sh 에 걸고 k8s_test 의 가짜 루트에 같은 스위트 대역을 만든 줄이다. 코드 불변 검사가 이 줄들을 BASE 쪽·새 쪽에서 각각 빼서, 의도한 배선 변경만 허용한다.
# 4 줄 끝 주석을 뗀 줄 허용
#   설명: BASE 줄 끝 주석을 떼거나 표식으로 바꾼 경우다. 앞부분(코드)이 같고 남은 것이 공백 뒤 주석일 때만 같다고 본다 — 문자열·URL 안의 // 를 주석으로 잘못 떼면 남은 것이 공백으로 시작하지 않아 걸린다.
# 5 md 는 본문 바이트 비교
#   설명: md 에는 줄 단위 주석이 없어 프론트매터만 더해진다. 그래서 헤더 뒤 본문 전체를 BASE 와 바이트로 비교한다.
# 6 END 를 주면 END 커밋끼리만 비교
#   설명: 처음엔 BASE 와 작업 트리를 비교해서, TASK-68 뒤의 정상적인 코드 변경이 모두 make test(커밋 훅)에서 걸렸다. END 를 주면 대상 목록·내용을 END 의 블롭에서 읽어 작업 트리와 무관한 고정된 증명이 된다.
# 7 GIT_ 환경 변수를 잠시 뺀다
#   설명: git 훅 안에서 돌면 GIT_DIR·GIT_INDEX_FILE 이 잡혀 있어 임시 저장소의 git 명령이 진짜 저장소를 건드릴 수 있다. 그래서 임시 저장소를 쓰는 동안만 빼 두고 끝나면 되돌린다.
# 8 표식 글자를 조립
#   설명: 표식 문자열을 그대로 적으면 이 파일 자체가 표식 검사에 걸린다. 그래서 "# " 와 대시 네 개를 이어 붙여 만든다.
