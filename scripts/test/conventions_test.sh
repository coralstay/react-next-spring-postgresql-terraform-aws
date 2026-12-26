#!/usr/bin/env bash
# ---
# title: conventions_test
# description: 관례 문서(docs/conventions.md) 형식 검사 — 영역 절·기술 소절이 빌드·설정 파일에서 뽑은 기술 목록과 맞는지, 규칙 행마다 출처 링크·등급·확인 날짜와 버전·검사 방법이 있는지, 저장소 결정과 부딪히는 관례가 실제 있는 문서를 가리키는지를 본다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# task: TASK-84, TASK-88, TASK-85
# created_date: '2026-12-26'
# updated_date: '2026-12-27'
# ---
# [왜] 리팩토링 기준인 관례 문서가 출처 없는 취향으로 흐르지 않게, 규칙마다 출처·등급·확인 판·검사 방법이 있는지 기계로 지킨다(TASK-84,
#   관례의 뜻·갈래·출처 등급은 backlog doc-5). 다룰 기술 목록은 사람이 적지 않고 저장소에서 뽑아 빠진 기술을 잡는다.
# [동작] 입력: docs/conventions.md(CONV_DOC 로 바꿀 수 있다) → 영역별 기술 목록을 git ls-files 로 뽑고 → 파이썬 검사기가 영역 절·기술 소절·
#   규칙 표 칸·부딪히는 관례 근거 링크를 본다 → 진짜 문서를 한 군데씩 망가뜨린 사본으로 검사기가 정말 잡는지 뒤집어 본다 → ok/FAIL 과 합계.
# [확인] 이 파일 자체가 검사다. scripts/test.sh 가 make test 에서 부른다(TASK-84#1).
# [한계] 형식만 본다 — 규칙 내용·출처, 격차 수가 맞는지는 독립 리뷰(TASK-84·85·88 DoD)의 몫. 지금은 셸·Make·백엔드 영역이 있고 프론트·인프라는 TASK-86·87 이 더한다.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1

failures=0
passes=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

check() {
  local name="$1"; shift
  local out
  if out="$("$@" 2>&1)"; then
    passes=$((passes + 1)); echo "  ok   - $name"
  else
    failures=$((failures + 1)); echo "  FAIL - $name"
    printf '%s\n' "$out" | sed 's/^/         | /' | tail -40
  fi
}

# 영역마다 저장소에 실제로 있는 기술 목록(빌드·설정 파일에서 뽑는다). 출력: 한 줄에 기술 하나.  # ---- 1
area_techs() {
  case "$1" in
    셸·Make)
      [ -n "$(git ls-files '*.sh')" ] && echo "Bash"
      [ -n "$(git ls-files Makefile '*/Makefile' '*.mk')" ] && echo "Makefile"
      ;;
    백엔드)
      local build=backend/build.gradle.kts
      [ -n "$(git ls-files 'backend/*.java')" ] && echo "Java"
      grep -qF 'id("org.springframework.boot")' "$build" && echo "Spring Boot"
      grep -qF 'spring-boot-starter-data-jpa' "$build" && echo "Spring Data JPA"
      [ -n "$(git ls-files 'backend/*.gradle.kts')" ] && echo "Gradle Kotlin DSL"
      grep -qF 'flyway' "$build" && [ -n "$(git ls-files 'backend/src/main/resources/db/migration/*.sql')" ] && echo "Flyway"
      grep -qF 'useJUnitPlatform' "$build" && echo "JUnit"
      grep -qF 'org.testcontainers:' "$build" && echo "Testcontainers"
      ;;
    *) echo "알 수 없는 영역: $1" >&2; return 2 ;;
  esac
}

