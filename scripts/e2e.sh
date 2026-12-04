#!/usr/bin/env bash
# ---
# title: e2e
# description: make e2e — 떠 있는 k3s 를 멈추고 SonarQube 가 떠 있거나 포트가 쓰이면 거부한 뒤, 격리된 로컬 스택(PostgreSQL·MinIO·백엔드·next dev)과 관리자 시드를 띄우고 첨부 경로(백엔드 → MinIO)를 데운 뒤 Playwright 시나리오를 돌리고 정리한다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2026-11-30'
# ---
# [설계 메모]
# Playwright E2E (TASK-18#5): 실제 로컬 스택을 띄워 frontend/e2e 시나리오를 돌리고 내린다. make e2e 가 부른다(make test 에는 없다 — 느리다).
#   0) 맥이면 전부 개발 VM 안에서 돈다(TASK-36#9). 결과·스크린샷은 VM 의 /repo/frontend/e2e/artifacts 에 남는다(rsync 대상 아님)
#   1) PostgreSQL + MinIO: podman compose(없으면 docker compose) 별도 프로젝트(board-e2e, 포트 55432·59000) — 개발용 컨테이너와 안 겹치고, 매번 빈 DB
#   2) 백엔드: bootJar → java -jar (:18080, SMS_PROVIDER=console, ADMIN_EMAIL). 로그는 frontend/e2e/artifacts/backend.log
#      (휴대폰 OTP 시나리오가 이 로그의 "[SMS console] ... 인증번호 NNNNNN" 줄에서 코드를 읽는다)
#      관리자: ADMIN_EMAIL 로 API 가입 → 백엔드 재시작(기동 시 승격, TASK-21#3). 시나리오는 그 계정으로 로그인한다
#   3) 프론트: next dev (:3100, /api → :18080 프록시). 같은 frontend 디렉터리의 next dev 는 하나만 뜬다 — make frontend-dev 는 먼저 끈다
#   4) 첨부 경로 데우기(관리자 presign → confirm, 백엔드 → MinIO 확인) → npx playwright install chromium(처음 한 번 받는다) → npx playwright test (chromium) → 결과·스크린샷 frontend/e2e/artifacts/ (gitignore)
#   끝나면(성공·실패 모두) 프로세스를 끄고 compose down -v. 백엔드·next dev 는 각자 프로세스 그룹으로 띄워 그 그룹만
#   TERM → E2E_STOP_TIMEOUT(기본 10초) 안에 안 끝나면 KILL 한다(scripts/_proc.sh, TASK-35#2). 포트로 찾아 죽이지 않는다.
# 인자는 playwright test 에 그대로 넘긴다. 예: make e2e E2E_ARGS="--headed"   ./scripts/e2e.sh -g "OTP"
# 선택: E2E_KEEP=1 이면 끝나도 스택을 내리지 않는다(디버깅). 남긴 프로세스 그룹은 frontend/e2e/artifacts/kept-pids 에 적고,
#   다음 실행이 시작할 때 그 그룹(시작 시각이 같은 것만)을 끄고 compose down -v 한 뒤 진행한다.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# TASK-36#9 맥에는 컨테이너 런타임이 없다 — 맥이면 VM 사전 검사(신원 확인)·동기화 뒤 VM 안에서 같은 make e2e 를 돌린다(Playwright 까지 VM)
# shellcheck source=scripts/_vm.sh
source "$ROOT/scripts/_vm.sh"
E2E_REMOTE="./scripts/e2e.sh"; for a in "$@"; do E2E_REMOTE+=" $(vm_q "$a")"; done
vm_proxy_if_mac "$E2E_REMOTE"  # ---- 1
FRONTEND="$ROOT/frontend"
ART="$FRONTEND/e2e/artifacts"
KEPT="$ART/kept-pids"
# shellcheck source=scripts/_proc.sh
source "$ROOT/scripts/_proc.sh"
PROC_STOP_TIMEOUT="${E2E_STOP_TIMEOUT:-10}"

