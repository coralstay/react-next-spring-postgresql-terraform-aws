#!/usr/bin/env bash
# ---
# title: local-env
# description: 로컬 실행 타깃이 읽는 루트 env 파일을 셸 문법으로 읽어 이미 정의된 변수는 덮지 않는 export 문으로 출력한다 — 파일이 없으면 아무것도 내지 않고, 문법 오류면 실패
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2027-01-01'
# ---
# [설계 메모]
# 로컬 실행 타깃이 읽는 루트 env 파일(example.env 를 복사한 것)을 export 문으로 바꿔 출력한다 (TASK-35#4, OPS-41).
#   Makefile 의 LOCAL_ENV 가 `eval "$(./scripts/local-env.sh <파일>)"` 로 쓴다(dev-db, dev-storage, dev-db-down, backend-run, frontend-dev).
#   - 이미 정의된 변수(환경변수, make 명령줄 변수 — make 가 레시피 환경으로 export 한다)는 덮지 않는다. 빈 값으로 정의된 것도 그대로 둔다.
#     예: make dev-db POSTGRES_PORT=5433 은 파일의 POSTGRES_PORT 보다 우선한다.
#   - 값은 셸 문법으로 읽는다(`. 파일` — 주석·빈 줄·export KEY=…·따옴표). 키는 `KEY=`·`export KEY=` 로 시작하는 줄에서 찾는다.
#   - 파일이 없으면 아무것도 출력하지 않는다. 파일 문법 오류면 1 로 끝난다(레시피도 실패 — 조용히 기본값으로 돌지 않게).
# 사용: scripts/local-env.sh [파일]   (기본: 현재 디렉터리의 env 파일)
set -euo pipefail

file="${1:-.env}"
[ -f "$file" ] || exit 0
case "$file" in /*) ;; *) file="./$file" ;; esac

preset=$'\n'"$(compgen -e)"$'\n'  # ---- 1
keys_out="$(sed -nE 's/^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=.*/\2/p' "$file" | awk '!seen[$0]++')"  # ---- 2
keys=(); [ -z "$keys_out" ] || mapfile -t keys <<<"$keys_out"

out="$(
  set +u
  # shellcheck disable=SC1090 # 사용자 로컬 파일
  . "$file" >/dev/null || exit 1
  for k in "${keys[@]}"; do
    case "$preset" in *$'\n'"$k"$'\n'*) continue ;; esac
    v="${!k-}"
    printf "export %s='%s'\n" "$k" "${v//\'/\'\\\'\'}"
  done
)" || { echo "local-env: $file 을 읽지 못했다(셸 문법 — 값에 공백·특수문자가 있으면 따옴표로 감싼다)" >&2; exit 1; }
printf '%s\n' "$out"

# ======== 노트 ========
# 1 이미 정의된 변수 목록
#   설명: env 파일을 읽기 전에 환경에 있는 변수 이름을 먼저 모은다. 파일을 source 한 뒤에 모으면 파일이 만든 변수와 섞여 무엇을 덮지 말아야 할지 알 수 없다.
# 2 키 목록
#   설명: env 파일에서 변수 이름을 처음 나온 순서로 한 번씩 뽑아 배열로 둔다. 명령 치환(keys_out)을 거쳐 sed·awk 가 실패하면 pipefail 로 여기서 멈추고,
#   이름이 하나도 없으면 빈 배열로 둔다(빈 문자열을 mapfile 하면 빈 이름 하나가 생겨 간접 참조가 깨진다).