# 문서 검사기. 인자: 문서 경로, 영역 이름, 기술 이름들. 실패하면 이유를 모두 찍고 1.  # ---- 2
conv_lint() {
  local doc="$1" area="$2"; shift 2
  python3 - "$doc" "$area" "$@" <<'PY'
import os, re, sys

doc, area, techs = sys.argv[1], sys.argv[2], sys.argv[3:]
errors = []
try:
    text = open(doc, encoding="utf-8").read()
except OSError as e:
    print(f"문서를 열 수 없다: {e}"); sys.exit(1)
base = os.path.dirname(os.path.abspath(doc))

def section(body, level, title):
    m = re.search(rf"^{'#' * level} {re.escape(title)}[ \t]*$", body, re.M)
    if not m:
        return None
    rest = body[m.end():]
    end = re.search(rf"^#{{1,{level}}} ", rest, re.M)
    return rest[: end.start()] if end else rest

def cells(line):
    # 칸 구분은 이스케이프 안 된 | 만(칸 안의 \| 는 글자)
    body = line.strip()
    body = body[1:] if body.startswith("|") else body
    body = body[:-1] if body.endswith("|") and not body.endswith("\\|") else body
    return [c.strip().replace("\\|", "|") for c in re.split(r"(?<!\\)\|", body)]

def link_targets(cell):
    # [글](경로) 와, 빈칸이 든 경로를 감싼 [글](<경로>) 둘 다
    return [a or b for a, b in re.findall(r"\]\(<([^>]+)>\)|\]\(([^)\s<]+)\)", cell)]

area_body = section(text, 2, area)
if area_body is None:
    print(f"'## {area}' 절이 없다"); sys.exit(1)

# 기술마다 소절과 규칙 행
RULE_HEAD = ["ID", "갈래", "규칙", "출처", "등급", "확인", "검사"]
# 등급별 출처 주소 앞부분(영역 카드가 늘린다). 공식 = 기술을 만든 쪽, 준공식 = 공개 스타일 가이드·공식 도구 규칙 문서(doc-5)
SOURCES = {
    "공식": ["https://www.gnu.org/software/bash/manual/", "https://www.gnu.org/software/make/manual/",
           "https://docs.oracle.com/javase/specs/jls/", "https://docs.oracle.com/en/java/javase/",
           "https://docs.spring.io/spring-boot/", "https://docs.spring.io/spring-framework/reference/",
           "https://docs.spring.io/spring-data/jpa/reference/", "https://docs.gradle.org/",
           "https://documentation.red-gate.com/flyway/", "https://docs.junit.org/", "https://java.testcontainers.org/"],
    "준공식": ["https://google.github.io/styleguide/", "https://github.com/koalaman/shellcheck/wiki/"],
}
# 검사 칸은 이 중 하나로 시작한다: 사람 판단, 저장소에 없는 도구 제안, 아는 도구, 백틱으로 감싼 명령
CHECK_STARTS = ("사람 판단", "(제안) ", "shellcheck", "source-header lint", "grep", "`")
KINDS = {"이름", "구조", "관용구", "오류 처리", "테스트 모양", "포맷"}
seen_ids = set()
for tech in techs:
    body = section(area_body, 3, tech)
    if body is None:
        errors.append(f"'### {tech}' 소절이 없다"); continue
    lines = [l for l in body.splitlines() if l.strip().startswith("|")]
    if not lines or cells(lines[0]) != RULE_HEAD:
        errors.append(f"{tech}: 규칙 표 머리가 {RULE_HEAD} 가 아니다"); continue
    if len(lines) < 2 or not all(re.fullmatch(r":?-{3,}:?", c) for c in cells(lines[1])):
        errors.append(f"{tech}: 규칙 표 둘째 줄이 구분선(|---|)이 아니다"); continue
    rows = [cells(l) for l in lines[2:]]
    if not rows:
        errors.append(f"{tech}: 규칙 행이 없다")
    for r in rows:
        rid = r[0] if r else "?"
        if len(r) != len(RULE_HEAD):
            errors.append(f"{tech} {rid}: 칸 수가 {len(r)} (기대 {len(RULE_HEAD)})"); continue
        for name, val in zip(RULE_HEAD, r):
            if not val:
                errors.append(f"{tech} {rid}: '{name}' 칸이 비었다")
        if rid in seen_ids:
            errors.append(f"{tech} {rid}: ID 가 겹친다")
        seen_ids.add(rid)
        if r[1] and r[1] not in KINDS:
            errors.append(f"{tech} {rid}: 갈래 '{r[1]}' 는 doc-5 의 여섯 갈래가 아니다")
        links = [t for t in link_targets(r[3]) if t.startswith("https://")]
        if r[3] and not links:
            errors.append(f"{tech} {rid}: 출처에 https 링크가 없다")
        if r[4] and r[4] not in SOURCES:
            errors.append(f"{tech} {rid}: 등급 '{r[4]}' 는 공식·준공식이 아니다")
        elif r[4]:
            for t in links:
                if not t.startswith(tuple(SOURCES[r[4]])):
                    errors.append(f"{tech} {rid}: 출처 {t} 는 등급 '{r[4]}' 의 허용 주소가 아니다")
        if r[6] and not r[6].startswith(CHECK_STARTS):
            errors.append(f"{tech} {rid}: 검사 칸 '{r[6]}' 는 사람 판단·(제안)·도구 이름·`명령` 이 아니다")
        if r[5] and not re.fullmatch(r"\d{4}-\d{2}-\d{2} · \S.*", r[5]):
            errors.append(f"{tech} {rid}: 확인 칸은 'YYYY-MM-DD · 버전' 이어야 한다: '{r[5]}'")

# 저장소 결정과 부딪히는 관례
conf = section(area_body, 3, "저장소 결정과 부딪히는 관례")
if conf is None:
    errors.append("'### 저장소 결정과 부딪히는 관례' 소절이 없다")
else:
    rows = [cells(l) for l in conf.splitlines() if l.strip().startswith("|")][2:]
    if not rows and not re.search(r"^없음\b", conf.strip(), re.M):
        errors.append("부딪히는 관례: 표도 '없음' 도 없다")
    for r in rows:
        m = re.match(r"([A-Z]+-\d+)\b", r[0]) if r else None
        if not m or m.group(1) not in seen_ids:
            errors.append(f"부딪히는 관례 '{r[0] if r else ''}': 첫 칸이 이 절에 있는 규칙 ID 로 시작하지 않는다")
        targets = link_targets(r[-1]) if r else []
        if not targets:
            errors.append(f"부딪히는 관례 '{r[0]}': 근거 칸에 링크가 없다")
        for t in targets:
            rel = t.split("#")[0]
            path = os.path.normpath(os.path.join(base, rel))
            if t.startswith("http") or not rel or not os.path.isfile(path):
                errors.append(f"부딪히는 관례 '{r[0]}': 저장소 안 문서 파일이 아니거나 없다: {t}")

for e in errors:
    print(e)
sys.exit(1 if errors else 0)
PY
}

