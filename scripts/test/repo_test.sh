#!/usr/bin/env bash
# ---
# title: repo_test
# description: 리포 골격 테스트 — make test 배선·gitignore·example.env·compose(MinIO)·Terraform 루트 스택·문서·E2E 설정·CI 고정 버전과, 다이어그램 --check 가 다시 렌더하지 않은 색 변경을 잡는지 검증
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2027-01-01'
# ---
# shellcheck disable=SC2016 # sh -c '...' 안의 $ 는 하위 셸에서 풀린다
# [설계 메모] 리포 골격 검증 테스트 (TASK-1). scripts/test.sh 가 호출한다.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1

failures=0
passes=0

check() {
  local name="$1"; shift
  if "$@" >/dev/null 2>&1; then
    passes=$((passes + 1)); echo "  ok   - $name"
  else
    failures=$((failures + 1)); echo "  FAIL - $name"
  fi
}

has_make_target() { grep -Eq "^$1:" Makefile; }

echo "repo tests"

# TASK-1#3 Makefile + scripts/test.sh 로 백엔드·프론트 테스트를 일괄 실행한다
check "TASK-1#3 scripts/test.sh 실행 가능" test -x scripts/test.sh
check "TASK-1#3 Makefile 존재" test -f Makefile
for t in test dev-db dev-db-down backend-run backend-test frontend-dev frontend-test frontend-build; do
  check "TASK-1#3 make $t 타깃" has_make_target "$t"
done
check "TASK-1#3 make test 는 scripts/test.sh 를 호출" sh -c 'make -n test | grep -q "scripts/test.sh"'
check "TASK-1#3 scripts/test.sh 는 백엔드 테스트를 실행" grep -q "gradlew" scripts/test.sh
check "TASK-1#3 scripts/test.sh 는 프론트 테스트를 실행" grep -q "npm test" scripts/test.sh

# TASK-1#4 .claude-code-agile-hooks.json 에 testCommand 와 testFirst(sourceGlobs·testGlobs) 설정
check "TASK-1#4 hooks 설정이 testCommand·testFirst 를 갖는다" python3 - <<'PY'
import json, sys
c = json.load(open(".claude-code-agile-hooks.json"))
tf = c["testFirst"]
ok = (
    isinstance(c.get("testCommand"), str) and c["testCommand"].strip()
    and all(isinstance(tf.get(k), list) and tf[k] and all(isinstance(g, str) for g in tf[k])
            for k in ("sourceGlobs", "testGlobs"))
    and "backend/src/main/**" in tf["sourceGlobs"] and "frontend/src/**" in tf["sourceGlobs"]
    and "backend/src/test/**" in tf["testGlobs"] and "scripts/test/**" in tf["testGlobs"]
    and not any(g.startswith(("**", "frontend/**")) for g in tf["testGlobs"])
)
sys.exit(0 if ok else 1)
PY
check "TASK-1#4 testCommand 는 make test" sh -c 'python3 -c "import json;print(json.load(open(\".claude-code-agile-hooks.json\"))[\"testCommand\"])" | grep -qx "make test"'

# TASK-1#5 gitignore, env 예시 파일, README 초안
check "TASK-1#5 .gitignore 존재" test -f .gitignore
for p in .env .env.local frontend/node_modules/x frontend/.next/x frontend/out/x backend/build/x backend/.gradle/x infra/.terraform/x x.tfstate; do
  check "TASK-1#5 gitignore가 $p 를 무시" git check-ignore -q --no-index "$p"
done
check "TASK-1#5 gitignore가 gradle wrapper jar는 추적" sh -c '! git check-ignore -q --no-index backend/gradle/wrapper/gradle-wrapper.jar'
check "TASK-1#5 example.env 존재" test -f example.env
for k in POSTGRES_DB POSTGRES_USER POSTGRES_PASSWORD POSTGRES_PORT DB_URL DB_USERNAME DB_PASSWORD; do
  check "TASK-1#5 example.env 에 $k" grep -Eq "^$k=" example.env
done
check "TASK-1#5 README.md 존재" test -f README.md
for w in "make test" "make dev-db" "make backend-run" "make frontend-dev" "example.env" "/api/actuator/health"; do
  check "TASK-1#5 README 에 '$w' 안내" grep -qF "$w" README.md
done

# TASK-6#1 Terraform: fmt 검사 + 테스트가 있는 모듈마다 init(-backend=false)·test 를 scripts/test.sh 가 돌린다
check "TASK-6#1 scripts/test.sh 는 terraform fmt -check 를 실행" grep -q "terraform fmt -check -recursive" scripts/test.sh
check "TASK-6#1 scripts/test.sh 는 terraform test 를 실행" grep -Eq "terraform( -chdir=[^ ]+)? test" scripts/test.sh
check "TASK-6#1 scripts/test.sh 는 init 을 -backend=false 로 실행" grep -Eq "terraform( -chdir=[^ ]+)? init -backend=false" scripts/test.sh
check "TASK-6#1 hooks testGlobs 에 infra/**/*.tftest.hcl" python3 -c 'import json,sys;sys.exit(0 if "infra/**/*.tftest.hcl" in json.load(open(".claude-code-agile-hooks.json"))["testFirst"]["testGlobs"] else 1)'
check "TASK-6#1 cognito 모듈 테스트 존재" sh -c 'ls infra/main/modules/cognito/tests/*.tftest.hcl'
for p in infra/main/modules/cognito/.terraform/x infra/main/modules/cognito/.terraform.lock.hcl; do
  check "TASK-6#1 gitignore가 $p 를 무시(모듈은 lock 파일을 커밋하지 않는다)" git check-ignore -q --no-index "$p"
done
check "TASK-6#1 gitignore가 루트 스택 lock 파일은 추적" sh -c '! git check-ignore -q --no-index infra/main/envs/prod/.terraform.lock.hcl'

# TASK-11#3 로컬 첨부 저장소: docker compose 에 MinIO + 버킷 init(mc), make dev-storage, example.env 의 UPLOADS_* 값
check "TASK-11#3 docker-compose 에 minio 서비스" grep -Eq "^  minio:" docker-compose.yml
check "TASK-11#3 docker-compose 에 minio-init(버킷 생성) 서비스" grep -Eq "^  minio-init:" docker-compose.yml
check "TASK-11#3 minio-init 은 mc 로 버킷을 만든다" grep -q "mc mb" docker-compose.yml
check "TASK-11#3 MinIO CORS 는 프론트 개발 서버 origin 을 허용" grep -q "MINIO_API_CORS_ALLOW_ORIGIN" docker-compose.yml
check "TASK-11#3 docker-compose 와 테스트가 같은 MinIO 이미지" sh -c 'img=$(grep -Eo "cgr.dev/chainguard/minio@sha256:[0-9a-f]+" docker-compose.yml | sort -u); [ -n "$img" ] && grep -q "$img" backend/src/test/java/com/example/board/TestcontainersConfiguration.java'
check "TASK-11#3 make dev-storage 타깃" has_make_target dev-storage
for k in UPLOADS_BUCKET UPLOADS_REGION UPLOADS_ENDPOINT UPLOADS_PATH_STYLE UPLOADS_ACCESS_KEY UPLOADS_SECRET_KEY UPLOADS_PUBLIC_BASE_PATH; do
  check "TASK-11#3 example.env 에 $k" grep -Eq "^#? ?$k=" example.env