E2E_WEB_PORT="${E2E_WEB_PORT:-3100}"
E2E_API_PORT="${E2E_API_PORT:-18080}"
export POSTGRES_PORT="${E2E_POSTGRES_PORT:-55432}"
export MINIO_PORT="${E2E_MINIO_PORT:-59000}"
export MINIO_CONSOLE_PORT="${E2E_MINIO_CONSOLE_PORT:-59001}"
export POSTGRES_DB=board POSTGRES_USER=board POSTGRES_PASSWORD=board
export MINIO_ROOT_USER=minioadmin MINIO_ROOT_PASSWORD=minioadmin
export UPLOADS_BUCKET=board-uploads
export E2E_BASE_URL="http://localhost:$E2E_WEB_PORT"
export E2E_ADMIN_EMAIL="${E2E_ADMIN_EMAIL:-admin-e2e@example.com}"
export E2E_ADMIN_PASSWORD="${E2E_ADMIN_PASSWORD:-e2e-admin-1234}"
export E2E_ADMIN_NICKNAME="${E2E_ADMIN_NICKNAME:-관리자e2e}"
export E2E_BACKEND_LOG="$ART/backend.log"
export PUBLIC_BASE_URL="$E2E_BASE_URL"  # ---- 2

log() { echo "==> $*" >&2; }
die() { echo "ERROR: $*" >&2; exit 1; }

compose() {  # ---- 3
  local cli=docker; command -v podman >/dev/null 2>&1 && cli=podman
  "$cli" compose -p board-e2e -f "$ROOT/docker-compose.yml" -f "$FRONTEND/e2e/docker-compose.e2e.yml" "$@"
}

# TASK-36#6 VM 안 k3s 가 떠 있으면 먼저 멈춘다(compose·백엔드·next dev 와 동시에 띄우지 않는다 — 메모리)
"$ROOT/scripts/k8s.sh" stop-if-running "make e2e"
# TASK-67#2 SonarQube 가 떠 있으면 거부한다(B1)
"$ROOT/scripts/sonar.sh" refuse-if-running "make e2e"

if [ -f "$KEPT" ]; then  # ---- 4
  log "이전 E2E_KEEP=1 실행이 남긴 스택을 정리한다 ($KEPT)"
  proc_stop_recorded "$KEPT"
  compose down -v --remove-orphans >/dev/null 2>&1 || true
fi

port_busy() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }  # ---- 5
for p in "$E2E_WEB_PORT" "$E2E_API_PORT" "$POSTGRES_PORT" "$MINIO_PORT" "$MINIO_CONSOLE_PORT"; do
  port_busy "$p" && die "포트 $p 를 이미 쓰고 있다(이전 e2e 가 남았으면 podman compose -p board-e2e down -v)"
done
# node_modules 가 없거나 lock 이 바뀌었으면 npm ci (TASK-35#3)
"$ROOT/scripts/frontend-deps.sh"