# 격차 문서 검사기. 인자: 관례 문서, 격차 문서, 영역 이름. 경로 칸은 저장소 루트(현재 디렉터리) 기준. 실패하면 이유를 모두 찍고 1.  # ---- 3
gap_lint() {
  local conv="$1" gap="$2" area="$3"
  python3 - "$conv" "$gap" "$area" <<'PY'
import os, re, sys

conv, gap, area = sys.argv[1:4]
errors = []

def section(body, level, title):
    m = re.search(rf"^{'#' * level} {re.escape(title)}[ \t]*$", body, re.M)
    if not m:
        return None
    rest = body[m.end():]
    end = re.search(rf"^#{{1,{level}}} ", rest, re.M)
    return rest[: end.start()] if end else rest

def cells(line):
    body = line.strip()
    body = body[1:] if body.startswith("|") else body
    body = body[:-1] if body.endswith("|") and not body.endswith("\\|") else body
    return [c.strip().replace("\\|", "|") for c in re.split(r"(?<!\\)\|", body)]

def table(body, head, what):
    lines = [l for l in body.splitlines() if l.strip().startswith("|")]
    if not lines or cells(lines[0]) != head:
        errors.append(f"{what}: 표 머리가 {head} 가 아니다"); return []
    if len(lines) < 2 or not all(re.fullmatch(r":?-{3,}:?", c) for c in cells(lines[1])):
        errors.append(f"{what}: 표 둘째 줄이 구분선(|---|)이 아니다"); return []
    rows = []
    for l in lines[2:]:
        r = cells(l)
        if len(r) != len(head):
            errors.append(f"{what} {r[0] if r else '?'}: 칸 수가 {len(r)} (기대 {len(head)})"); continue
        for name, val in zip(head, r):
            if not val:
                errors.append(f"{what} {r[0]}: '{name}' 칸이 비었다")
        rows.append(r)
    return rows

def ids(cell):
    return [x.strip() for x in cell.split(",") if x.strip()]

def paths(cell):
    return re.findall(r"`([^`]+)`", cell)

try:
    ctext = open(conv, encoding="utf-8").read()
    gtext = open(gap, encoding="utf-8").read()
except OSError as e:
    print(f"문서를 열 수 없다: {e}"); sys.exit(1)

# 관례 문서의 이 영역 규칙 ID(부딪히는 관례 표는 뺀다), 문서 순서대로
carea = section(ctext, 2, area) or ""
rule_ids = []
for m in re.finditer(r"^### (.+?)[ \t]*$", carea, re.M):
    if m.group(1) == "저장소 결정과 부딪히는 관례":
        continue
    body = section(carea, 3, m.group(1)) or ""
    rule_ids += [cells(l)[0] for l in body.splitlines() if re.match(r"\| [A-Z]+-\d+ \|", l)]
if not rule_ids:
    print(f"관례 문서에 '{area}' 규칙이 없다"); sys.exit(1)

garea = section(gtext, 2, area)
if garea is None:
    print(f"격차 문서에 '## {area}' 절이 없다"); sys.exit(1)

# 1) 격차 표: 관례 규칙과 1:1, 칸 꼴
gbody = section(garea, 3, "격차")
if gbody is None:
    errors.append("'### 격차' 소절이 없다"); grows = []
else:
    grows = table(gbody, ["ID", "격차", "잰 방법", "후보"], "격차")
gids = [r[0] for r in grows]
for rid in rule_ids:
    if rid not in gids:
        errors.append(f"{rid}: 관례 규칙인데 격차 행이 없다")
for rid in gids:
    if gids.count(rid) > 1:
        errors.append(f"{rid}: 격차 행이 겹친다")
    if rid not in rule_ids:
        errors.append(f"{rid}: 관례 문서에 없는 규칙의 격차 행이다")
if [i for i in gids if i in rule_ids] != [i for i in rule_ids if i in gids]:
    errors.append("격차 행 순서가 관례 문서 규칙 순서와 다르다")

cmds = section(garea, 3, "잰 명령") or ""
used_units = {}
used_blocks = set()
# 잰 명령은 저장소를 바꾸지 않는 읽기 도구로 시작한다(`true` 같은 빈 명령을 막는다)
CMD_STARTS = ("git ", "grep ", "make ", "python3 ", "bash ", "shellcheck ")
for r in grows:
    rid, amount, how, cand = r
    none = amount.startswith("격차 없음")
    if amount and not (none or re.match(r"\d+ \S", amount)):
        errors.append(f"{rid}: 격차 칸은 '<수> <단위>' 나 '격차 없음' 으로 시작해야 한다: '{amount}'")
    if re.match(r"0+ ", amount):
        errors.append(f"{rid}: 격차가 0 이면 '격차 없음' 으로 적는다: '{amount}'")
    if how.startswith("`"):
        if not re.fullmatch(r"`[^`]+`(; `[^`]+`)*", how):
            errors.append(f"{rid}: 잰 방법의 명령은 백틱으로만 감싼다: '{how}'")
        for c in re.findall(r"`([^`]+)`", how):
            if not c.startswith(CMD_STARTS):
                errors.append(f"{rid}: 잰 명령은 {'·'.join(s.strip() for s in CMD_STARTS)} 로 시작해야 한다: '{c}'")
    elif how.startswith("명령 "):
        m = re.fullmatch(r"명령 (M-\d+)", how)
        if m:
            used_blocks.add(m.group(1))
        blk = section(cmds, 4, m.group(1)) if m else None
        if not blk or not re.search(r"^```bash\n.+?^```", blk, re.S | re.M):
            errors.append(f"{rid}: '{how}' 에 맞는 '#### M-n' 소절과 bash 코드 블록이 없다")
    elif how.startswith("표본:"):
        ps = paths(how)
        if not ps:
            errors.append(f"{rid}: 표본 목록이 비었다")
        for p in ps:
            if not os.path.isfile(p):
                errors.append(f"{rid}: 표본 파일이 없다: {p}")
    elif how:
        errors.append(f"{rid}: 잰 방법은 `명령`·'명령 M-n'·'표본:' 중 하나여야 한다: '{how}'")
    if none and cand != "없음":
        errors.append(f"{rid}: 격차가 없는데 후보가 '{cand}' 다(기대 '없음')")
    if amount and not none:
        if cand == "없음" or not cand:
            errors.append(f"{rid}: 격차가 있는데 후보 단위가 없다")
        else:
            for u in ids(cand):
                used_units.setdefault(u, set()).add(rid)

# 2) 리팩토링 후보 단위
ubody = section(garea, 3, "리팩토링 후보 단위")
UHEAD = ["단위", "하는 일", "규칙", "예상 파일 수", "지킬 테스트", "위험", "우선순위"]
urows = table(ubody, UHEAD, "후보 단위") if ubody is not None else []
if ubody is None:
    errors.append("'### 리팩토링 후보 단위' 소절이 없다")
uids = [r[0] for r in urows]
for r in urows:
    uid, _, rules, files, tests, risk, prio = r
    if not re.fullmatch(r"S\d+(-\d+)?", uid):
        errors.append(f"단위 '{uid}': ID 는 S<n> 이나 S<n>-<k> 여야 한다")
    if uids.count(uid) > 1:
        errors.append(f"단위 {uid}: ID 가 겹친다")
    for rid in ids(rules):
        if rid not in gids:
            errors.append(f"단위 {uid}: 격차 표에 없는 규칙 {rid}")
        elif rid not in used_units.get(uid, set()):
            errors.append(f"단위 {uid}: 규칙 {rid} 의 격차 행 후보 칸에 {uid} 가 없다")
    if files and (not files.isdigit() or not 1 <= int(files) <= 10):
        errors.append(f"단위 {uid}: 예상 파일 수는 1~10 이어야 한다(한 PR 크기): '{files}'")
    ts = paths(tests)
    if tests and not ts:
        errors.append(f"단위 {uid}: 지킬 테스트에 백틱으로 감싼 테스트 파일이 없다")
    for p in ts:
        if not re.fullmatch(r"scripts/test/[a-z0-9_]+_test\.sh", p):
            errors.append(f"단위 {uid}: 지킬 테스트는 scripts/test/*_test.sh 여야 한다: {p}")
        elif not os.path.isfile(p):
            errors.append(f"단위 {uid}: 지킬 테스트 파일이 없다: {p}")
    if risk and risk not in ("낮음", "중간", "높음"):
        errors.append(f"단위 {uid}: 위험은 낮음·중간·높음 중 하나여야 한다: '{risk}'")
    if prio and prio not in ("1", "2", "3"):
        errors.append(f"단위 {uid}: 우선순위는 1·2·3 중 하나여야 한다: '{prio}'")
for u, rs in sorted(used_units.items()):
    if u not in uids:
        errors.append(f"격차 행 {', '.join(sorted(rs))}: 후보 단위 {u} 가 단위 표에 없다")
    else:
        listed = set(ids(next(r[2] for r in urows if r[0] == u)))
        for rid in sorted(rs - listed):
            errors.append(f"단위 {u}: 격차 행 {rid} 가 가리키는데 단위의 규칙 칸에 {rid} 가 없다")
for u in uids:
    if u not in used_units:
        errors.append(f"단위 {u}: 어느 격차 행도 가리키지 않는다")
for b in re.findall(r"^#### (M-\d+)[ \t]*$", cmds, re.M):
    if b not in used_blocks:
        errors.append(f"{b}: 어느 격차 행도 가리키지 않는 잰 명령이다")

# 3) 새 도구 제안: 없음, 또는 Why·How·Verify·Limit 표
tbody = section(garea, 3, "새 도구 제안")
if tbody is None:
    errors.append("'### 새 도구 제안' 소절이 없다")
elif not any(l.strip().startswith("|") for l in tbody.splitlines()):
    # 표가 없을 때만 '없음' 을 본다 — 표가 있으면 '없음' 줄이 있어도 표를 검사한다
    if not re.search(r"^없음\b", tbody.strip(), re.M):
        errors.append("새 도구 제안: 표 행도 '없음' 도 없다")
else:
    THEAD = ["도구", "왜 (Why)", "어떻게 (How)", "확인 (Verify)", "한계 (Limit)", "규칙"]
    trows = table(tbody, THEAD, "새 도구 제안")
    if not trows:
        errors.append("새 도구 제안: 표 행도 '없음' 도 없다")
    for r in trows:
        for rid in ids(r[5]):
            if rid not in gids:
                errors.append(f"새 도구 제안 '{r[0]}': 격차 표에 없는 규칙 {rid}")

for e in errors:
    print(e)
sys.exit(1 if errors else 0)
PY
}