done
check "TASK-11#4 uploads 모듈 테스트 존재" sh -c 'ls infra/main/modules/uploads/tests/*.tftest.hcl'

# TASK-16#3 CloudFront Function(index 리라이트): /x/ → /x/index.html, 확장자 없는 경로도 index, 정적 파일은 그대로
check "TASK-16#3 CloudFront Function index 리라이트(node)" node scripts/test/cf_function_test.mjs

# TASK-16#6 Terraform 루트 스택: scripts/test.sh 가 infra/main·infra/bootstrap 을 init(-backend=false)·validate 하고,
# 루트 lock 파일은 커밋(모듈 lock 은 무시), prod 변수 파일·backend 설정, bootstrap 버킷은 prevent_destroy
check "TASK-16#6 scripts/test.sh 는 루트 스택(infra/main, infra/bootstrap)을 validate" sh -c 'grep -q "infra/main" scripts/test.sh && grep -q "infra/bootstrap" scripts/test.sh'
for d in infra/main infra/bootstrap; do
  check "TASK-16#6 $d/.terraform.lock.hcl 커밋됨" git ls-files --error-unmatch "$d/.terraform.lock.hcl"
done
for m in network backend_host frontend_cdn ci_oidc dns_cert; do
  check "TASK-16#6 모듈 $m 테스트 존재" sh -c "ls infra/main/modules/$m/tests/*.tftest.hcl"
  check "TASK-16#6 gitignore가 모듈 $m lock 파일을 무시" git check-ignore -q --no-index "infra/main/modules/$m/.terraform.lock.hcl"
done
check "TASK-16#6 루트 스택 테스트 존재" sh -c 'ls infra/main/tests/*.tftest.hcl'
check "TASK-16#6 bootstrap state 버킷 prevent_destroy" grep -q "prevent_destroy = true" infra/bootstrap/main.tf
check "TASK-16#6 main backend 는 S3 partial config" grep -q 'backend "s3"' infra/main/backend.tf
check "TASK-16#6 prod backend 설정은 use_lockfile" grep -Eq "^use_lockfile += true" infra/main/envs/prod.backend.hcl
for k in name availability_zone web_bucket_name uploads_bucket_name cognito_domain_prefix domain_name github_repository; do
  check "TASK-16#6 envs/prod.tfvars 에 $k" grep -Eq "^$k += " infra/main/envs/prod.tfvars
done
check "TASK-16#6 Terraform 이 SSM 파라미터(시크릿)를 만들지 않는다" sh -c '! grep -rq "resource \"aws_ssm_parameter\"" infra --include=*.tf'
for w in "infra/bootstrap" "envs/prod.tfvars" "terraform destroy" "CLIENT_IP_HEADER" "COOKIE_SECURE" "UPLOADS_REGION"; do
  check "TASK-16#6 README 인프라 절에 '$w'" grep -qF "$w" README.md
done

# TASK-18#2 OAuth 콘솔 체크리스트: 제공자 5종의 콜백, 운영·로컬 주소, 동의 항목(KOE205·제공 정보), SSM 키, cloudfront.net 대안
check "TASK-18#2 docs/oauth-setup.md 존재" test -f docs/oauth-setup.md
for p in google github naver kakao cognito; do
  check "TASK-18#2 oauth-setup 에 $p 콜백" grep -qF "/api/login/oauth2/code/$p" docs/oauth-setup.md
done
for w in "http://localhost:3000" "public_base_url" "KOE205" "제공 정보" "GOOGLE_CLIENT_SECRET" "GITHUB_CLIENT_ID" "NAVER_CLIENT_ID" "KAKAO_CLIENT_SECRET" "COGNITO_CLIENT_SECRET" "domain_name" "make put-secrets" "체크리스트"; do
  check "TASK-18#2 oauth-setup 에 '$w'" grep -qF -- "$w" docs/oauth-setup.md
done

# TASK-18#3 SMS: 샌드박스 해제, 한국 발신 등록, 지출 한도, SSM 키, 검증 번호 시험, 비용
check "TASK-18#3 docs/sms-setup.md 존재" test -f docs/sms-setup.md
for w in "SMS_PROVIDER" "SMS_AWS_REGION" "SMS_ORIGINATION_IDENTITY" "샌드박스" "production access" "South Korea" "Registrations" "지출 한도" "create-verified-destination-number" "sms-voice:SendTextMessage" "비용" "확인 필요"; do
  check "TASK-18#3 sms-setup 에 '$w'" grep -qF -- "$w" docs/sms-setup.md
done

# TASK-18#4 README(로컬 실행·배포·시크릿 목록·비용·destroy) + diagrams/*.dot → docs/diagrams/*.svg(센티넬 색 → CSS 변수, 라이트/다크)
for w in "## 빠른 시작" "## 로컬 실행" "## 배포 (TASK-17)" "## 시크릿·환경변수 목록" "## 비용 (us-east-1, 월, 대략)" "## 정리 (terraform destroy)" "docs/first-deploy.md" "docs/api.md"; do
  check "TASK-18#4 README 에 '$w'" grep -qF -- "$w" README.md
done
while IFS= read -r k; do  # ---- 1
  check "TASK-18#4 README 시크릿 목록에 $k" grep -qF "\`$k\`" README.md
done < <(grep -Eho '^#? ?[A-Z][A-Z0-9_]+=' example.env deploy/secrets.example.txt | sed -E 's/^# ?//; s/=$//' | sort -u)
check "TASK-18#4 make diagrams 타깃" has_make_target diagrams
for d in architecture auth-model deploy-pipeline; do
  check "TASK-18#4 diagrams/$d.dot 과 docs/diagrams/$d.svg" sh -c "test -f diagrams/$d.dot && git ls-files --error-unmatch docs/diagrams/$d.svg >/dev/null 2>&1 || test -f docs/diagrams/$d.svg"
  check "TASK-18#4 README 가 $d 그림을 쓴다" grep -q "<!--dot:$d-->" README.md