rm -rf "$ART"
mkdir -p "$ART"
cleanup() {
  local rc=$?
  if [ "${E2E_KEEP:-0}" = 1 ]; then
    proc_record "$KEPT"
    log "E2E_KEEP=1: 스택을 남긴다 (프로세스 그룹: ${PROC_PIDS[*]:-} → $KEPT, 다음 실행이 정리한다)"
    exit "$rc"
  fi
  log "정리"
  proc_stop_all  # ---- 6
  compose down -v --remove-orphans >/dev/null 2>&1 || true
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

wait_http() {  # ---- 7
  local name="$1" url="$2" limit="$3" start
  start=$(date +%s)
  until curl -fsS -o /dev/null --max-time 60 "$url" 2>/dev/null; do
    [ $(( $(date +%s) - start )) -lt "$limit" ] || die "$name 이 ${limit}초 안에 뜨지 않았다: $url (로그: $ART)"
    sleep 2
  done
  log "$name ok ($(( $(date +%s) - start ))s)"
}

log "PostgreSQL + MinIO (board-e2e, :$POSTGRES_PORT, :$MINIO_PORT)"
compose up -d --wait postgres minio
compose run --rm minio-init >/dev/null

log "백엔드 빌드 (bootJar)"
(cd "$ROOT/backend" && ./gradlew bootJar --no-daemon --console=plain -q)
jar="$(find "$ROOT/backend/build/libs" -name '*.jar' ! -name '*-plain.jar' | head -n 1)"
[ -n "$jar" ] || die "bootJar 결과가 없다"

start_backend() {  # ---- 8
  log "백엔드 :$E2E_API_PORT (SMS_PROVIDER=console, ADMIN_EMAIL=$E2E_ADMIN_EMAIL) → $E2E_BACKEND_LOG"
  proc_start env -i PATH="$PATH" HOME="$HOME" ${JAVA_HOME:+JAVA_HOME="$JAVA_HOME"} \
    SERVER_PORT="$E2E_API_PORT" \
    DB_URL="jdbc:postgresql://localhost:$POSTGRES_PORT/board" DB_USERNAME=board DB_PASSWORD=board \
    JWT_SECRET="e2e-only-jwt-signing-key-0123456789abcdef" \
    OTP_HASH_KEY="e2e-only-otp-hash-key-0123456789abcdef0123" \
    COOKIE_SECURE=false \
    ADMIN_EMAIL="$E2E_ADMIN_EMAIL" \
    PUBLIC_BASE_URL="$PUBLIC_BASE_URL" \
    SMS_PROVIDER=console SMS_DEFAULT_REGION=KR \
    UPLOADS_BUCKET="$UPLOADS_BUCKET" UPLOADS_REGION=us-east-1 \
    UPLOADS_ENDPOINT="http://localhost:$MINIO_PORT" UPLOADS_PATH_STYLE=true \
    UPLOADS_ACCESS_KEY=minioadmin UPLOADS_SECRET_KEY=minioadmin \
    UPLOADS_PUBLIC_BASE_PATH="http://localhost:$MINIO_PORT/$UPLOADS_BUCKET/uploads/" \
    UPLOADS_API_CALL_TIMEOUT=30s UPLOADS_API_CALL_ATTEMPT_TIMEOUT=10s \
    java -jar "$jar" >>"$E2E_BACKEND_LOG" 2>&1  # ---- 9
  backend_pid=$PROC_LAST
}

start_backend
wait_http "백엔드" "http://localhost:$E2E_API_PORT/api/actuator/health" 180

# 첫 ADMIN (TASK-21#3): 가입만으로는 ADMIN 이 되지 않고 기동 시 이미 있는 계정만 올린다. 운영 절차(관리자 가입 → 확인 → 재시작)
# 그대로 ADMIN_EMAIL 로 가입한 뒤 백엔드를 다시 띄운다. 시나리오는 이 계정으로 로그인한다.
log "관리자 시드: $E2E_ADMIN_EMAIL 가입 → 백엔드 재시작"
cookies="$ART/admin-cookies.txt"  # ---- 10
curl -fsS -o /dev/null -c "$cookies" "http://localhost:$E2E_API_PORT/api/auth/csrf"
xsrf="$(awk '$6 == "XSRF-TOKEN" { print $7 }' "$cookies")"
[ -n "$xsrf" ] || die "XSRF-TOKEN 쿠키를 받지 못했다"
code=$(curl -sS -o "$ART/admin-signup.json" -w '%{http_code}' -b "$cookies" -X POST "http://localhost:$E2E_API_PORT/api/auth/signup" \
  -H 'Content-Type: application/json' -H "X-XSRF-TOKEN: $xsrf" \
  --data "{\"email\":\"$E2E_ADMIN_EMAIL\",\"password\":\"$E2E_ADMIN_PASSWORD\",\"nickname\":\"$E2E_ADMIN_NICKNAME\"}")
[ "$code" = 201 ] || [ "$code" = 409 ] || die "관리자 가입 실패: HTTP $code ($(cat "$ART/admin-signup.json"))"
proc_stop "$backend_pid"
start_backend

log "프론트 next dev :$E2E_WEB_PORT → $ART/next.log"
run_next_dev() {
  cd "$FRONTEND" && BACKEND_URL="http://localhost:$E2E_API_PORT" NEXT_TELEMETRY_DISABLED=1 \
    exec node node_modules/next/dist/bin/next dev -p "$E2E_WEB_PORT"
}
proc_start run_next_dev >"$ART/next.log" 2>&1

wait_http "백엔드(재시작)" "http://localhost:$E2E_API_PORT/api/actuator/health" 180
promoted=0  # ---- 11
for _ in $(seq 1 30); do
  if grep -q "ADMIN 으로 올렸다" "$E2E_BACKEND_LOG"; then promoted=1; break; fi
  sleep 1
done
[ "$promoted" = 1 ] || die "재시작 뒤 30초 안에 관리자 승격 로그가 없다 ($E2E_BACKEND_LOG)"
wait_http "프론트" "$E2E_BASE_URL/" 180
for path in /login/ /signup/ /posts/new/ "/posts/view/?id=1" "/posts/edit/?id=1" /admin/ /account/ /auth/callback/; do  # ---- 12
  curl -fsS -o /dev/null --max-time 120 "$E2E_BASE_URL$path" || log "warm-up 실패(무시): $path"
done
wait_http "프록시(/api)" "$E2E_BASE_URL/api/actuator/health" 30

warm_uploads() {  # ---- 13
  local api="http://localhost:$E2E_API_PORT/api" jar="$ART/warm-cookies.txt" code id
  log "첨부 경로 데우기: 관리자로 presign → confirm(백엔드 → MinIO :$MINIO_PORT HEAD)"
  curl -fsS -o /dev/null -c "$jar" "$api/auth/csrf"
  code=$(curl -sS -o "$ART/warm-login.json" -w '%{http_code}' -b "$jar" -c "$jar" -X POST "$api/auth/login" \
    -H 'Content-Type: application/json' -H "X-XSRF-TOKEN: $(awk '$6 == "XSRF-TOKEN" { print $7 }' "$jar")" \
    --data "{\"email\":\"$E2E_ADMIN_EMAIL\",\"password\":\"$E2E_ADMIN_PASSWORD\"}")
  [ "$code" = 200 ] || die "데우기: 관리자 로그인 실패 HTTP $code ($(cat "$ART/warm-login.json"))"
  curl -fsS -o /dev/null -b "$jar" -c "$jar" "$api/auth/csrf"
  code=$(curl -sS -o "$ART/warm-presign.json" -w '%{http_code}' -b "$jar" -c "$jar" -X POST "$api/attachments/presign" \
    -H 'Content-Type: application/json' -H "X-XSRF-TOKEN: $(awk '$6 == "XSRF-TOKEN" { print $7 }' "$jar")" \
    --data '{"contentType":"image/png","size":1024,"filename":"warm-up.png"}')
  id="$(sed -n 's/.*"attachmentId":\([0-9][0-9]*\).*/\1/p' "$ART/warm-presign.json")"
  [ "$code" = 200 ] && [ -n "$id" ] || die "데우기: presign 실패 HTTP $code ($(cat "$ART/warm-presign.json"))"
  code=$(curl -sS -o "$ART/warm-confirm.json" -w '%{http_code}' -b "$jar" -c "$jar" -X POST "$api/attachments/$id/confirm" \
    -H "X-XSRF-TOKEN: $(awk '$6 == "XSRF-TOKEN" { print $7 }' "$jar")")
  if [ "$code" = 400 ] && grep -q '"attachment_not_uploaded"' "$ART/warm-confirm.json"; then
    log "첨부 경로 ok (백엔드가 MinIO 에 닿았다 — 올린 파일이 없다는 답)"
  else
    die "데우기: 백엔드가 MinIO(http://localhost:$MINIO_PORT)에 닿지 못했다 — confirm HTTP $code ($(cat "$ART/warm-confirm.json")). $E2E_BACKEND_LOG 의 S3UploadStorage 줄을 본다"
  fi
}
warm_uploads

cd "$FRONTEND"
log "playwright: chromium 준비(없으면 받는다 — VM 은 linux arm64)"
npx playwright install chromium >/dev/null  # ---- 14
log "playwright test"
npx playwright test "$@"

# ======== 노트 ========
# 1 맥 → VM
#   설명: vm_proxy_if_mac 은 맥이 아니거나 VM_PROXY=0 이면 아무것도 하지 않는다. 맥이면 VM 안에서 같은 scripts/e2e.sh 를 돌리고(make e2e 는
#   이 스크립트를 부를 뿐이다) 그 종료 코드로 끝난다. 인자는 하나씩 vm_q 로 인용해 넘긴다 — 예전처럼 "$*" 를 E2E_ARGS 한 단어로 넘기면
#   VM 의 make 가 다시 쪼개 -g "OTP flow" 가 -g OTP flow 가 됐다(TASK-36 리뷰).
# 2 PUBLIC_BASE_URL
#   설명: 프론트 주소를 기준 주소로 쓴다. MinIO CORS(MINIO_API_CORS_ALLOW_ORIGIN)와 OAuth redirect 가 이 값으로 정해진다.
# 3 compose
#   설명: VM 안은 podman compose(Podman 사용자 소켓, docker-compose 공급자). podman 이 없는 리눅스는 docker compose.
# 4 이전 E2E_KEEP 정리
#   설명: E2E_KEEP=1 실행이 남긴 프로세스 그룹을 기록 파일로 끄고(시작 시각이 같은 것만) compose down -v 로 빈 DB 에서 다시 시작한다.
# 5 port_busy
#   설명: VM 에는 lsof 가 없다. bash 의 /dev/tcp 로 127.0.0.1:<포트>에 붙어 보아 누가 듣고 있으면 쓰는 중으로 본다(맥·리눅스 같다).
# 6 proc_stop_all
#   설명: 이 실행이 띄운 프로세스 그룹만 끈다. next dev 가 띄운 하위 서버도 같은 그룹이라 함께 끝난다. TERM → 시간 초과 시 KILL.
# 7 wait_http <이름> <url> <초>
#   설명: url 이 오류 없이(HTTP 400 미만) 답할 때까지 2초 간격으로 기다린다. 요청 하나는 60초까지 기다리고, 제한 시간을 넘으면 로그 위치와 함께 실패한다.
# 8 start_backend
#   설명: 백엔드를 별도 프로세스 그룹으로 띄운다. 로그는 이어 쓴다 — 관리자 시드 뒤 재시작해도 OTP 시나리오가 같은 파일을 읽는다.
# 9 env -i 로 앱 설정 고정
#   설명: 셸에 남은 값이 섞이지 않게 앱 설정은 여기서 모두 정한다. 시크릿은 E2E 전용 더미 값이다.
#   PUBLIC_BASE_URL 이 http 라 운영 모드가 아니다(운영 안전 검사·OTP 로그 숨김이 꺼진다, TASK-21).
#   S3 호출 상한은 운영값(5초·시도 2초)보다 넉넉히(30초·10초) 준다 — E2E 는 흐름을 보고, 빨리 실패하는 상한 자체는 백엔드 테스트(TASK-26#3)가 본다.
#   느린 VM 에서 상한 때문에 시나리오가 흔들리지 않게 한다(노트 13).
#   관련: TASK-21
# 10 관리자 가입의 CSRF
#   설명: 가입 API 는 CSRF 를 요구한다. SPA 와 같이 /api/auth/csrf 로 받은 XSRF-TOKEN 쿠키 값을 헤더로 보낸다. 이미 있으면(409) 그대로 진행한다.
# 11 승격 로그 대기
#   설명: 관리자 승격은 ApplicationRunner 라 헬스가 UP 이 된 뒤에 돌 수 있다. 승격 로그가 나올 때까지 30초 기다리고, 없으면 실패한다.
# 12 페이지 미리 컴파일
#   설명: next dev 는 첫 방문 때 페이지를 컴파일한다. 시나리오가 쓰는 경로를 미리 한 번씩 열어 테스트 타임아웃에 걸리지 않게 한다. 실패는 무시한다.
# 13 warm_uploads — 첨부 경로 데우기 (TASK-36#9, 2026-11-29 실측)
#   설명: 백엔드의 첫 S3 호출은 SDK 초기화(엔드포인트 규칙·서명·HTTP 클라이언트 클래스 로딩·JIT)를 함께 치른다. 맥 Docker 시절에는 JVM 이
#   맥에서 바로 돌아 짧았지만, VM(4 vCPU, 맥과 CPU 를 나눈다) 안에서는 이 첫 호출이 6초까지 걸렸다(실패한 실행의 trace: 첫 presign 6.2초).
#   그 첫 호출이 시나리오 2 의 confirm(HeadObject) 안에서 일어나 운영 상한(UPLOADS_API_CALL_TIMEOUT 5초)에 걸려 503 → 업로드가 진행 막대에서 멈췄다.
#   그래서 시나리오 전에 관리자로 presign → confirm 을 한 번 부른다(PUT 은 하지 않는다 — HEAD 가 404 라 400 attachment_not_uploaded 가 정상).
#   presign(S3Presigner)과 confirm(S3Client HeadObject) 두 경로가 모두 데워진다. 다른 답(503 storage_unavailable 등)이면 백엔드 → MinIO 가
#   안 되는 것이라 시나리오를 돌리지 않고 이유와 함께 실패한다. 남는 PENDING 첨부 하나는 끝날 때 compose down -v 로 함께 지워진다.
#   관련: scripts/test/vm_test.sh(TASK-36#9), backend S3ClientTimeoutTest(TASK-26#3)
# 14 chromium 받기
#   설명: VM(Rocky 9, aarch64)에는 Playwright 브라우저가 없다. install chromium 은 이미 있으면 바로 끝난다(~/.cache/ms-playwright).
#   공유 라이브러리(nss·atk·gbm 등)는 VM 에 이미 있다(2026-11-29 확인).