DOC="${CONV_DOC:-docs/conventions.md}"
AREA="셸·Make"
mapfile -t TECHS < <(area_techs "$AREA")

t84_in_make_test() {
  # shellcheck disable=SC2016 # scripts/test.sh 의 줄 글자 그대로("$ROOT/…")를 찾는다 — 펼치지 않는다
  grep -qx '"$ROOT/scripts/test/conventions_test.sh"' scripts/test.sh || { echo "scripts/test.sh 가 conventions_test.sh 를 부르는 줄이 없다"; return 1; }
}

t84_tech_list() {
  [ "${#TECHS[@]}" -ge 2 ] || { echo "셸·Make 기술 목록이 비었다: ${TECHS[*]}"; return 1; }
  local list; list="$(printf '%s\n' "${TECHS[@]}")"
  if ! grep -qx Bash <<<"$list" || ! grep -qx Makefile <<<"$list"; then
    echo "Bash·Makefile 이 목록에 없다: ${TECHS[*]}"; return 1
  fi
}

t84_doc_ok() { conv_lint "$DOC" "$AREA" "${TECHS[@]}"; }

# 망가진 표본 문서로 검사기가 정말 잡는지 본다. 인자: 파이썬 정규식, 바꿀 글, 기대 오류 조각(첫 일치 하나만 바꾼다).  # ---- 4
t84_bites() {
  local pat="$1" repl="$2" want="$3" out
  mkdir -p "$TMP/docs"; [ -e "$TMP/backlog" ] || ln -s "$ROOT/backlog" "$TMP/backlog"
  PAT="$pat" REPL="$repl" python3 -c 'import os, re, sys; sys.stdout.write(re.sub(os.environ["PAT"], os.environ["REPL"], sys.stdin.read(), count=1, flags=re.M))' <"$DOC" >"$TMP/docs/bad.md"
  cmp -s "$DOC" "$TMP/docs/bad.md" && { echo "식이 문서를 바꾸지 못했다(표본이 맞지 않음): $pat"; return 1; }
  if out="$(conv_lint "$TMP/docs/bad.md" "$AREA" "${TECHS[@]}")"; then
    echo "망가뜨렸는데 통과했다: $pat"; return 1
  fi
  grep -qF -- "$want" <<<"$out" || { echo "기대한 오류가 없다: $want"; echo "$out"; return 1; }
}