done
check "TASK-18#4 .dot 은 센티넬 색(#f000xx)만 쓴다" sh -c '! grep -hoE "(color|fillcolor|fontcolor|bgcolor)=\"#[0-9a-fA-F]{6}\"" diagrams/*.dot | grep -viE "\"#f000[0-9a-f]{2}\""'
check "TASK-18#4 SVG 는 라이트·다크 CSS 변수를 품는다" sh -c 'for f in docs/diagrams/*.svg; do grep -q "prefers-color-scheme: dark" "$f" && grep -q "var(--d-" "$f" || exit 1; done'
if command -v dot >/dev/null 2>&1; then
  check "TASK-18#4 커밋된 SVG·문서 블록이 .dot 과 같다(build-diagrams.py --check)" python3 scripts/build-diagrams.py --check
  # TASK-35#1 진짜 graphviz 로: 렌더 환경 고정값을 다른 버전으로 바꾼 임시 사본에서(바이트 비교 SKIP)
  # 바뀐 것 없음 → 0, .dot 의 색 센티넬 하나만 바꾸고 다시 렌더하지 않음 → 1 + 그 파일
  dg_copy() {
    local d; d="$(mktemp -d)"
    mkdir -p "$d/scripts" "$d/docs"
    cp scripts/build-diagrams.py "$d/scripts/"; cp -R diagrams "$d/"; cp -R docs/diagrams "$d/docs/"; cp README.md "$d/"; cp docs/*.md "$d/docs/"
    printf 'graphviz=0.0.0-other\nos=Other\n' >"$d/diagrams/render-env.txt"
    echo "$d"
  }
  t_dg_real_other_env_same() {
    local d out rc; d="$(dg_copy)"
    out="$(python3 "$d/scripts/build-diagrams.py" --check 2>&1)"; rc=$?; rm -rf "$d"
    if [ "$rc" != 0 ] || ! grep -q SKIP <<<"$out"; then echo "rc=$rc"; echo "$out"; return 1; fi
  }
  check "TASK-35#1 다른 렌더 환경(바이트 비교 SKIP)에서 바뀐 것이 없으면 구조 비교도 통과" t_dg_real_other_env_same
  t_dg_real_other_env_color() {
    local d out rc; d="$(dg_copy)"
    perl -0pi -e 's/#f00006/#f0000e/i' "$d/diagrams/architecture.dot"  # ---- 2
    out="$(python3 "$d/scripts/build-diagrams.py" --check 2>&1)"; rc=$?; rm -rf "$d"
    if [ "$rc" != 1 ] || ! grep -q "docs/diagrams/architecture.svg" <<<"$out"; then echo "rc=$rc"; echo "$out"; return 1; fi
  }
  check "TASK-35#1 다른 렌더 환경이어도 .dot 의 색 센티넬만 바꾸고 다시 렌더하지 않으면 --check 가 1 + 파일 목록" t_dg_real_other_env_color
elif [ "${REQUIRE_LINTERS:-0}" = 1 ]; then
  # CI(REQUIRE_LINTERS=1)는 graphviz 를 설치한다(TASK-35#1) — 없으면 설치 단계가 빠진 것이다
  check "TASK-35#1 graphviz dot 이 있다(REQUIRE_LINTERS=1 — CI)" false
else
  echo "  WARNING: graphviz dot 이 없어 다이어그램 최신 여부 검사를 건너뛴다" >&2
fi
check "TASK-35#1 CI 는 graphviz 를 설치해 다이어그램 검사를 돌린다" sh -c 'grep -q "apt-get install -y graphviz" .github/workflows/ci.yml'

# TASK-18#5 Playwright E2E: frontend/e2e + playwright.config.ts(chromium), scripts/e2e.sh(로컬 스택 기동·정리), make e2e(make test 에는 없음)
check "TASK-18#5 make e2e 타깃은 scripts/e2e.sh 를 호출" sh -c 'make -n e2e | grep -q "scripts/e2e.sh"'
check "TASK-18#5 scripts/e2e.sh 실행 가능" test -x scripts/e2e.sh
check "TASK-18#5 make test(scripts/test.sh)는 E2E 를 돌리지 않는다" sh -c '! grep -Eq "e2e|playwright" scripts/test.sh'
check "TASK-18#5 playwright 설정: e2e 디렉터리, chromium 프로젝트 하나" sh -c 'grep -q "testDir: \"./e2e\"" frontend/playwright.config.ts && [ "$(grep -c "name: \"" frontend/playwright.config.ts)" = 1 ] && grep -q "name: \"chromium\"" frontend/playwright.config.ts'
check "TASK-18#5 @playwright/test devDependency" sh -c 'grep -q "\"@playwright/test\"" frontend/package.json'
check "TASK-18#5 vitest 는 e2e 를 집지 않는다(src 만)" grep -q 'include: \["src/' frontend/vitest.config.mts
check "TASK-18#5 E2E 시나리오(제목에 TASK-18#5) 존재" sh -c '[ "$(grep -c "test(\"TASK-18#5" frontend/e2e/smoke.spec.ts)" -ge 8 ]'
for w in "SMS_PROVIDER=console" "ADMIN_EMAIL" "next dev" "compose" "down -v" "playwright test"; do
  check "TASK-18#5 scripts/e2e.sh 에 '$w'" grep -qF -- "$w" scripts/e2e.sh
done
check "TASK-18#5 gitignore 가 E2E 결과물을 무시" git check-ignore -q --no-index frontend/e2e/artifacts/x

# TASK-19#1 SC2015(A && B || C) 수정이 반영돼 있다(구버전 shellcheck 가 CI 에서 잡은 패턴)
if command -v shellcheck >/dev/null 2>&1; then
  check "TASK-19#1 deploy_test.sh 에 SC2015 없음" shellcheck -S info -i SC2015 scripts/test/deploy_test.sh
fi
# TASK-19#2 B1 main 에 들어가는 변경은 PR CI 를 거친다: ci.yml 은 pull_request 에서 make test 를 돌린다
check "TASK-19#2 TASK-19#B1 ci.yml 은 pull_request 에서 make test 실행" sh -c 'grep -Eq "^  pull_request:" .github/workflows/ci.yml && grep -q "run: make test" .github/workflows/ci.yml'
# TASK-19#3 CI shellcheck 를 로컬과 같은 버전으로 고정(구버전 Ubuntu 패키지가 로컬에서 안 나는 경고를 낸 사고)
check "TASK-19#3 ci.yml 은 SHELLCHECK_VERSION 을 고정한다" grep -Eq '^\s*SHELLCHECK_VERSION: "?[0-9]+\.[0-9]+\.[0-9]+"?' .github/workflows/ci.yml
check "TASK-19#3 ci.yml 은 shellcheck tarball 을 sha256 으로 검증한다" sh -c 'grep -Eq "^\s*SHELLCHECK_SHA256: [0-9a-f]{64}$" .github/workflows/ci.yml && grep -Eq "^\s*echo .*SHELLCHECK_SHA256.*\| sha256sum -c -$" .github/workflows/ci.yml'
check "TASK-19#3 deploy_test.sh 는 로컬 shellcheck 버전을 ci.yml 고정값과 비교한다" sh -c 'grep -q "shellcheck --version" scripts/test/deploy_test.sh && grep -Eq "^\s*SHELLCHECK_VERSION=.*ci.yml" scripts/test/deploy_test.sh'

# TASK-71#4 경계 지도(docs/test-boundaries.md)의 경계마다 '- 위치:' 줄의 테스트 경로 glob 이 실제 파일에 맞거나, 없으면 '없음(카드 TASK-N)'으로 적는다
t_boundary_locations() {
  python3 - "${1:-docs/test-boundaries.md}" <<'PY'  # ---- 3
import re, subprocess, sys
text = open(sys.argv[1], encoding="utf-8").read()
files = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard"],
                       capture_output=True, text=True, check=True).stdout.splitlines()
def rx(g):
    out, i = "", 0
    while i < len(g):
        if g.startswith("**/", i): out += "(?:.*/)?"; i += 3
        elif g.startswith("**", i): out += ".*"; i += 2
        elif g[i] == "*": out += "[^/]*"; i += 1
        elif g[i] == "?": out += "[^/]"; i += 1
        elif g[i] == "{":
            j = g.index("}", i); out += "(?:" + "|".join(map(re.escape, g[i + 1:j].split(","))) + ")"; i = j + 1
        else: out += re.escape(g[i]); i += 1
    return re.compile(out + r"\Z")
TEST_NAME = re.compile(r"(Test\.java|\.test\.tsx?|\.spec\.ts|_test\.sh|\.tftest\.hcl|_test\.mjs)\Z")
secs = re.split(r"^### (B\d+)\. ", text, flags=re.M)[1:]
bad = [] if len(secs) == 26 else [f"경계가 13개가 아니다({len(secs) // 2})"]
for i in range(0, len(secs), 2):
    bid, body = secs[i], secs[i + 1].split("\n## ")[0]
    m = re.search(r"^- 위치: (.*)$", body, flags=re.M)
    if not m:
        bad.append(f"{bid}: '- 위치:' 줄 없음"); continue
    globs = re.findall(r"`([^`]+)`", m.group(1))
    none = re.search(r"없음\(카드 TASK-\d+\)", m.group(1))
    if not globs and not none:
        bad.append(f"{bid}: 테스트 경로 glob 도 '없음(카드 TASK-N)'도 없다")
    tests_hit = []
    for g in globs:
        r = rx(g)
        hit = [f for f in files if r.match(f)]
        if not hit:
            bad.append(f"{bid}: '{g}' 에 맞는 파일이 없다")
        tests_hit += [f for f in hit if TEST_NAME.search(f)]
    if globs and not none and not tests_hit:
        bad.append(f"{bid}: glob 이 테스트 파일(*Test.java·*.test.ts(x)·*.spec.ts·*_test.sh·*.tftest.hcl·*_test.mjs)에 하나도 맞지 않는다(도우미만)")
    if none and tests_hit:
        bad.append(f"{bid}: '없음(카드 …)'인데 적은 위치에 테스트 파일이 있다: {tests_hit[:3]}")
for b in bad: print(b)
sys.exit(1 if bad else 0)
PY
}
check "TASK-71#4 경계 지도의 경계마다 테스트 경로 glob 이 실제 파일에 맞거나 '없음(카드 TASK-N)'이다(지도와 실제 테스트의 어긋남 방지)" t_boundary_locations
# 역방향: 경계 하나에 없는 경로를 더한 지도(임시 복사본)는 실패해야 한다 — 같은 저장소 파일 목록으로 본다
t_boundary_locations_rejects_drift() {
  local d rc; d="$(mktemp -d)"
  awk '!done && /^- 위치: `/ { sub(/^- 위치: /, "- 위치: `nope/does-not-exist/*Test.java` · "); done = 1 } { print }' docs/test-boundaries.md >"$d/map.md"
  grep -q 'nope/does-not-exist' "$d/map.md" || { rm -rf "$d"; echo "변형 실패"; return 1; }
  t_boundary_locations "$d/map.md" >/dev/null 2>&1; rc=$?
  rm -rf "$d"; [ "$rc" != 0 ]
}
check "TASK-71#4 없는 경로를 적은 경계 지도는 이 검사에 걸린다(역방향)" t_boundary_locations_rejects_drift
# 역방향: 경계 위치를 도우미 파일(테스트 이름 아님)만으로 바꾼 지도, '없음(카드)'인데 테스트 파일 glob 을 적은 지도는 실패해야 한다
map_variant() {  # <경계 번호> <새 위치 값> → 그 경계의 '- 위치:' 줄만 바꾼 임시 지도로 검사, 실패하면 0
  local d rc; d="$(mktemp -d)"
  awk -v h="### B$1. " -v loc="$2" 'index($0, h) == 1 { f = 1 } /^### / && index($0, h) != 1 { f = 0 } f && /^- 위치: / { $0 = "- 위치: " loc } { print }' \
    docs/test-boundaries.md >"$d/map.md"
  grep -qF -- "- 위치: $2" "$d/map.md" || { rm -rf "$d"; echo "변형 실패"; return 1; }
  t_boundary_locations "$d/map.md" >/dev/null 2>&1; rc=$?
  rm -rf "$d"; [ "$rc" != 0 ]
}
check "TASK-71#4 도우미 파일에만 맞는 glob 으로는 경계를 덮었다고 볼 수 없다(역방향: B5 = support/OAuthProviderStub.java 만)" \
  map_variant 5 '`backend/src/test/java/com/example/board/support/OAuthProviderStub.java`'
