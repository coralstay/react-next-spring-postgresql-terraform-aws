#!/usr/bin/env bash
# ---
# title: _lib
# description: 배포 스크립트 공통 함수 — DRY_RUN 이면 명령을 인용해 출력만 하는 run, 필수 환경변수 확인, git sha 이미지 태그 결정(커밋 안 된 변경·잘못된 태그 형식은 거부)
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2026-11-06'
# ---
# [설계 메모] 배포 스크립트 공통 함수 (TASK-17). source 해서 쓴다.
# DRY_RUN=1 이면 aws·docker·npm 명령을 "[dry-run] ..." 로 출력만 하고 실행하지 않는다.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT

die() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "==> $*" >&2; }
is_dry_run() { [[ "${DRY_RUN:-0}" = 1 ]]; }

quote_args() {  # ---- 1
  local out="" a
  for a in "$@"; do
    if [[ "$a" =~ ^[A-Za-z0-9_./:=@%+,-]+$ ]]; then
      out+="$a "
    else
      out+="'${a//\'/\'\\\'\'}' "
    fi
  done
  printf '%s' "${out% }"
}

run() {  # ---- 2
  if is_dry_run; then
    printf '[dry-run] %s\n' "$(quote_args "$@")"
  else
    "$@"
  fi
}

require_vars() {  # ---- 3
  local v missing=()
  for v in "$@"; do [[ -n "${!v:-}" ]] || missing+=("$v"); done
  [[ "${#missing[@]}" -eq 0 ]] || die "필요한 환경변수가 없다: ${missing[*]} (로컬: make 타깃이 scripts/tf-outputs.sh 로 채운다, CI: 리포 variables)"
}

resolve_image_tag() {  # ---- 4
  if [[ -n "${IMAGE_TAG:-}" ]]; then
    :
  else
    if [[ "${ALLOW_DIRTY:-0}" != 1 ]] && [[ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]]; then
      die "커밋 안 된 변경이 있다. 이미지 태그(git sha)가 내용과 달라지니 커밋하거나 ALLOW_DIRTY=1 / IMAGE_TAG 를 준다"
    fi
    IMAGE_TAG="$(git -C "$ROOT" rev-parse --short=12 HEAD)"
  fi
  [[ "$IMAGE_TAG" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]] || die "이미지 태그 형식이 잘못됐다: $IMAGE_TAG"
  export IMAGE_TAG
}

# ======== 노트 ========
# 1 quote_args
#   설명: DRY_RUN 출력이 그대로 복사해 실행할 수 있는 명령 줄이 되게 인용한다. 안전한 문자만이면 그대로, 아니면 작은따옴표로 감싸고 안의 ' 는 '\'' 로 바꾼다.
#   deploy_test.sh 가 이 출력 줄을 글자 그대로 비교한다.
# 2 run <명령...>
#   설명: 부작용이 있는 명령은 모두 이것으로 부른다. DRY_RUN=1 이면 "[dry-run] ..." 한 줄만 찍고 실행하지 않아, AWS 자격 증명 없이 배포 절차를 확인할 수 있다.
# 3 require_vars VAR...
#   설명: 빈 변수를 한 번에 모아 이름을 모두 알리고 실패한다. 로컬은 make 가 tf-outputs.sh 로, CI 는 리포 variables 로 채운다는 안내를 붙인다.
# 4 resolve_image_tag
#   설명: IMAGE_TAG 가 있으면 그것, 없으면 git short sha(12)다. 커밋 안 된 변경이 있으면 태그가 내용과 달라지므로 거부한다(ALLOW_DIRTY=1 로 무시).
#   태그 형식(Docker 태그 규칙, 128자 이내)이 아니면 실패한다.