GAP_DOC="${GAP_DOC:-docs/refactor-gap.md}"
# 영역마다 저장소에 두지 않기로 한 도구 설정 파일 이름(새 도구는 명령 인자로만 쓴다 — TASK-88#3)
SHELL_TOOL_CONFIGS='(^|/)(\.shellcheckrc|shellcheckrc|\.editorconfig)$'

t88_gap_ok() { gap_lint "$DOC" "$GAP_DOC" "$AREA"; }

# 망가진 격차 문서 사본으로 검사기가 정말 잡는지 본다. 인자: 파이썬 정규식, 바꿀 글, 기대 오류 조각.  # ---- 5
t88_bites() {
  local pat="$1" repl="$2" want="$3" out
  PAT="$pat" REPL="$repl" python3 -c 'import os, re, sys; sys.stdout.write(re.sub(os.environ["PAT"], os.environ["REPL"], sys.stdin.read(), count=1, flags=re.M))' <"$GAP_DOC" >"$TMP/gap-bad.md"
  cmp -s "$GAP_DOC" "$TMP/gap-bad.md" && { echo "식이 문서를 바꾸지 못했다(표본이 맞지 않음): $pat"; return 1; }
  if out="$(gap_lint "$DOC" "$TMP/gap-bad.md" "$AREA")"; then
    echo "망가뜨렸는데 통과했다: $pat"; return 1
  fi
  grep -qF -- "$want" <<<"$out" || { echo "기대한 오류가 없다: $want"; echo "$out"; return 1; }
}

BE_AREA="백엔드"
mapfile -t BE_TECHS < <(area_techs "$BE_AREA")
BE_WANT=("Java" "Spring Boot" "Spring Data JPA" "Gradle Kotlin DSL" "Flyway" "JUnit" "Testcontainers")
t85_tech_list() {
  [ "${BE_TECHS[*]}" = "${BE_WANT[*]}" ] || { echo "백엔드 기술 목록이 기대와 다르다: [${BE_TECHS[*]}] (기대 [${BE_WANT[*]}])"; return 1; }
}
t85_doc_ok() { conv_lint "$DOC" "$BE_AREA" "${BE_TECHS[@]}"; }
# 백엔드 절을 망가뜨린 사본으로 검사기가 잡는지 본다. t84_bites 가 읽는 AREA·TECHS 를 이 함수 안에서만 백엔드로 바꾼다.  # ---- 6
t85_bites() {
  local AREA="$BE_AREA"
  local -a TECHS=("${BE_TECHS[@]}")
  t84_bites "$@"
}

