#!/usr/bin/env bash
# ---
# title: smoke_test
# description: 배포 스모크 테스트(make smoke) — SMOKE_BASE_URL 에 health UP·HTML no-cache·정적 자산 immutable·CSRF 쿠키·글 목록 JSON 5개를 읽기로만 확인하고, 주소가 없으면 SKIP 하고 0 으로 끝난다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2026-12-24'
# ---
# [설계 메모]
# 배포 스모크 테스트 (TASK-18#1). 배포된 환경(CloudFront 주소)을 읽기 위주로 확인한다.
#   SMOKE_BASE_URL=https://dxxxx.cloudfront.net make smoke
# SMOKE_BASE_URL 이 없으면 SKIP 을 출력하고 0 으로 끝난다(make test 에서는 deploy_test.sh 가 가짜 서버로 이 스크립트를 검증한다).
#
# TASK-18#1 확인 항목:
#   1) GET /api/actuator/health → 200 + "status":"UP"            (CloudFront /api/* → EC2 → Spring)
#   2) GET /                      → 200 HTML + Cache-Control no-cache (deploy-frontend 의 HTML 캐시 헤더)
#   3) / 가 참조하는 /_next/static/* 자산 → 200 + Cache-Control immutable
#   4) GET /api/auth/csrf         → Set-Cookie XSRF-TOKEN          (쿠키가 CloudFront 를 통과한다)
#   5) GET /api/posts             → 200 JSON(items)                (DB 까지 왕복)
# 선택: SMOKE_TIMEOUT(초, 기본 20)
set -uo pipefail

base="${SMOKE_BASE_URL:-}"
base="${base%/}"
if [ -z "$base" ]; then
  echo "SKIP - SMOKE_BASE_URL 이 없다 (예: SMOKE_BASE_URL=https://dxxxx.cloudfront.net make smoke)"
  exit 0
fi
timeout="${SMOKE_TIMEOUT:-20}"

failures=0
passes=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

ok() { passes=$((passes + 1)); echo "  ok   - $1"; }
fail() {
  failures=$((failures + 1)); echo "  FAIL - $1"
  shift
  [ $# -gt 0 ] && printf '%s\n' "$@" | sed 's/^/         | /'
  return 0
}

fetch() {  # ---- 1
  curl -sS --max-time "$timeout" -o "$TMP/$1.b" -D "$TMP/$1.h" -w '%{http_code}' "$base$2" 2>"$TMP/$1.err" || true
}
header() { grep -i "^$2:" "$TMP/$1.h" | sed -E "s/^[^:]+:[[:space:]]*//" | tr -d '\r'; }  # ---- 2

echo "smoke: $base"

code="$(fetch health /api/actuator/health)"  # ---- 3
if [ "$code" = 200 ] && grep -Eq '"status"[[:space:]]*:[[:space:]]*"UP"' "$TMP/health.b"; then
  ok "TASK-18#1 GET /api/actuator/health → 200 UP"
else
  fail "TASK-18#1 GET /api/actuator/health → 200 UP" "status=$code" "$(head -c 300 "$TMP/health.b" 2>/dev/null)" "$(cat "$TMP/health.err")"
fi

code="$(fetch index /)"  # ---- 4
ctype="$(header index content-type)"
cache="$(header index cache-control)"
if [ "$code" = 200 ] && grep -qi 'text/html' <<<"$ctype" && grep -qi 'no-cache' <<<"$cache"; then
  ok "TASK-18#1 GET / → 200 HTML + Cache-Control no-cache"
else
  fail "TASK-18#1 GET / → 200 HTML + Cache-Control no-cache" "status=$code content-type=$ctype cache-control=$cache"
fi

asset="$(grep -Eo '/_next/static/[^"'"'"' )]+\.(js|css)' "$TMP/index.b" 2>/dev/null | head -n 1)"  # ---- 5
if [ -z "$asset" ]; then
  fail "TASK-18#1 /_next/static 자산 → 200 + immutable" "/ 의 HTML 에서 /_next/static/*.js|css 참조를 찾지 못했다"
else
  code="$(fetch asset "$asset")"
  cache="$(header asset cache-control)"
  if [ "$code" = 200 ] && grep -qi 'immutable' <<<"$cache"; then
    ok "TASK-18#1 $asset → 200 + immutable"
  else
    fail "TASK-18#1 /_next/static 자산 → 200 + immutable" "$asset status=$code cache-control=$cache"
  fi
fi

code="$(fetch csrf /api/auth/csrf)"  # ---- 6
if [ "$code" = 200 ] && grep -q '^XSRF-TOKEN=' <<<"$(header csrf set-cookie)"; then
  ok "TASK-18#1 GET /api/auth/csrf → Set-Cookie XSRF-TOKEN"
else
  fail "TASK-18#1 GET /api/auth/csrf → Set-Cookie XSRF-TOKEN" "status=$code set-cookie=$(header csrf set-cookie | cut -d= -f1 | tr '\n' ' ')"
fi

code="$(fetch posts /api/posts)"  # ---- 7
ctype="$(header posts content-type)"
if [ "$code" = 200 ] && grep -qi 'application/json' <<<"$ctype" && grep -q '"items"' "$TMP/posts.b"; then
  ok "TASK-18#1 GET /api/posts → 200 JSON"
else
  fail "TASK-18#1 GET /api/posts → 200 JSON" "status=$code content-type=$ctype" "$(head -c 300 "$TMP/posts.b" 2>/dev/null)"
fi

echo "smoke: ${passes} passed, ${failures} failed"
[ "$failures" -eq 0 ]

# ======== 노트 ========
# 1 fetch <이름> <경로>
#   설명: 헤더는 $TMP/<이름>.h, 본문은 $TMP/<이름>.b 에 남기고 상태 코드만 표준출력으로 낸다. curl 오류는 실패로 끝내지 않고 .err 에 모아 FAIL 줄에 보인다.
# 2 header <이름> <헤더 이름>
#   설명: 저장해 둔 응답에서 그 헤더 값을 대소문자 무시로 꺼낸다. Set-Cookie 처럼 여러 줄이면 모두 돌려주고 \r 은 지운다.
# 3 1) health
#   설명: CloudFront /api/* → EC2 → Spring 경로가 살아 있는지 본다. 200 이고 본문의 "status" 가 "UP" 이어야 한다.
# 4 2) index HTML
#   설명: deploy-frontend 가 HTML 을 no-cache 로 올렸는지 본다. 캐시되면 새 배포 뒤에도 옛 HTML 이 옛 청크를 가리킨다.
# 5 3) 해시가 붙은 정적 자산
#   설명: 경로를 고정하지 않고 / 의 HTML 이 참조하는 첫 /_next/static/*.js|css 를 골라, 200 + immutable 인지 본다. 참조가 없으면 그것도 실패다.
# 6 4) CSRF 쿠키
#   설명: Set-Cookie 의 XSRF-TOKEN 이 CloudFront 를 통과하는지 본다. 쿠키 값은 출력하지 않고 이름만 보인다.
# 7 5) 글 목록 JSON
#   설명: 200 JSON 에 items 가 있어야 한다. DB 까지 왕복이 되는지 확인하는 마지막 항목이다.
