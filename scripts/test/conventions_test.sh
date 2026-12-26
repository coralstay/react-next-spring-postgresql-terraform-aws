#!/usr/bin/env bash
# ---
# title: conventions_test
# description: 관례 문서(docs/conventions.md) 형식 검사 — 영역 절·기술 소절이 빌드·설정 파일에서 뽑은 기술 목록과 맞는지, 규칙 행마다 출처 링크·등급·확인 날짜와 버전·검사 방법이 있는지, 저장소 결정과 부딪히는 관례가 실제 있는 문서를 가리키는지를 본다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# task: TASK-84
# created_date: '2026-12-26'
# updated_date: '2026-12-26'
# ---
# [왜] 리팩토링 기준인 관례 문서가 출처 없는 취향으로 흐르지 않게, 규칙마다 출처·등급·확인 판·검사 방법이 있는지 기계로 지킨다(TASK-84,
#   관례의 뜻·갈래·출처 등급은 backlog doc-5). 다룰 기술 목록은 사람이 적지 않고 저장소에서 뽑아 빠진 기술을 잡는다.
# [동작] 입력: docs/conventions.md(CONV_DOC 로 바꿀 수 있다) → 영역별 기술 목록을 git ls-files 로 뽑고 → 파이썬 검사기가 영역 절·기술 소절·
#   규칙 표 칸·부딪히는 관례 근거 링크를 본다 → 진짜 문서를 한 군데씩 망가뜨린 사본으로 검사기가 정말 잡는지 뒤집어 본다 → ok/FAIL 과 합계.
# [확인] 이 파일 자체가 검사다. scripts/test.sh 가 make test 에서 부른다(TASK-84#1).
# [한계] 형식만 본다 — 규칙 내용·출처가 맞는지는 독립 리뷰(TASK-84 DoD)의 몫. 지금은 셸·Make 영역만 있고 다른 영역은 TASK-85~87 이 더한다.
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
    "공식": ["https://www.gnu.org/software/bash/manual/", "https://www.gnu.org/software/make/manual/"],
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

# 망가진 표본 문서로 검사기가 정말 잡는지 본다. 인자: 파이썬 정규식, 바꿀 글, 기대 오류 조각(첫 일치 하나만 바꾼다).  # ---- 3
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

echo "conventions: $passes passed, $failures failed"
[ "$failures" -eq 0 ]

# ======== 노트 ========
# 1 area_techs
#   설명: 문서가 다룰 기술을 사람이 적지 않고 저장소에서 뽑는다 — 추적 파일에 *.sh 가 있으면 Bash, Makefile 이 있으면 Makefile.
#   다음 카드(백엔드·프론트·인프라)가 case 갈래를 더한다.
# 2 conv_lint
#   설명: doc-5 의 표 형식(ID·갈래·규칙·출처·등급·확인·검사)을 기계로 본다. 규칙 내용이 맞는지는 독립 리뷰(DoD)의 몫이고, 여기서는 빈 칸·
#   https 출처·등급·'날짜 · 버전'·갈래 이름·ID 중복·근거 링크가 저장소 안 실제 파일인지만 본다.
# 3 t84_bites
#   설명: 검사기가 늘 통과하는 가짜 녹색이 아닌지, 진짜 문서를 sed 로 한 군데 망가뜨린 사본에 돌려 기대한 오류가 나오는지 본다.
#   사본은 임시 디렉터리의 docs/ 에 두고 그 옆에 backlog 심볼릭 링크를 둬 상대 링크(../backlog/…)의 기준을 맞춘다.
#   sed 식이 아무것도 바꾸지 못하면(문서 모양이 바뀌어 표본이 빗나가면) 그것도 실패로 친다.