# 추적 파일 목록(표준 입력)에 셸 도구 설정 파일이 없으면 0.
no_tool_config() {
  local hits
  hits="$(grep -E "$SHELL_TOOL_CONFIGS")"
  [ -z "$hits" ] || { echo "도구 설정 파일이 추적돼 있다: $hits"; return 1; }
}
t88_no_tool_config() { no_tool_config < <(git ls-files); }
t88_no_tool_config_bites() {
  if printf 'scripts/a.sh\n.shellcheckrc\n' | no_tool_config >/dev/null; then
    echo ".shellcheckrc 를 통과시켰다"; return 1
  fi
  printf 'scripts/a.sh\ndocs/editorconfig.md\n' | no_tool_config
}

echo "# conventions (TASK-84)"
check "TASK-84#1 make test 가 conventions_test.sh 를 부른다" t84_in_make_test
check "TASK-84#1 출처 칸의 링크를 지우면 실패한다" t84_bites '^(\| SH-1 \|.*?)\]\(https://[^)]*\)' '\1]' "출처에 https 링크가 없다"
check "TASK-84#1 검사 칸을 비우면 실패한다" t84_bites '^(\| SH-1 \|.*)\|[^|]+\|\s*$' '\1| |' "'검사' 칸이 비었다"
check "TASK-84#1 근거 링크가 없는 문서를 가리키면 실패한다" t84_bites '\(<\.\./backlog/[^>]*>\)' '(../backlog/없는-문서.md)' "저장소 안 문서 파일이 아니거나 없다"
check "TASK-84#2 빌드·설정 파일에서 셸·Make 기술(Bash·Makefile)을 뽑는다" t84_tech_list
check "TASK-84#2 셸·Make 절과 기술마다 소절이 있다(TASK-84#3·#4 형식 검사 포함)" t84_doc_ok
check "TASK-84#2 기술 소절을 지우면 실패한다" t84_bites '^### Makefile$' '### 메이크' "'### Makefile' 소절이 없다"
check "TASK-84#3 등급이 공식·준공식이 아니면 실패한다" t84_bites '^(\| SH-1 \|.*)\| 준공식 \|' '\1| 블로그 |' "는 공식·준공식이 아니다"
check "TASK-84#3 확인 칸에 버전이 없으면 실패한다" t84_bites '^(\| SH-1 \|.*)\| (\d{4}-\d{2}-\d{2}) · [^|]*\|' '\1| \2 |' "확인 칸은 'YYYY-MM-DD · 버전'"
check "TASK-84#3 갈래가 doc-5 의 여섯 갈래가 아니면 실패한다" t84_bites '^\| SH-1 \| 구조 \|' '| SH-1 | 기타 |' "는 doc-5 의 여섯 갈래가 아니다"
check "TASK-84#3 출처가 등급의 허용 주소가 아니면 실패한다" t84_bites '^(\| SH-1 \|.*?)\]\(https://[^)]*\)' '\1](https://example.com/x)' "의 허용 주소가 아니다"
check "TASK-84#3 공식 출처를 준공식이라 하면 실패한다" t84_bites '^(\| MK-1 \|.*)\| 공식 \|' '\1| 준공식 |' "의 허용 주소가 아니다"
check "TASK-84#3 검사 칸이 정해진 꼴이 아니면 실패한다" t84_bites '^(\| SH-1 \|.*)\|[^|]+\|\s*$' '\1| - |' "는 사람 판단·(제안)·도구 이름"
check "TASK-84#3 규칙 ID 가 겹치면 실패한다" t84_bites '^\| SH-2 \|' '| SH-1 |' "ID 가 겹친다"
check "TASK-84#3 규칙 표 구분선이 없으면 실패한다" t84_bites '^\|---\|---\|---\|---\|---\|---\|---\|\n(\| SH-1)' '\1' "구분선"
check "TASK-84#4 부딪히는 관례가 없는 규칙 ID 를 가리키면 실패한다" t84_bites '^\| SH-6 함수' '| SH-99 함수' "있는 규칙 ID 로 시작하지 않는다"
check "TASK-84#4 근거 칸에 링크가 없으면 실패한다" t84_bites '^(\| SH-6 함수.*\| )\[TASK-68.*\|\s*$' '\1근거 없음 |' "근거 칸에 링크가 없다"
check "TASK-84#4 근거 링크가 #만 있거나 디렉터리면 실패한다" t84_bites '\(<\.\./backlog/[^>]*>\)' '(../backlog)' "문서 파일이 아니거나 없다"
check "TASK-84#4 부딪히는 관례 소절을 지우면 실패한다" t84_bites '^### 저장소 결정과 부딪히는 관례$' '### 기타' "부딪히는 관례' 소절이 없다"

