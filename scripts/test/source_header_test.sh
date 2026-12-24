#!/usr/bin/env bash
# ---
# title: source_header_test
# description: source-header 적용(TASK-68) 테스트 — 검사기 selftest(표식·노트 누락과 코드 변경을 잡는지), .mailmap 작성자, 헤더 필드·description, shebang·지시 주석·Flyway 불변, 본문 노트 표식 1:1, 코드 불변, lint --strict(도구가 있을 때), 카드 노트의 DoD 기록, 대상에 빌드 산출물 없음
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# task: TASK-68
# created_date: '2026-11-21'
# updated_date: '2026-12-24'
# ---
# [설계 메모] 소스 헤더 테스트 (TASK-68). scripts/test.sh 가 호출한다.
#   - source-header 실행 파일은 맥에만 있다. VM·CI 에서도 돌도록 검사는 scripts/test/source_header_check.py(python3 표준 라이브러리)가 한다.
#     실행 파일이 PATH 에 있으면 lint --strict 도 돌린다(없으면 건너뛴다).
#   - BASE 는 헤더 작업 전 커밋이다. 코드 불변·Flyway 불변을 이 커밋과 비교한다.
#   - END 는 TASK-68 Done 커밋이다. 코드 불변·지시 주석 검사는 BASE..END 두 커밋끼리만 비교하는 고정된 역사적 증명이다.
#     작업 트리와 비교하면 TASK-68 뒤의 정상적인 코드 변경이 모두 커밋 훅(make test)에서 막힌다(TASK-36 에서 실제로 막혔다).
#     헤더·description·표식·Flyway 는 계속 지금 트리를 본다. 앞으로 주석 전용 작업은 `code-unchanged <작업 전 커밋>`
#     (END 생략 = 작업 트리 비교)을 직접 돌리거나, 그 카드의 테스트에 범위를 고정해 둔다.
#   - description 은 2단계(서브에이전트 초안)에서 채운다 — 그전에는 빈 개수를 이름에 보이며 실패한다.
#   - D2(make test 녹색)·D4(description 무작위 표본 30개 × 3회차 검토)는 코드로 확인할 수 없어 카드 Implementation Notes 의
#     기록을 본다(TASK-69 방식).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1

BASE=0257997
END=d922b28  # ---- 1
CHECK=(python3 scripts/test/source_header_check.py)

failures=0
passes=0

check() {
  local name="$1" out; shift
  if out="$("$@" 2>&1)"; then
    passes=$((passes + 1)); echo "  ok   - $name"
  else
    failures=$((failures + 1)); echo "  FAIL - $name"
    [ -n "$out" ] && printf '%s\n' "$out" | tail -n 20 | sed 's/^/         /'  # ---- 2
  fi
}

card_notes() {
  local card; card="$(find backlog/tasks -maxdepth 1 -name 'task-68 -*.md' | head -n1)"
  [ -n "$card" ] || { echo "TASK-68 카드 없음"; return 1; }
  NEEDLE="$1" awk '/^## Implementation Notes/ { f = 1 } f && index($0, ENVIRON["NEEDLE"]) { ok = 1 } END { exit !ok }' "$card"  # 파이프 없이(TASK-81: SIGPIPE)
}

mailmap_only_coralstay() {
  local names; names="$(git log --use-mailmap --format=%aN | sort -u)"
  [ "$names" = "coralstay" ] || { echo "mailmap 뒤 작성자: $names"; return 1; }
}

lint_strict() { source-header lint --strict .; }

echo "source-header tests"

check "TASK-68 BASE($BASE) 커밋이 있다" git cat-file -e "$BASE^{commit}"
check "TASK-68 END($END) 커밋이 있다" git cat-file -e "$END^{commit}"
check "TASK-68 검사기 자체 테스트(selftest)" "${CHECK[@]}" selftest

# == AC/DoD ==

# TASK-68#1 .mailmap 을 저장소에 두어 다른 클론·CI 에서도 authors 가 coralstay 로 나온다
check "TASK-68#1 저장소 .mailmap 이 있다" test -f .mailmap
check "TASK-68#1 git log --use-mailmap 작성자가 coralstay 뿐" mailmap_only_coralstay