check "TASK-71#4 테스트 파일이 있는 위치를 '없음(카드)'로 적으면 걸린다(역방향: B7 = 없음 + frontend/src/lib/*.test.ts)" \
  map_variant 7 '없음(카드 TASK-74) `frontend/src/lib/*.test.ts`'

# TASK-79 셸 변수 바로 뒤 비ASCII 글자: 맥 Bash 5 + UTF-8 로케일은 '$CFG·' 의 · 첫 바이트를 이름 글자로 읽어 'CFG�: unbound variable'(set -u)로
# 스크립트를 멈춘다(VM Bash 는 아님). 중괄호(${CFG}·)로 경계를 적어야 한다. 주석 줄은 펼치지 않으니 뺀다.
unbraced_before_nonascii() {  # <파일…> — 걸린 줄을 출력하고 있으면 1
  python3 - "$@" <<'PY2'
import re, sys
pat = re.compile(r'\$[A-Za-z_][A-Za-z0-9_]*(?=[^\x00-\x7f])')
bad = [f"{f}:{i}: {l.strip()}" for f in sys.argv[1:]
       for i, l in enumerate(open(f, encoding="utf-8", errors="replace"), 1)
       if not l.lstrip().startswith("#") and pat.search(l)]
print("\n".join(bad)); sys.exit(1 if bad else 0)
PY2
}
t79_all() { local files; mapfile -t files < <(git ls-files '*.sh'); unbraced_before_nonascii "${files[@]}"; }
check "TASK-79#2 셸 파일에 중괄호 없는 변수 바로 뒤 비ASCII 글자가 없다(예: CFG 를 중괄호 없이 쓰고 바로 가운데점)" t79_all
t79_bites() {  # 역방향: 걸러야 할 꼴은 걸고, 중괄호·주석·ASCII 뒤는 통과
  local d v='$CFG'; d="$(mktemp -d)"  # 사본 글자를 이 파일에 그대로 쓰면 검사가 이 파일을 건다 — 변수로 조립한다
  printf 'echo "%s·x"\n' "$v" >"$d/bad.sh"
  printf 'echo "${CFG}·x"\n# 주석 %s·x\necho "%s x·"\n' "$v" "$v" >"$d/good.sh"
  unbraced_before_nonascii "$d/bad.sh" >/dev/null && { echo "중괄호 없는 변수 + 가운데점을 못 잡았다"; rm -rf "$d"; return 1; }
  unbraced_before_nonascii "$d/good.sh" || { echo "통과해야 할 줄을 걸었다"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}
check "TASK-79#2 검사는 중괄호 없는 변수 + 가운데점을 잡고 중괄호·주석·ASCII 뒤는 통과시킨다(역방향 사본)" t79_bites
check "TASK-79#1 cost_test.sh 의 TASK-66#2 파일 존재 검사는 중괄호로 변수 경계를 적는다" grep -qF 'check "TASK-66#2 ${CFG}·${USAGE}·${USAGE_MAIN} 존재"' scripts/test/cost_test.sh

# TASK-93 SH-3: 라이브러리(source 로만 읽는 scripts/_*.sh)에는 실행 권한을 주지 않는다 — git 이 기록한 모드(100755)로 본다
exec_libs() {  # <git ls-files -s 출력 파일> — 실행 권한 있는 라이브러리를 출력하고 있으면 1
  awk '$1 == "100755" { print $4; bad = 1 } END { exit bad }' "$1"
}
t93_libs() {  # ---- 4
  local f; f="$(mktemp)"
  git ls-files -s 'scripts/_*.sh' >"$f" && [ -s "$f" ] || { echo "scripts/_*.sh 목록을 못 뽑았다"; rm -f "$f"; return 1; }
  exec_libs "$f"; local rc=$?; rm -f "$f"; return "$rc"
}
check "TASK-93#1 라이브러리 scripts/_*.sh 에 실행 권한이 없다(git 모드 100644)" t93_libs
t93_bites() {  # 역방향: 100755 줄은 걸고 100644 줄은 통과
  local d; d="$(mktemp -d)"
  printf '100755 %s 0\tscripts/_x.sh\n' 0000000000000000000000000000000000000000 >"$d/bad"
  printf '100644 %s 0\tscripts/_x.sh\n' 0000000000000000000000000000000000000000 >"$d/good"
  exec_libs "$d/bad" >/dev/null && { echo "실행 권한 있는 라이브러리를 못 잡았다"; rm -rf "$d"; return 1; }
  exec_libs "$d/good" || { echo "실행 권한 없는 라이브러리를 걸었다"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}
check "TASK-93#1 검사는 100755 라이브러리를 잡고 100644 는 통과시킨다(역방향 사본)" t93_bites
# shellcheck disable=SC2016 # $g 는 bash -c 안에서 풀린다
check "TASK-93#2 refactor-gap.md SH-3 은 격차 없음·후보 없음이고, 단위 표에 S2 가 남지 않았다" \
  bash -c 'export LC_ALL=C; g=docs/refactor-gap.md  # 바이트로 맞춘다 — VM 의 GNU grep 은 UTF-8 로케일에서 .* 를 못 맞출 수 있다
    grep -qE "^[|] SH-3 [|] 격차 없음.*[|] 없음 [|]$" "$g" && ! grep -qE "^[|] S2 [|]" "$g" &&
    m="$(git ls-files -s "scripts/_*.sh")" && [ -n "$m" ] && ! grep -q "^100755" <<<"$m"'

# TASK-96 SH-12·SH-15: 빈칸으로 이은 목록을 따옴표 없는 펼침으로 쪼개지 않는다 — 배열과 "${arr[@]}" 를 쓴다
split_lists() {  # <파일…> — SC2086 끄기 지시문과 'for x in $VAR' 줄을 출력하고 있으면 1  # ---- 5
  grep -nHE 'disable=[A-Z0-9,]*SC2086|for +[a-z_]+ +in +\$\{?[A-Za-z_]+\}? *(;|$)' "$@" && return 1
  return 0
}
t96_lists() {
  local files=(); mapfile -t files < <(git ls-files '*.sh')
  [ "${#files[@]}" -gt 0 ] || { echo "추적 *.sh 목록을 못 뽑았다"; return 1; }
  split_lists "${files[@]}"
}
check "TASK-96#1 추적 *.sh 에 SC2086 끄기 지시문도, 빈칸 목록을 'for x in \$VAR' 로 쪼개는 곳도 없다" t96_lists
t96_bites() {  # 역방향: 지시문·쪼개기는 걸고 배열 펼침·명령 치환은 통과
  local d; d="$(mktemp -d)"
  # 표본 글은 끊어 적는다(SC20''86 · $PASS''_VARS) — 이 파일이 자기 검사와 격차 문서의 잰 명령에 걸리지 않게
  printf '%s\n' '  # shellcheck disable=SC20''86' >"$d/a.sh"
  printf '%s\n' '  for v in $PASS''_VARS; do' >"$d/b.sh"
  printf '%s\n' '# shellcheck disable=SC2016,SC20''86 # 둘' >"$d/c.sh"
  printf '%s\n' '  for v in "${PASS_VARS[@]}"; do' '  for p in $(k8s_known_profiles); do' '# SC2086 을 걷었다' >"$d/ok.sh"
  local f; for f in a b c; do split_lists "$d/$f.sh" >/dev/null && { echo "못 잡았다: $(cat "$d/$f.sh")"; rm -rf "$d"; return 1; }; done
  split_lists "$d/ok.sh" || { echo "배열 펼침·명령 치환을 걸었다"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}
check "TASK-96#1 검사는 SC2086 지시문·'for x in \$VAR' 를 잡고 배열 펼침·명령 치환은 통과시킨다(역방향 사본)" t96_bites
# shellcheck disable=SC2016 # $g 는 bash -c 안에서 풀린다
check "TASK-96#2 refactor-gap.md SH-12·SH-15 는 격차 없음·후보 없음이고, 단위 표에 S5 가 남지 않았다" \
  bash -c 'export LC_ALL=C; g=docs/refactor-gap.md
    grep -qE "^[|] SH-12 [|] 격차 없음.*[|] 없음 [|]$" "$g" && grep -qE "^[|] SH-15 [|] 격차 없음.*[|] 없음 [|]$" "$g" && ! grep -qE "^[|] S5 [|]" "$g"'
# TASK-97 MK-3: Makefile 안에서만 쓰는 변수는 소문자 — 대문자는 명령 줄에서 덮어쓰는 ?= 변수만
upper_internal_vars() {  # <Makefile> — 대문자 이름의 = · := 정의 줄을 출력하고 있으면 1  # ---- 6
  grep -nE '^[A-Z_][A-Z0-9_]*[[:blank:]]*(::?|!)?=([^=]|$)' "$1" && return 1
  return 0
}
check "TASK-97#1 Makefile 에 대문자 내부 변수(= · :=)가 없다" upper_internal_vars Makefile
t97_bites() {  # 역방향: 대문자 = · := · ::= · != (빈칸 없이·값 없이 포함)는 걸고 ?= · += 와 소문자는 통과
  local d; d="$(mktemp -d)"
  printf '%s\n' 'LOCAL_ENV = x &&' >"$d/a.mk"
  printf '%s\n' 'TF_OUTPUTS := ./scripts/tf-outputs.sh --' >"$d/b.mk"
  printf '%s\n' 'FOO=x' >"$d/c.mk"; printf '%s\n' 'BAR =' >"$d/e.mk"; printf '%s\n' 'BAZ ::= y' >"$d/f.mk"; printf '%s\n' 'QUX != date' >"$d/g.mk"
  printf '%s\n' 'PROFILES ?= core' 'DRY_RUN ?=' 'E2E_ARGS += -x' 'local_env = x &&' 'tf_outputs := y' >"$d/ok.mk"
  local f; for f in a b c e f g; do upper_internal_vars "$d/$f.mk" >/dev/null && { echo "못 잡았다: $(cat "$d/$f.mk")"; rm -rf "$d"; return 1; }; done
  upper_internal_vars "$d/ok.mk" || { echo "?= · 소문자를 걸었다"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}
check "TASK-97#1 검사는 대문자 = · := · ::= · != 를 잡고 ?= · += · 소문자는 통과시킨다(역방향 사본)" t97_bites
t97_make_n() {  # 이름만 바꿨다 — 레시피가 펼친 명령이 바꾸기 전과 같고, 정의 안 된 변수를 펼치지 않는다  # ---- 7
  local out
  local t=(backend-run dev-db deploy-frontend dev-storage dev-db-down frontend-dev deploy-backend k8s-up k8s-profile)  # 바꾼 변수를 펼치는 타깃 모두
  out="$(LC_ALL=C make -n --no-print-directory --warn-undefined-variables "${t[@]}" PROFILES=core 2>&1)" || { echo "$out"; return 1; }
  ! grep -i 'undefined variable' <<<"$out" || return 1
  local want env dev
  # shellcheck disable=SC2016 # $(…)·$local_env 는 make 가 펼친 명령의 글자다 — 여기서 펼치지 않는다
  env='local_env="$(./scripts/local-env.sh .env)" && eval "$local_env" &&' dev='dev_host_env="$(./scripts/dev-stack.sh host-env)" && eval "$dev_host_env" &&'
  for want in "$env $dev cd backend && ./gradlew bootRun" "$env ./scripts/dev-stack.sh db" './scripts/tf-outputs.sh -- ./scripts/deploy-frontend.sh'; do
    grep -qxF -- "$want" <<<"$out" || { echo "펼친 명령이 다르다 — 기대: $want"; echo "$out"; return 1; }
  done
}
check "TASK-97#3 make -n: 바꾼 변수를 펼치는 타깃 9 개에 정의 안 된 변수가 없고, backend-run·dev-db·deploy-frontend 명령은 바꾸기 전과 같다" t97_make_n
# shellcheck disable=SC2016 # $g 는 bash -c 안에서 풀린다
check "TASK-97#2 refactor-gap.md MK-3 은 격차 없음·후보 없음이고, 단위 표에 S6 이 남지 않았다" \
  bash -c 'export LC_ALL=C; g=docs/refactor-gap.md
    grep -qE "^[|] MK-3 [|] 격차 없음.*[|] 없음 [|]$" "$g" && ! grep -qE "^[|] S6 [|]" "$g"'
# TASK-98 SH-14: 시험은 [ … ] 대신 [[ … ]] — S7 단위가 끝낸 경로만 본다(단위가 끝날 때마다 BRACKETS_DONE 을 늘린다)
BRACKETS_DONE=('deploy/*.sh' 'infra/*.sh' 'scripts/ci/*.sh' 'scripts/_*.sh')  # git pathspec — S7-1(TASK-98) · S7-2(TASK-99)
# heredoc_lines <code|body> <파일…> — heredoc 본문 밖(code)이나 안(body)의 줄을 '파일:줄:내용' 으로 낸다(<<< 는 heredoc 이 아니다)
heredoc_lines() {
  local want="$1"; shift
  awk -v want="$want" '
    FNR == 1 { term = "" }
    term != "" { t = $0; if (strip) sub(/^\t+/, "", t); if (t == term) term = ""; else if (want == "body") print FILENAME ":" FNR ":" $0; next }
    want == "code" { print FILENAME ":" FNR ":" $0 }
    match($0, "<<-?[[:space:]]*[\"\047]?[A-Za-z_][A-Za-z0-9_]*") && substr($0, RSTART - 1, 1) != "<" {
      h = substr($0, RSTART, RLENGTH); strip = (h ~ /^<<-/); sub(/^<<-?[[:space:]]*/, "", h); gsub(/[\"\047]/, "", h); term = h
    }' "$@"
}
single_brackets() {  # <파일…> — heredoc 본문 밖, 주석 아닌 줄의 '[ ' 시험을 출력하고 있으면 1(끝에 '# POSIX sh' 를 단 줄은 뺀다)  # ---- 8
  heredoc_lines code "$@" | grep -E '^[^:]+:[0-9]+:(.*([;&|({!]|then|do|[[:space:]]))?\[ ' \
    | grep -vE '^[^:]+:[0-9]+:[[:space:]]*#' | grep -v '# POSIX sh' && return 1
  return 0
}
t98_brackets() {
  local files=() d; for d in "${BRACKETS_DONE[@]}"; do mapfile -t -O "${#files[@]}" files < <(git ls-files "$d"); done
  [ "${#files[@]}" -ge 12 ] || { echo "끝낸 경로의 *.sh 를 못 뽑았다: ${#files[@]}"; return 1; }
  single_brackets "${files[@]}"
}
check "TASK-98#1 TASK-99#1 deploy/·infra/·scripts/ci/·scripts/_*.sh 는 [ … ] 시험을 쓰지 않는다(원격 문자열 줄은 # POSIX sh 표식)" t98_brackets
t99_remote() {  # VM 으로 보내는 것(heredoc 본문·vm_ssh·sh -c·cmd= 문자열)에 [[ 가 없고, 표식 단 원격 문자열 줄이 남아 있다
  local files=() n; mapfile -t files < <(git ls-files 'scripts/_*.sh')
  [ "${#files[@]}" -ge 6 ] || { echo "scripts/_*.sh 가 ${#files[@]} 개뿐이다"; return 1; }
  heredoc_lines body "${files[@]}" | grep -F '[[ ' && { echo "heredoc 본문(VM 으로 보내는 스크립트)에 [[ 가 있다"; return 1; }
  heredoc_lines code "${files[@]}" | grep -E '(vm_ssh|sh -c) [^|&;]*\[\[ |^[^:]+:[0-9]+:[[:space:]]*cmd="[^"]*\[\[ ' \
    && { echo "원격 문자열에 [[ 가 있다"; return 1; }
  n="$(grep -c '# POSIX sh' "${files[@]}" | awk -F: '{ s += $2 } END { print s }')"
  [ "$n" -ge 5 ] || { echo "표식 단 원격 문자열 줄이 $n 개뿐이다(5 기대)"; return 1; }
}
check "TASK-99#1 scripts/_*.sh 의 원격 문자열·VM 으로 보내는 heredoc 은 POSIX [ … ] 를 지키고(표식 5 줄), [[ 로 바뀌지 않았다" t99_remote
t99_heredoc_bites() {  # 역방향: heredoc 본문의 [ 는 넘기고 끝 줄 뒤의 [ 는 잡는다. 본문의 [[ · cmd= 의 [[ 는 t99_remote 가 잡는다
  local d; d="$(mktemp -d)"
  printf '%s\n' 'cat <<EOF' '[ -f x ] || exit 1' 'EOF' 'a=1' >"$d/ok.sh"
  printf '%s\n' "cat <<'EOF'" '[ -f x ]' 'EOF' '[ -f y ] || :' >"$d/bad.sh"
  printf '%s\n' 'x="$(cat <<<"$y")"' '[ -f z ] || :' >"$d/str.sh"
  printf '%s\n' 'cat <<EOF' '[[ -f x ]]' 'EOF' 'cmd="[[ -f y ]]"' >"$d/dbl.sh"
  single_brackets "$d/ok.sh" || { echo "heredoc 본문을 걸었다"; rm -rf "$d"; return 1; }
  single_brackets "$d/bad.sh" >/dev/null && { echo "heredoc 끝 뒤의 [ 를 못 잡았다"; rm -rf "$d"; return 1; }
  single_brackets "$d/str.sh" >/dev/null && { echo "<<< 를 heredoc 으로 봤다"; rm -rf "$d"; return 1; }
  [ "$(heredoc_lines body "$d/dbl.sh" | grep -cF '[[ ')" = 1 ] || { echo "본문의 [[ 를 못 찾았다"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}
check "TASK-99#1 heredoc 판정은 본문만 넘기고 끝 줄 뒤·<<< 뒤는 시험으로 본다(역방향 사본)" t99_heredoc_bites
t98_bites() {  # 역방향: 줄 머리·if·&& 뒤·함수 몸의 [ 는 걸고 [[ · 주석 · 배열 첨자는 통과
  local d; d="$(mktemp -d)"
  printf '%s\n' '[ -f x ] || exit 1' >"$d/a.sh"
  printf '%s\n' 'if [ "$a" = 1 ]; then :; fi' >"$d/b.sh"
  printf '%s\n' 'true && [ -n "$b" ]' >"$d/c.sh"
  printf '%s\n' 'f() { [ -b "$1" ]; }' >"$d/e.sh"
  printf '%s\n' 'for x in y; do [ -d "$x" ]; done' >"$d/g.sh"; printf '%s\n' '! [ -e x ] || :' >"$d/h.sh"
  printf '%s\n' '[[ -f x ]] || exit 1' '  # [ 는 주석이다' 'if [ -n "$HOME" ]; then  # POSIX sh — profile.d 조각' 'a[1]=x; echo "${a[ 1 ]}"' >"$d/ok.sh"
  local f; for f in a b c e g h; do single_brackets "$d/$f.sh" >/dev/null && { echo "못 잡았다: $(cat "$d/$f.sh")"; rm -rf "$d"; return 1; }; done
  single_brackets "$d/ok.sh" || { echo "[[ · 주석 · 배열 첨자 · POSIX sh 표식 줄을 걸었다"; rm -rf "$d"; return 1; }
  rm -rf "$d"
}
check "TASK-98#1 검사는 줄 머리·if·&&·do·! 뒤·함수 몸의 [ … ] 를 잡고 [[ … ]] · 주석 · 배열 첨자 · POSIX sh 표식 줄은 통과시킨다(역방향 사본)" t98_bites
# shellcheck disable=SC2016 # $g 는 bash -c 안에서 풀린다
check "TASK-98#2 refactor-gap.md SH-14 후보 칸과 단위 표에 S7-1 이 남지 않았다" \
  bash -c 'export LC_ALL=C; g=docs/refactor-gap.md
    grep -qE "^[|] SH-14 [|] [0-9]+ " "$g" && ! grep -qE "^[|] SH-14 [|].*[|] [^|]*S7-1[^|]* [|]$" "$g" && ! grep -qE "^[|] S7-1 [|]" "$g"'
# shellcheck disable=SC2016 # $g 는 bash -c 안에서 풀린다
check "TASK-99#2 refactor-gap.md SH-14 후보 칸과 단위 표에 S7-2 가 남지 않았다" \
  bash -c 'export LC_ALL=C; g=docs/refactor-gap.md
    grep -qE "^[|] SH-14 [|] [0-9]+ .*[|] S7-3, " "$g" && ! grep -qE "^[|] SH-14 [|].*[|] [^|]*S7-2[^|]* [|]$" "$g" && ! grep -qE "^[|] S7-2 [|]" "$g"'

echo "repo tests: ${passes} passed, ${failures} failed"
[ "$failures" -eq 0 ]

# ======== 노트 ========
# 1 README 시크릿 목록
#   설명: example.env·secrets.example.txt 의 모든 키(주석 처리된 선택 키 포함)를 뽑아 README 시크릿 목록에 하나씩 있는지 본다. 키를 더하고 문서를 빠뜨리면 실패한다.
# 2 색 센티넬만 바꾸기
#   설명: 첫 번째 강조색(#f00006)을 경고색(#f0000e)으로 바꾼다. 글자는 그대로이고 색 토큰만 달라, --check 가 구조 비교로 이 차이를 잡는지 본다.
# 3 경계 지도 위치 검사
#   설명: '- 위치:' 줄의 백틱 glob(**·*·?·{a,b})을 git ls-files(추적 + 무시되지 않은 새 파일)에 맞춰 본다. glob 마다 파일이 하나 이상 있어야 하고,
#   테스트가 아직 없는 경계는 '없음(카드 TASK-N)'으로 적는다. 테스트를 옮기거나 지우고 지도를 고치지 않으면 여기서 걸린다.
#   경계마다 glob 하나 이상은 테스트 이름 파일(*Test.java·*.test.ts(x)·*.spec.ts·*_test.sh·*.tftest.hcl·*_test.mjs)에 맞아야 한다(도우미만으로는 안 된다).
#   '없음(카드)'와 함께 적은 glob 이 테스트 파일에 맞으면 모순이라 실패한다.
# 4 라이브러리 실행 권한(TASK-93)
#   설명: scripts/_*.sh 는 다른 스크립트가 source 로 읽는 라이브러리라 실행 권한을 주지 않는다(관례 SH-3). 작업 트리 권한이 아니라 git 이 기록한
#   모드(git ls-files -s 의 100755)를 본다 — 맥·VM·CI 가 같은 답을 낸다. 목록이 비면(glob 이 빗나가면) 조용히 통과하지 않고 실패한다.
#   직접 실행하는 곳이 없는지는 grep 으로 보지 않는다(경로 실행 꼴이 많아 grep 이 빈틈투성이였다 — TASK-93 독립 리뷰) — 대신 source 로 읽는
#   동작 검사(k8s_test 의 k8s-up 흐름·사전 검사, deploy_test 의 build-backend DRY_RUN, 표식 TASK-93#3)가 지킨다. TASK-93#2 는 격차 문서의 SH-3 행이 다시 잰 값(0 = 격차 없음)과 맞는지 본다.
#   한계: scripts/ 밖에 있는 라이브러리(지금은 없다)는 보지 않는다.
# 5 split_lists(TASK-96)
#   설명: 빈칸으로 이은 문자열을 따옴표 없이 펼쳐 쪼개지 않는다(관례 SH-12·SH-15) — 목록은 배열로 두고 "${arr[@]}" 로 펼친다. 줄 grep 이라
#   SC2086 끄기 지시문(쉼표로 다른 코드와 함께 적은 것 포함)과 'for x in $VAR'·'${VAR}' 꼴만 본다. 'for p in $(명령)' 처럼 명령 치환을 쪼개는 것,
#   for 밖의 따옴표 없는 펼침은 보지 않는다 — 후자는 make test 의 shellcheck(SC2086)가 지시문 없이 잡는다. 가짜 명령이 환경 변수로 받는 목록
#   (k8s_test·sonar_test 의 `for id in ${FAKE_TC:-}` 꼴 7 곳)은 환경 변수 경계라 배열로 못 바꿔 남기고, 기본값을 단 ${VAR:-…} 꼴은 이 검사가 일부러 보지 않는다.
#   한계: 대문자 반복 변수(for X in …)·탭·$A $B 처럼 여럿을 펼치는 꼴도 정규식이 보지 않는다(TASK-96 리뷰 때 넓게 찾아 0 이었다). ssh 로 보내는 명령 문자열 안의 목록은 원소마다 vm_q 로 따옴표 친다(vm_test TASK-96#1).
# 6 upper_internal_vars(TASK-97)
#   설명: Makefile 안에서만 쓰는 변수(레시피에서 펼칠 조각 = · 상수 :=)는 소문자로 적는다(관례 MK-3). 대문자는 사용자가 명령 줄·환경으로 덮어쓰는
#   ?= 변수(PROFILES·DRY_RUN 같은)에 남긴다. 줄 머리의 '이름 =' · ':=' · '::=' · '!=' 를 빈칸 유무·값 유무와 상관없이 보는 줄 grep 이다
#   (격차 문서 MK-3 의 잰 명령보다 넓다 — 그 명령은 '= ' 처럼 빈칸이 뒤따르는 꼴만 센다).
#   한계: define·override·export 로 만든 변수, += 로 덧붙이는 변수, 탭으로 들여 쓴 조건부 안 정의는 보지 않는다(지금 Makefile 에 없다).
# 7 t97_make_n(TASK-97)
#   설명: 이름만 바꾼 것이 동작을 바꾸지 않았는지 make -n 으로 본다 — 바꾼 변수를 펼치는 타깃 9 개 모두에서 --warn-undefined-variables 가
#   정의 안 된 변수(옛 이름을 한 곳 남긴 경우 빈 문자열로 펼쳐진다)를 알리지 않고, 세 변수를 모두 덮는 타깃 셋의 명령 줄은 바꾸기 전 출력과
#   글자까지 같다. 경고 글이 번역되지 않게 LC_ALL=C 로 돌린다. 실제로 돌리지는 않는다(레시피에 $(MAKE)·+ 가 없다).
# 8 single_brackets(TASK-98)
#   설명: bash 시험은 [ … ] 대신 [[ … ]] 를 쓴다(관례 SH-14). 격차 문서 M-4 와 같은 줄 grep 으로, 줄 머리·; & | ( { ! 뒤·then·do·빈칸 뒤의 '[ ' 를
#   시험으로 보고 주석 줄은 뺀다. S7 단위가 끝낸 경로(BRACKETS_DONE)만 본다 — 남은 경로는 단위가 끝날 때 목록에 더한다.
#   POSIX sh 로 읽히는 조각(heredoc 으로 쓰는 /etc/profile.d 파일 같은)은 [ … ] 를 남기고 줄 끝에 '# POSIX sh' 를 단다 — 그 줄은 뺀다
#   (지금 deploy/rocky/install.sh 의 rocky-podman.sh 한 줄).
#   한계: sh -c·ssh·원격 명령 문자열 안의 '[ '(POSIX sh 라 [[ 로 못 바꾼다)도 표식이 없으면 잡는다 — 그런 줄이 끝낸 경로에 생기면 표식을 단다.
#   TASK-99: heredoc 본문(VM 으로 보내는 스크립트·써 넣는 파일)은 이 스크립트가 돌리는 시험이 아니라 넘긴다 — 본문에 표식을 달면 보내는 글이
#   바뀌기 때문이다. 대신 t99_remote 가 scripts/_*.sh 의 본문·vm_ssh·sh -c·cmd= 줄에 [[ 가 없는지 본다. heredoc 은 한 줄에 하나만 안다.
#   따옴표 바로 뒤의 '[ '(vm_ssh "[ … ]", printf '[ … ]')는 정규식이 보지 않는다 — 원격 문자열이라 그대로 맞다.
#   줄 끝 주석 안의 '[ ', 여러 줄 문자열 안의 '[ ' 도 시험으로 센다(어림 검사).
#   동작(TASK-98#3): 바꾼 줄은 표식 단 검사가 돌린다. 다만 data-volume.sh 의 is_block([[ -b ]])은 테스트가 가짜 블록 장치 대신 [ -e ] 로 바꿔치기해
#   돌지 않는다. [[ 의 -lt·-ge 는 양쪽을 산술로 푼다 — install.sh 의 cur(sysctl 값, set -e)·start($(( )) 값)·remote-deploy 의 HEALTH_TIMEOUT(기본 240,
#   deploy-backend.sh 는 넘기지 않는다)은 숫자라 [ 와 같다.