echo "# conventions 백엔드 (TASK-85)"
check "TASK-85#1 빌드 파일에서 백엔드 기술 7개를 뽑는다" t85_tech_list
check "TASK-85#1 백엔드 절과 기술마다 소절이 있다(TASK-85#2·#3 형식 검사 포함)" t85_doc_ok
check "TASK-85#1 백엔드 절을 지우면 실패한다" t85_bites '^## 백엔드$' '## 서버' "'## 백엔드' 절이 없다"
check "TASK-85#1 기술 소절을 지우면 실패한다" t85_bites '^### Flyway$' '### 플라이웨이' "'### Flyway' 소절이 없다"
check "TASK-85#2 출처 칸의 링크를 지우면 실패한다" t85_bites '^(\| JV-1 \|.*?)\]\(https://[^)]*\)' '\1]' "출처에 https 링크가 없다"
check "TASK-85#2 확인 칸에 버전이 없으면 실패한다" t85_bites '^(\| SB-1 \|.*)\| (\d{4}-\d{2}-\d{2}) · [^|]*\|' '\1| \2 |' "확인 칸은 'YYYY-MM-DD · 버전'"
check "TASK-85#2 검사 칸을 비우면 실패한다" t85_bites '^(\| GR-1 \|.*)\|[^|]+\|\s*$' '\1| |' "'검사' 칸이 비었다"
check "TASK-85#2 공식 출처를 준공식이라 하면 실패한다" t85_bites '^(\| SB-1 \|.*)\| 공식 \|' '\1| 준공식 |' "의 허용 주소가 아니다"
check "TASK-85#2 출처가 등급의 허용 주소가 아니면 실패한다" t85_bites '^(\| FW-1 \|.*?)\]\(https://[^)]*\)' '\1](https://www.baeldung.com/x)' "의 허용 주소가 아니다"
check "TASK-85#3 부딪히는 관례가 없는 규칙 ID 를 가리키면 실패한다" t85_bites '^\| JV-10 ' '| JV-99 ' "있는 규칙 ID 로 시작하지 않는다"
check "TASK-85#3 근거 칸에 링크가 없으면 실패한다" t85_bites '^(\| JV-10 .*\| )\[TASK-68.*\|\s*$' '\1근거 없음 |' "근거 칸에 링크가 없다"
check "TASK-85#3 백엔드의 부딪히는 관례 소절을 지우면 실패한다" t85_bites '(^## 백엔드$[\s\S]*?)^### 저장소 결정과 부딪히는 관례$' '\1### 기타' "부딪히는 관례' 소절이 없다"

echo "# refactor-gap (TASK-88)"
check "TASK-88#1 격차 문서가 관례 규칙과 1:1 이고 칸이 정해진 꼴이다(TASK-88#2·#3 형식 포함)" t88_gap_ok
check "TASK-88#1 격차 행을 지우면 실패한다" t88_bites '^\| SH-5 \|.*\n' '' "SH-5: 관례 규칙인데 격차 행이 없다"
check "TASK-88#1 관례에 없는 규칙 행이면 실패한다" t88_bites '^\| SH-5 \|' '| SH-99 |' "관례 문서에 없는 규칙의 격차 행이다"
check "TASK-88#1 격차 행 순서가 바뀌면 실패한다" t88_bites '^(\| SH-1 \|.*\n)(\| SH-2 \|.*\n)' '\2\1' "순서가 관례 문서 규칙 순서와 다르다"
check "TASK-88#1 격차 칸이 수나 '격차 없음' 이 아니면 실패한다" t88_bites '^\| SH-3 \| 3 파일' '| SH-3 | 몇 파일' "격차 칸은"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#1 잰 방법이 정해진 꼴이 아니면 실패한다" t88_bites '^(\| SH-3 \|[^|]*\| )`[^`]*`' '\1대충 봤다' "잰 방법은"
check "TASK-88#1 명령 M-n 의 코드 블록이 없으면 실패한다" t88_bites '^(\| SH-6 \|[^|]*\| )명령 M-1' '\1명령 M-99' "'#### M-n' 소절과 bash 코드 블록이 없다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#1 표본 파일이 없으면 실패한다" t88_bites '표본: `scripts/k8s.sh`' '표본: `scripts/없는.sh`' "표본 파일이 없다"
check "TASK-88#1 격차가 없는데 후보가 있으면 실패한다" t88_bites '^(\| SH-5 \|.*\| )없음 \|$' '\1S1 |' "격차가 없는데 후보가"
check "TASK-88#2 격차가 있는데 후보가 없으면 실패한다" t88_bites '^(\| SH-3 \|.*\| )S2 \|$' '\1없음 |' "격차가 있는데 후보 단위가 없다"
check "TASK-88#2 단위 표에 없는 후보를 가리키면 실패한다" t88_bites '^(\| SH-3 \|.*\| )S2 \|$' '\1S99 |' "후보 단위 S99 가 단위 표에 없다"
check "TASK-88#2 예상 파일 수가 한 PR 크기(10)를 넘으면 실패한다" t88_bites '^(\| S1 \|[^|]*\|[^|]*\| )2 \|' '\g<1>11 |' "예상 파일 수는 1~10"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#2 지킬 테스트 파일이 없으면 실패한다" t88_bites '^(\| S2 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`scripts/test/nothere_test.sh`' "지킬 테스트 파일이 없다"
check "TASK-88#2 위험이 정해진 값이 아니면 실패한다" t88_bites '^(\| S1 \|.*\| )낮음 \| 1 \|$' '\1모름 | 1 |' "위험은 낮음·중간·높음"
check "TASK-88#2 우선순위가 정해진 값이 아니면 실패한다" t88_bites '^(\| S1 \|.*\| 낮음 \| )1 \|$' '\1급함 |' "우선순위는 1·2·3"
check "TASK-88#2 단위 규칙 칸과 격차 행 후보 칸이 어긋나면 실패한다" t88_bites '^(\| S2 \|[^|]*\| )SH-3' '\1SH-4' "후보 칸에 S2 가 없다"
check "TASK-88#3 도구 제안의 한계 칸을 비우면 실패한다" t88_bites '^(\| shfmt \|[^|]*\|[^|]*\|[^|]*\| )[^|]+\|' '\1 |' "'한계 (Limit)' 칸이 비었다"
check "TASK-88#3 도구 제안 표 머리가 Why·How·Verify·Limit 가 아니면 실패한다" t88_bites '\| 한계 \(Limit\) \|' '| 비고 |' "새 도구 제안: 표 머리가"
check "TASK-88#1 격차가 0 인데 수로 적으면 실패한다" t88_bites '^\| SH-3 \| 3 파일' '| SH-3 | 0 파일' "격차가 0 이면 '격차 없음' 으로 적는다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#1 잰 명령이 읽기 도구로 시작하지 않으면(예: true) 실패한다" t88_bites '^(\| SH-3 \|[^|]*\| )`[^`]*`' '\1`true`' "잰 명령은"
check "TASK-88#1 어느 행도 가리키지 않는 잰 명령 블록이 있으면 실패한다" t88_bites '^(\| SH-6 \|[^|]*\| )명령 M-1' '\1명령 M-2' "M-1: 어느 격차 행도 가리키지 않는 잰 명령이다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#2 지킬 테스트가 테스트 파일이 아니면(README.md) 실패한다" t88_bites '^(\| S2 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`README.md`' "지킬 테스트는 scripts/test/*_test.sh 여야 한다"
check "TASK-88#3 도구 소절에 '없음' 줄이 있어도 표는 검사한다" t88_bites '^(\| 도구 \|.*\n\|---.*\n)(\| ShellCheck[^|]*\|[^|]*\|[^|]*\|[^|]*\| )[^|]+\|' '없음\n\1\2 |' "'한계 (Limit)' 칸이 비었다"
check "TASK-88#3 셸 도구 설정 파일(.shellcheckrc·.editorconfig)이 저장소에 없다" t88_no_tool_config
check "TASK-88#3 도구 설정 파일 검사는 .shellcheckrc 를 잡고 비슷한 이름은 넘긴다" t88_no_tool_config_bites