# TASK-68#2 저장소 LICENSE 는 AGPL-3.0 본문(헤더의 license: AGPL-3.0-only 와 맞는다)
check "TASK-68#2 LICENSE 가 GNU AGPL v3 본문이다" sh -c 'grep -q "GNU AFFERO GENERAL PUBLIC LICENSE" LICENSE && grep -q "Version 3, 19 November 2007" LICENSE'

# TASK-68#3 .source-header.json 대상 파일마다 헤더(필수 필드·license=AGPL-3.0-only), lint 오류 0
check "TASK-68#3 .source-header.json 이 있다" test -f .source-header.json
check "TASK-68#3 대상 파일마다 헤더(title·authors·license=AGPL-3.0-only·status·created_date·updated_date)" "${CHECK[@]}" headers
desc_missing="$("${CHECK[@]}" desc-missing 2>/dev/null || echo '?')"
check "TASK-68#3 description 이 모두 채워졌다(빈 것 ${desc_missing}개)" test "$desc_missing" = 0
check "TASK-68#3 shebang 첫 줄·'use client' 첫 문장·지시 주석이 BASE 그대로(BASE..END)" "${CHECK[@]}" directives "$BASE" "$END"
check "TASK-68#3 Flyway 마이그레이션은 헤더 없이 BASE 와 바이트가 같다(체크섬 불변)" "${CHECK[@]}" flyway "$BASE"
if command -v source-header >/dev/null 2>&1; then
  check "TASK-68#3 source-header lint --strict . 오류 0" lint_strict
  check "TASK-68#D1 source-header lint --strict . 오류 0" lint_strict
else
  echo "  skip - TASK-68#3·TASK-68#D1 source-header lint (실행 파일 없음 — 맥에서만 돈다)"
fi

# TASK-68#4 줄 끝 '---- N' 표식은 파일마다 1부터 연속, 하단 노트와 1:1. 주석·헤더 외 코드 줄은 BASE 그대로
check "TASK-68#4 표식 번호 1..k 연속, 노트 1..k 일대일, 표식 없으면 노트 구역 없음" "${CHECK[@]}" markers
check "TASK-68#4 주석·헤더·노트·빈 줄을 뺀 코드 줄이 BASE 와 같다(BASE..END)" "${CHECK[@]}" code-unchanged "$BASE" "$END"

check "TASK-68#D2 make test 녹색 요약(all tests passed)이 노트에 있다" card_notes "make test(VM) all tests passed"
check "TASK-68#D3 표식 연속·노트 1:1 확인" "${CHECK[@]}" markers
check "TASK-68#D3 git diff 에 주석·헤더 외 코드 변경 없음(BASE..END)" "${CHECK[@]}" code-unchanged "$BASE" "$END"
for round in 1 2 3; do
  check "TASK-68#D4 description 표본 검토 ${round}회차 기록이 노트에 있다" card_notes "description 표본 검토 ${round}회차"
done

# == Coverage ==

check "source-header 대상에 빌드 산출물·무시된 파일이 없다" sh -c '! "$@" selected | grep -E "(^|/)(node_modules|build|\.next|out|coverage|\.terraform)/"' _ "${CHECK[@]}"

echo "source-header: $passes passed, $failures failed"
[ "$failures" -eq 0 ]

# ======== 노트 ========
# 1 END 로 범위를 고정
#   설명: 코드 불변·지시 주석 검사는 TASK-68 자신의 변경(BASE..END)만 증명하면 된다. END 없이 작업 트리와 비교하면 이후 카드의 코드 변경이 전부 이 테스트에 걸려 커밋이 막힌다.
# 2 실패 출력은 끝 20줄만
#   설명: 검사기는 문제마다 file:line 을 한 줄씩 찍는다. 실패할 때 끝 20줄을 보여 줘 어느 파일·줄인지 테스트 로그에서 바로 보이게 하고, 수백 줄로 로그가 넘치지 않게 자른다.