echo "conventions: $passes passed, $failures failed"
[ "$failures" -eq 0 ]

# ======== 노트 ========
# 1 area_techs
#   설명: 문서가 다룰 기술을 사람이 적지 않고 저장소에서 뽑는다 — 추적 파일에 *.sh 가 있으면 Bash, Makefile 이 있으면 Makefile.
#   백엔드(TASK-85)는 backend/build.gradle.kts 의 플러그인·의존성 줄과 추적 파일(*.java·*.gradle.kts·db/migration/*.sql)로 뽑는다.
#   프론트·인프라 카드(TASK-86·87)가 case 갈래를 더한다.
# 2 conv_lint
#   설명: doc-5 의 표 형식(ID·갈래·규칙·출처·등급·확인·검사)을 기계로 본다. 규칙 내용이 맞는지는 독립 리뷰(DoD)의 몫이고, 여기서는 빈 칸·
#   https 출처·등급·'날짜 · 버전'·갈래 이름·ID 중복·근거 링크가 저장소 안 실제 파일인지만 본다.
# 3 gap_lint
#   설명: 격차 문서(docs/refactor-gap.md)의 셸·Make 절을 본다 — 격차 행이 관례 문서 규칙과 같은 ID·같은 순서로 1:1 인지, 격차 칸이
#   '<수> <단위>' 나 '격차 없음' 인지, 잰 방법이 백틱 명령·'명령 M-n'(그 소절과 bash 블록이 있어야)·'표본:'(파일이 있어야)인지,
#   후보 칸과 단위 표의 규칙 칸이 서로를 가리키는지, 단위마다 파일 수 1~10·있는 테스트 파일·위험·우선순위가 있는지,
#   도구 제안이 Why·How·Verify·Limit 표인지(표가 있으면 '없음' 줄이 있어도 표를 본다), 잰 명령이 읽기 도구로 시작하는지, 가리키지 않는 M-n 블록이 없는지.
#   한계: 명령을 돌려 수가 맞는지(도구 판이 달라 make test 에서 재현되지 않는 것이 있다), 칸 글에 알맹이가 있는지는 보지 않는다 — 독립 리뷰의 몫.
# 4 t84_bites
#   설명: 검사기가 늘 통과하는 가짜 녹색이 아닌지, 진짜 문서를 sed 로 한 군데 망가뜨린 사본에 돌려 기대한 오류가 나오는지 본다.
#   사본은 임시 디렉터리의 docs/ 에 두고 그 옆에 backlog 심볼릭 링크를 둬 상대 링크(../backlog/…)의 기준을 맞춘다.
#   sed 식이 아무것도 바꾸지 못하면(문서 모양이 바뀌어 표본이 빗나가면) 그것도 실패로 친다.
# 5 t88_bites
#   설명: t84_bites 와 같은 방식으로 격차 문서 사본을 한 군데 망가뜨려 기대한 오류가 나오는지 본다. 관례 문서는 진짜를 쓴다.
# 6 t85_bites
#   설명: t84_bites 를 그대로 쓰되 영역·기술 목록만 백엔드로 바꾼다. bash 의 local 은 부른 함수에도 보이므로(동적 범위) t84_bites 가 이 값을 읽는다.
#   셸·Make 절에도 같은 이름의 소절('저장소 결정과 부딪히는 관례')이 있어, 그 소절을 지우는 식은 '## 백엔드' 뒤의 것만 겨눈다.
