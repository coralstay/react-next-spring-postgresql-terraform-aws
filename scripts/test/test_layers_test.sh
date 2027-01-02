#!/usr/bin/env bash
# ---
# title: test_layers_test
# description: 테스트 피라미드 계층(TASK-71) 테스트 — 경계 지도 문서·다이어그램·README 링크, make 계층 타깃(test-unit·slice·integration·contract·coverage·mutation·e2e·자리표시 nfr·platform)과 make contract-update 가 맞는 층만 돌리는지(가짜 gradlew·npm·npx), 백엔드 JUnit 태그·프론트 vitest 프로젝트 분류, 커버리지 하한이 Sonar 게이트와 같은지, lib·hooks 모듈마다 단위 테스트, 모든 slice 테스트·페이지의 axe 단언, 변이 테스트(PIT·Stryker) 설정·하한, make test 는 그대로인지 검증
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# task: TASK-71, TASK-72, TASK-73, TASK-74, TASK-81, TASK-84, TASK-88, TASK-85, TASK-89, TASK-86, TASK-90, TASK-87, TASK-91, TASK-92, TASK-93, TASK-94, TASK-95
# created_date: '2026-12-08'
# updated_date: '2027-01-01'
# ---
# [왜] 커버리지 기준(백 88·프 92)이 PR 의 Sonar 게이트에만 있었고, 테스트를 층별로 돌릴 수 없어 make test 하나(전체)뿐이었다(TASK-71, 2026-11-30 조사:
#   단위 약 134·전체 기동 통합 약 90클래스, 계약 0 — 마름모꼴). 층을 나눈 규칙(태그·vitest 프로젝트)은 새 테스트가 생길 때마다 어긋날 수 있다.
# [동작] 준비: 임시 루트에 scripts/test-layer.sh·contract.sh·_vm.sh 를 복사하고 gradlew·npm·npx·k8s.sh·sonar.sh·frontend-deps.sh·e2e.sh 를 호출만 적는 가짜로 둔다
#   → 실행: 층마다 test-layer.sh <층>(VM_PROXY=0), contract.sh update → 단언: 넘긴 gradle 속성·vitest 프로젝트·환경변수, 사전 검사 순서, 자리표시 층의 안내·종료 코드 0.
#   정적 검사: Makefile·build.gradle.kts·vitest.config.mts·IntegrationTest.java·테스트 소스의 태그, docs/test-boundaries.md·diagrams/test-boundaries.dot,
#   scripts/_sonar.sh 의 게이트 값. 경계별 테스트 위치 glob 이 실제 파일과 맞는지(TASK-71#4)는 repo_test.sh 가 본다.
#   TASK-74: slice 테스트 파일마다 axe 단언·page.tsx 마다 axe 단언 테스트(역방향 사본 포함), Stryker·PIT 설정과 변이 점수 하한 = 문서 표, 고정 버전·lock.
# [확인] 이 파일 자체(scripts/test.sh 가 부른다). 실제 gradle·vitest 실행 결과와 층별 개수는 TASK-71·TASK-73 카드 노트에 있다.
# [한계] 실제 gradle·vitest·Testcontainers 는 부르지 않는다 — JUnit 태그 필터가 실제로 몇 개를 고르는지는 make test-unit 등 실행으로만 확인된다.
#   태그 분류 검사는 소스 문자열(ApplicationContextRunner·@IntegrationTest·@SpringBootTest)로 하므로, 다른 방식으로 컨텍스트를 띄우는 테스트는 잡지 못한다.
# shellcheck disable=SC2016 # sh -c '...' 안의 $ 는 하위 셸에서 풀린다
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT" || exit 1

failures=0
passes=0
OUT=""
RC=0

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
run_capture() { OUT="$("$@" 2>&1)"; RC=$?; }
has_text() { grep -qF -- "$1" <<<"$OUT" || { echo "missing text: $1"; echo "--- output:"; echo "$OUT"; return 1; }; }
rc_is() { [ "$RC" = "$1" ] || { echo "rc=$RC (기대 $1)"; echo "$OUT"; return 1; }; }
has_make_target() { grep -Eq "^$1:" Makefile; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

DOC=docs/test-boundaries.md
DOT=diagrams/test-boundaries.dot
GRADLE=backend/build.gradle.kts
VITEST=frontend/vitest.config.mts
BTEST=backend/src/test/java/com/example/board

echo "test-layers tests"

# ================================================================ TASK-71#1 경계 지도 문서·다이어그램·README
check "TASK-71#1 $DOC 가 있고 source-header 헤더(license AGPL-3.0-only)를 갖는다" \
  sh -c "head -n1 $DOC | grep -qx -- '---' && sed -n '2,12p' $DOC | grep -qx 'license: AGPL-3.0-only' && sed -n '2,12p' $DOC | grep -q '^title: '"
boundary_ids() { sed -nE 's/^### B([0-9]+)\. .*/\1/p' "$DOC"; }
check "TASK-71#1 경계 지도에 경계가 B1..B13 순서대로 13개" sh -c '[ "$(sed -nE "s/^### B([0-9]+)\. .*/\1/p" '"$DOC"' | tr "\n" " ")" = "1 2 3 4 5 6 7 8 9 10 11 12 13 " ]'
t_boundary_fields() {
  python3 - "$DOC" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
secs = re.split(r"^### (B\d+)\. ", text, flags=re.M)[1:]
bad = []
for i in range(0, len(secs), 2):
    bid, body = secs[i], secs[i + 1].split("\n## ")[0]
    for field in ("건너는 것", "테스트 종류", "위치", "make 타깃", "현황·빈틈"):
        if not re.search(rf"^- {field}: \S", body, flags=re.M):
            bad.append(f"{bid}: '- {field}:' 줄 없음")
for b in bad:
    print(b)
sys.exit(1 if bad else 0)
PY
}
check "TASK-71#1 경계마다 건너는 것·테스트 종류·위치·make 타깃·현황·빈틈이 있다" t_boundary_fields
t_boundary_make_targets() {
  local id line t bad=0
  for id in $(boundary_ids); do
    line="$(awk -v h="### B$id. " 'index($0, h) == 1 { f = 1; next } /^##/ { f = 0 } f && /^- make 타깃:/' "$DOC")"
    while IFS= read -r t; do
      [ -n "$t" ] || continue
      has_make_target "$t" || { echo "B$id: make $t 타깃이 Makefile 에 없다"; bad=1; }
    done < <(grep -oE 'make [a-z0-9-]+' <<<"$line" | awk '{ print $2 }')
    grep -qE 'make [a-z0-9-]+' <<<"$line" || { echo "B$id: make 타깃이 없다"; bad=1; }
  done
  return "$bad"
}
check "TASK-71#1 경계마다 적은 make 타깃이 Makefile 에 실제로 있다" t_boundary_make_targets
t_dot_nodes() {
  local id bad=0
  for id in $(boundary_ids); do
    grep -Eq "^[[:space:]]*b${id}[[:space:]]*\\[" "$DOT" || { echo "$DOT 에 노드 b$id 가 없다"; bad=1; }
  done
  [ "$(grep -cE '^[[:space:]]*b[0-9]+[[:space:]]*\[' "$DOT")" = 13 ] || { echo "$DOT 의 경계 노드가 13개가 아니다"; bad=1; }
  return "$bad"
}
check "TASK-71#1 $DOT 가 경계 노드 b1..b13 을 문서와 같게 갖는다" t_dot_nodes
check "TASK-71#1 $DOT 는 // alt: 줄과 센티넬 색(#f000xx)만 쓴다" \
  sh -c "head -n1 $DOT | grep -q '^// alt: ' && ! grep -oE '(color|fillcolor|fontcolor|bgcolor)=\"#[0-9a-fA-F]{6}\"' $DOT | grep -viE '\"#f000[0-9a-f]{2}\"'"
check "TASK-71#1 렌더된 docs/diagrams/test-boundaries.svg 가 있고 문서가 <!--dot:test-boundaries--> 블록으로 쓴다" \
  sh -c "test -f docs/diagrams/test-boundaries.svg && grep -q '<!--dot:test-boundaries-->' $DOC && grep -q '<!--/dot:test-boundaries-->' $DOC"
check "TASK-71#1 사용자 여정 목록(J1..)이 5개 이상 있다(TASK-75 E2E 의 입력)" \
  sh -c "awk '/^## 사용자 여정/ { f = 1; next } /^## / { f = 0 } f' $DOC | grep -cE '^- J[0-9]+ ' | awk '{ exit !(\$1 >= 5) }'"
check "TASK-71#1 README 테스트 절이 경계 지도(docs/test-boundaries.md)를 가리킨다" grep -qF '(docs/test-boundaries.md)' README.md

# ================================================================ TASK-71#2 계층 타깃
for t in test-unit test-slice test-integration test-contract test-e2e test-nfr test-platform test-mutation test-coverage; do
  check "TASK-71#2 make $t 타깃" has_make_target "$t"
done
for l in unit slice contract nfr platform mutation coverage; do
  check "TASK-71#2 make test-$l 은 scripts/test-layer.sh $l 을 부른다" sh -c "make -n test-$l | grep -qx './scripts/test-layer.sh $l'"
done
check "TASK-71#2 make test-integration 은 scripts/test-integration.sh(통합 층만)를 부른다" sh -c 'make -n test-integration | grep -qx "./scripts/test-integration.sh"'
check "TASK-71#2 make test-e2e 는 make e2e 와 같은 scripts/e2e.sh 를 부른다" sh -c 'make -n test-e2e | grep -q "scripts/e2e.sh"'
check "TASK-71#2 scripts/test-layer.sh 는 실행 가능하고 맥이면 VM 으로 넘긴다(vm_proxy_if_mac)" \
  sh -c 'test -x scripts/test-layer.sh && grep -q "vm_proxy_if_mac" scripts/test-layer.sh'
check "TASK-71#2 scripts/test-integration.sh 는 gradle 통합 태그 층만 돌린다(-PtestLayer=integration)" grep -q 'gradlew test -PtestLayer=integration' scripts/test-integration.sh

# 임시 루트: test-layer.sh 만 진짜, 나머지는 호출만 적는 가짜
TR="$TMP/tr"
mkdir -p "$TR/scripts" "$TR/backend" "$TR/frontend" "$TR/bin" "$TR/state"
cp scripts/test-layer.sh scripts/contract.sh scripts/_vm.sh "$TR/scripts/"
for s in k8s sonar frontend-deps e2e; do
  printf '#!/usr/bin/env bash\necho "%s $*" >>"%s/state/calls.log"\n' "$s" "$TR" >"$TR/scripts/$s.sh"
done
printf '#!/usr/bin/env bash\necho "gradlew $*" >>"%s/state/calls.log"\n' "$TR" >"$TR/backend/gradlew"
printf '#!/usr/bin/env bash\necho "npm $*" >>"%s/state/calls.log"\n' "$TR" >"$TR/bin/npm"
printf '#!/usr/bin/env bash\necho "npx CONTRACT_UPDATE=${CONTRACT_UPDATE:-} $*" >>"%s/state/calls.log"\n' "$TR" >"$TR/bin/npx"
chmod +x "$TR/scripts/"*.sh "$TR/backend/gradlew" "$TR/bin/npm" "$TR/bin/npx"
layer_run() { : >"$TR/state/calls.log"; run_capture env VM_PROXY=0 VM_HOST_OS=Linux PATH="$TR/bin:$PATH" "$TR/scripts/test-layer.sh" "$@"; }
calls() { cat "$TR/state/calls.log"; }
called() { grep -qF -- "$1" "$TR/state/calls.log" || { echo "호출 없음: $1"; calls; return 1; }; }
not_called() { ! grep -qF -- "$1" "$TR/state/calls.log" || { echo "호출되면 안 됨: $1"; calls; return 1; }; }
first_line() { grep -nF -- "$1" "$TR/state/calls.log" | head -1 | cut -d: -f1; }
preflight_first() {
  local k s g
  k="$(first_line "k8s stop-if-running make test-$1")"
  s="$(first_line "sonar refuse-if-running make test-$1")"; g="$(first_line "gradlew")"
  [ -n "$k" ] && [ -n "$s" ] && [ -n "$g" ] && [ "$k" -lt "$g" ] && [ "$s" -lt "$g" ] || { echo "k3s 정지($k)·SonarQube 거부($s)가 gradle($g)보다 먼저여야 한다"; calls; return 1; }
}

t_unit() {
  layer_run unit
  rc_is 0 && called "gradlew test -PtestLayer=unit" && called "npm test -- --project unit" && not_called "-Pcoverage" && preflight_first unit
}
check "TASK-71#2 test-unit: gradle 단위 층(-PtestLayer=unit)과 vitest unit 프로젝트만, gradle 전에 k3s 정지·SonarQube 거부" t_unit
t_slice() {
  layer_run slice
  rc_is 0 && called "gradlew test -PtestLayer=slice" && called "npm test -- --project slice" && not_called "PtestLayer=unit" && preflight_first slice
}
check "TASK-71#2 test-slice: gradle 슬라이스 층(-PtestLayer=slice)과 vitest slice 프로젝트만" t_slice
t_coverage() {
  layer_run coverage
  rc_is 0 && called "gradlew -Pcoverage test jacocoTestReport jacocoTestCoverageVerification" && called "npm run test:coverage" \
    && not_called "PtestLayer" && preflight_first coverage
}
check "TASK-71#3 test-coverage: gradle 전체 + JaCoCo 하한 검사, vitest 전체 + 커버리지 하한(층 필터 없음)" t_coverage
placeholder() {
  layer_run "$1"
  rc_is 0 && has_text "아직 없음" && has_text "$2" && [ ! -s "$TR/state/calls.log" ] || { echo "자리표시 층은 아무것도 돌리지 않는다"; calls; return 1; }
}
t_contract() {
  layer_run contract
  rc_is 0 && called "gradlew test -PtestLayer=contract" && not_called "--project" && preflight_first contract || return 1
  if ! grep -qx "npm test" "$TR/state/calls.log" || grep -qF "아직 없음" <<<"$OUT"; then echo "vitest 전체(npm test)를 돌려야 한다"; calls; return 1; fi
}
check "TASK-73#1 TASK-73#3 test-contract: gradle 계약 태그 층(-PtestLayer=contract)과 vitest 전체(모든 MSW 모의의 스펙 검사가 unit·slice 안에서 돈다), gradle 전에 사전 검사" t_contract
contract_update() { : >"$TR/state/calls.log"; run_capture env VM_PROXY=0 VM_HOST_OS=Linux PATH="$TR/bin:$PATH" "$TR/scripts/contract.sh" "$@"; }
t_contract_update() {
  local k g d x
  contract_update update
  rc_is 0 && called "gradlew test -PtestLayer=contract -PcontractUpdate --tests *.OpenApiContractTest" \
    && called "npx CONTRACT_UPDATE=1 vitest run --project contract src/contract/api-types.test.ts" && has_text "make test-contract" || return 1
  k="$(first_line "k8s stop-if-running make contract-update")"; g="$(first_line "gradlew")"
  d="$(first_line "frontend-deps")"; x="$(first_line "npx")"
  [ -n "$k" ] && [ "$k" -lt "$g" ] && [ "$g" -lt "$d" ] && [ "$d" -lt "$x" ] || { echo "순서: k3s 정지($k) → gradle($g) → frontend-deps($d) → npx($x)"; calls; return 1; }
}
check "TASK-73#1 TASK-73#2 make contract-update: k3s 정지 → gradle 갱신 모드(-PcontractUpdate, OpenApiContractTest 만) → 의존성 → 생성 타입 다시 쓰기(CONTRACT_UPDATE=1)" t_contract_update
t_contract_update_usage() { contract_update; [ "$RC" = 2 ] && has_text "update" && [ ! -s "$TR/state/calls.log" ]; }
check "TASK-73#1 scripts/contract.sh 는 update 말고는 사용법을 보이고 2(아무것도 돌리지 않는다)" t_contract_update_usage
check "TASK-73#1 make contract-update 는 scripts/contract.sh update 를 부르고, 맥이면 VM 에서 만든 두 파일을 가져온다" \
  sh -c 'make -n contract-update | grep -qx "./scripts/contract.sh update" && test -x scripts/contract.sh && grep -q "vm_proxy_if_mac" scripts/contract.sh && grep -q "contract/openapi.json frontend/src/lib/api-schema.gen.ts" scripts/contract.sh'
check "TASK-71#2 test-nfr: 아직 없음 — TASK-77 안내 후 0" placeholder nfr TASK-77
check "TASK-71#2 test-platform: 아직 없음 — TASK-76 안내 후 0" placeholder platform TASK-76
t_mutation() {
  layer_run mutation
  rc_is 0 && called "gradlew pitest --console=plain" && called "npm run test:mutation" && not_called "PtestLayer" && not_called "--project" \
    && preflight_first mutation || return 1
  if grep -qF "아직 없음" <<<"$OUT"; then echo "자리표시가 아니라 실제로 돌아야 한다"; return 1; fi
  [ "$(first_line "gradlew pitest")" -lt "$(first_line "npm run test:mutation")" ] || { echo "PIT(백엔드) 다음에 Stryker(프론트)"; calls; return 1; }
}
check "TASK-74#3 test-mutation: gradle pitest(PIT, 백엔드 핵심 패키지)와 npm run test:mutation(Stryker, 프론트 핵심 모듈)을 돌린다, gradle 전에 k3s 정지·SonarQube 거부" t_mutation
t_unknown() { layer_run bogus; [ "$RC" != 0 ] && has_text "unit" && [ ! -s "$TR/state/calls.log" ]; }
check "TASK-71#2 모르는 층 이름은 사용법을 보이고 실패한다(아무것도 돌리지 않는다)" t_unknown
t_no_arg() { layer_run; [ "$RC" != 0 ] && [ ! -s "$TR/state/calls.log" ]; }
check "TASK-71#2 층 이름이 없으면 실패한다" t_no_arg

# 백엔드 층 나누기: JUnit 태그(integration = @IntegrationTest 메타 애너테이션, slice = 클래스의 @Tag("slice")), 태그 없음 = 단위
check "TASK-71#2 build.gradle.kts 가 testLayer 속성으로 JUnit 태그를 고른다(unit 은 slice·integration 제외)" \
  sh -c "grep -q 'gradleProperty(\"testLayer\")' $GRADLE && grep -q 'excludeTags(\"slice\", \"integration\")' $GRADLE && grep -q 'includeTags(\"slice\")' $GRADLE && grep -q 'includeTags(\"integration\")' $GRADLE"
check "TASK-73#1 build.gradle.kts 의 contract 층은 @Tag(\"contract\") 를 고르고, 계약 파일·갱신 속성을 테스트에 넘긴다" \
  sh -c "grep -q 'includeTags(\"contract\")' $GRADLE && grep -q 'systemProperty(\"contract.dir\"' $GRADLE && grep -q 'systemProperty(\"contract.update\"' $GRADLE"
t_contract_tags() {
  local spec="$BTEST/contract/OpenApiContractTest.java" rules="$BTEST/contract/OpenApiContractRulesTest.java"
  if ! grep -q '^@Tag("contract")' "$spec" || ! grep -q '^@IntegrationTest' "$spec"; then
    echo "$spec: @IntegrationTest + @Tag(\"contract\") 여야 한다(공유 통합 컨텍스트)"; return 1
  fi
  if ! grep -q '^@Tag("contract")' "$rules" || grep -qE '^@(IntegrationTest|SpringBootTest|Tag\("(slice|integration)"\))' "$rules"; then
    echo "$rules: 스프링 없는 단위 + @Tag(\"contract\") 여야 한다"; return 1
  fi
}
check "TASK-73#1 계약 테스트 클래스의 층 태그: 스펙 비교는 통합(@IntegrationTest)+contract, 규칙 테스트는 단위+contract" t_contract_tags
check "TASK-71#2 @IntegrationTest 메타 애너테이션이 @Tag(\"integration\") 을 단다" grep -q '^@Tag("integration")' "$BTEST/support/IntegrationTest.java"
# 층 태그 지킴이: @Test 가 있는 모든 .java 클래스(이름과 무관)를 본다. 표식 문자열로 무엇을 띄우는지 가른다:
#   컨테이너·전체 기동(@IntegrationTest·@SpringBootTest·@Testcontainers·*Container) → 통합 태그(@IntegrationTest 또는 @Tag("integration"))
#   @DataJpaTest 도 통합만(TASK-72 리뷰): 컨테이너를 @Import 한 설정(BoardJpaSliceConfiguration 등)에서 받으면 이 파일에 *Container 문자열이 없다
#   스프링 슬라이스·부분 컨텍스트·stub(@WebMvcTest·@DataJpaTest·@JsonTest·@RestClientTest·@ContextConfiguration·ApplicationContextRunner·WireMock·OAuthProviderStub)
#     → slice 또는 integration 태그.  표식 없음 → 층 태그 없음(단위)
tags_guard() {  # <디렉터리>
  local f bad=0 integ slice
  while IFS= read -r f; do
    grep -qE '@(Test|ParameterizedTest|RepeatedTest|TestFactory)\b' "$f" || continue
    integ=0; slice=0
    grep -qE '^\s*@IntegrationTest\b|^\s*@Tag\("integration"\)' "$f" && integ=1
    grep -qE '^\s*@Tag\("slice"\)' "$f" && slice=1
    if grep -qE '@IntegrationTest\b|@SpringBootTest\b|@Testcontainers\b|GenericContainer|PostgreSQLContainer|MinIOContainer|@DataJpaTest\b' "$f"; then
      [ "$integ" = 1 ] && [ "$slice" = 0 ] || { echo "$f: 컨테이너·전체 기동 테스트는 통합 태그만(@IntegrationTest 또는 @Tag(\"integration\"))"; bad=1; }
    elif grep -qE '@(WebMvcTest|DataJpaTest|JsonTest|RestClientTest|ContextConfiguration)\b|ApplicationContextRunner|WireMock|OAuthProviderStub' "$f"; then
      [ "$integ" = 1 ] || [ "$slice" = 1 ] || { echo "$f: 스프링 슬라이스·부분 컨텍스트·stub 테스트에 층 태그(slice)가 없다 — 단위 층에 섞인다"; bad=1; }
    else
      [ "$integ" = 0 ] && [ "$slice" = 0 ] || { echo "$f: 스프링·컨테이너 없는 테스트에 층 태그"; bad=1; }
    fi
  done < <(find "$1" -name '*.java' ! -path '*/support/IntegrationTest.java')
  return "$bad"
}
t_tags_consistent() { tags_guard "$BTEST"; }
check "TASK-71#2 백엔드 테스트 클래스(@Test 가 있는 모든 .java)의 층 태그가 소스와 맞다(통합=컨테이너·전체 기동, 슬라이스=스프링 슬라이스·부분 컨텍스트·stub, 나머지=태그 없음)" t_tags_consistent
# 역방향: 픽스처(scripts/test/fixtures/test-layers/*.java)마다 지킴이가 잡아야 한다 — 이름이 *Test.java 가 아닌 것도
FX=scripts/test/fixtures/test-layers
t_guard_catches() {
  local f d
  for f in "$FX"/bad/*.java; do
    d="$(mktemp -d "$TMP/g.XXXX")"; cp "$f" "$d/"
    if tags_guard "$d" >/dev/null 2>&1; then echo "지킴이가 $f 를 놓쳤다"; return 1; fi
  done
  d="$(mktemp -d "$TMP/g.XXXX")"; cp "$FX"/good/*.java "$d/"
  tags_guard "$d" || { echo "올바르게 태그한 픽스처까지 막았다"; return 1; }
  [ "$(find "$FX/bad" -name '*.java' | wc -l)" -ge 5 ]
}
check "TASK-71#2 TASK-72#3 층 태그 지킴이는 태그 없는 @WebMvcTest·@Testcontainers·*Container·OAuthProviderStub·@ContextConfiguration 클래스(이름 무관)와 slice 태그 컨테이너 테스트·slice 태그 @DataJpaTest 를 잡는다(역방향 픽스처)" t_guard_catches

# 프론트 층 나누기: vitest projects(unit = lib·hooks·루트 설정 테스트, slice = app·components 렌더 + MSW)
check "TASK-71#2 TASK-73#2 vitest.config.mts 가 unit·slice·contract 프로젝트를 정의한다" \
  sh -c "grep -q 'projects:' $VITEST && grep -q 'name: \"unit\"' $VITEST && grep -q 'name: \"slice\"' $VITEST && grep -q 'name: \"contract\"' $VITEST"
check "TASK-73#3 vitest 전체 실행 끝에 모의되지 않은 스펙 연산을 알리는 reporter 가 걸려 있고, setup 이 파일마다 모의 연산을 기록한다" \
  sh -c "grep -q 'contract-ops-reporter.ts' $VITEST && grep -q 'CONTRACT_OPS_DIR' frontend/vitest.setup.ts && grep -q 'process.exitCode = 1' frontend/src/test/contract-ops-reporter.ts"
check "TASK-73#1 @IntegrationTest 가 실제 응답 계약 검사 확장을 달고, 테스트 픽스처 설정이 응답 검사 필터를 등록한다" \
  sh -c "grep -q '^@ExtendWith(ContractViolationsExtension.class)' $BTEST/support/IntegrationTest.java && grep -q 'ContractResponseFilter' $BTEST/support/TestFixturesConfiguration.java"
check "TASK-73#3 vitest.setup.ts 가 모든 테스트의 MSW 서버에 계약 검사를 걸고 위반이면 실패시킨다" \
  sh -c "grep -q 'installContractChecks(server)' frontend/vitest.setup.ts && grep -q 'takeViolations()' frontend/vitest.setup.ts"
t_vitest_partition() {
  python3 - "$VITEST" <<'PY'
import pathlib, re, sys
cfg = open(sys.argv[1], encoding="utf-8").read()
def globs(name):
    m = re.search(r'name: "%s"[^\n]*\n\s*include: \[([^\]]*)\]' % name, cfg)
    if not m:
        sys.exit(f"{name} 프로젝트의 include 를 찾지 못했다(name 다음 줄에 include: [...] 한 줄)")
    return re.findall(r'"([^"]+)"', m.group(1))
def rx(g):
    out, i = "", 0
    while i < len(g):
        if g.startswith("**/", i): out += "(?:.*/)?"; i += 3
        elif g[i] == "*": out += "[^/]*"; i += 1
        elif g[i] == "{":
            j = g.index("}", i); out += "(?:" + "|".join(map(re.escape, g[i + 1:j].split(","))) + ")"; i = j + 1
        else: out += re.escape(g[i]); i += 1
    return re.compile(out + r"\Z")
proj = {n: [rx(g) for g in globs(n)] for n in ("unit", "slice", "contract")}
root = pathlib.Path("frontend")
bad = []
for p in sorted(root.glob("src/**/*.test.*")):
    rel = p.relative_to(root).as_posix()
    hit = [n for n, rs in proj.items() if any(r.match(rel) for r in rs)]
    if len(hit) != 1:
        bad.append(f"{rel}: 프로젝트 {hit or '없음'}")
for b in bad: print(b)
sys.exit(1 if bad else 0)
PY
}
check "TASK-71#2 프론트 테스트 파일마다 vitest 프로젝트 하나(unit·slice·contract)에만 든다" t_vitest_partition

# TASK-71#B1 커밋 훅의 make test 는 그대로(빠른 집합) — 무거운 층은 별도 타깃
# make 가 make test 안에서 돌 때(VM: make test → test.sh → 이 스위트)도 같은 결과가 나오게 make 환경변수를 지우고 정확히 비교한다
make_n_test() { env -u MAKEFLAGS -u MAKELEVEL -u MFLAGS make -n --no-print-directory test 2>/dev/null; }
t_make_test_unchanged() {
  local out
  out="$(make_n_test)"; [ "$out" = "./scripts/test.sh" ] || { echo "make -n test: [$out]"; return 1; }
  out="$(MAKELEVEL=1 MAKEFLAGS=w make_n_test)"; [ "$out" = "./scripts/test.sh" ] || { echo "MAKELEVEL=1 에서 make -n test: [$out]"; return 1; }
}
check "TASK-71#2 TASK-71#B1 make test 는 여전히 scripts/test.sh 한 줄만 부른다(정확히 비교, 중첩 make 에서도)" t_make_test_unchanged
check "TASK-71#2 TASK-71#B1 커밋 훅 testCommand 는 그대로 make test" \
  sh -c 'python3 -c "import json;print(json.load(open(\".claude-code-agile-hooks.json\"))[\"testCommand\"])" | grep -qx "make test"'
check "TASK-71#2 TASK-71#B1 TASK-74#3 scripts/test.sh 는 층 필터·커버리지·E2E·변이(PIT·Stryker)·자리표시 층을 부르지 않는다(전체 gradle test·npm test 그대로)" \
  sh -c '! grep -qE "test-layer\.sh|PtestLayer|Pcoverage|test:coverage|e2e\.sh|--project|pitest|stryker|test:mutation" scripts/test.sh && grep -q "gradlew test --console=plain" scripts/test.sh && grep -qx "  npm test" scripts/test.sh'
check "TASK-71#2 TASK-71#B1 scripts/test.sh 가 이 스위트를 부른다" grep -q 'scripts/test/test_layers_test.sh' scripts/test.sh

# ================================================================ TASK-71#3 커버리지 하한 = Sonar CI 게이트
sonar_gate() { awk -v g="board-ci-$1" '$1 == g && $2 == "coverage" { print $4 }' scripts/_sonar.sh; }
t_backend_floor() {
  local gate; gate="$(sonar_gate backend)"
  [ -n "$gate" ] || { echo "scripts/_sonar.sh 에 board-ci-backend coverage 가 없다"; return 1; }
  grep -q 'jacocoTestCoverageVerification' "$GRADLE" || { echo "jacocoTestCoverageVerification 설정 없음"; return 1; }
  grep -qE "coverageGate = \"0\.$gate\"" "$GRADLE" || { echo "build.gradle.kts 의 coverageGate 가 Sonar 게이트 0.$gate 와 다르다"; grep -n coverageGate "$GRADLE"; return 1; }
  if ! grep -qF 'for (c in listOf("LINE", "BRANCH"))' "$GRADLE" || ! grep -qF 'value = "COVEREDRATIO"' "$GRADLE"; then
    echo "LINE·BRANCH COVEREDRATIO 규칙이 있어야 한다"; return 1
  fi
}
check "TASK-71#3 백엔드 JaCoCo violationRules(LINE·BRANCH)의 게이트 값이 Sonar CI 게이트(board-ci-backend coverage)와 같다" t_backend_floor
t_frontend_floor() {
  local gate; gate="$(sonar_gate frontend)"
  [ -n "$gate" ] || { echo "scripts/_sonar.sh 에 board-ci-frontend coverage 가 없다"; return 1; }
  grep -qE "COVERAGE_GATE = $gate\b" "$VITEST" || { echo "vitest.config.mts 의 COVERAGE_GATE 가 Sonar 게이트 $gate 와 다르다"; grep -n COVERAGE_GATE "$VITEST"; return 1; }
  if ! grep -q 'thresholds:' "$VITEST" || ! grep -qE '^\s+lines: ' "$VITEST" || ! grep -qE '^\s+branches: ' "$VITEST"; then
    echo "thresholds 의 lines·branches 가 없다"; return 1
  fi
}
check "TASK-71#3 프론트 vitest coverage.thresholds(lines·branches)의 게이트 값이 Sonar CI 게이트(board-ci-frontend coverage)와 같다" t_frontend_floor
t_floor_gap_documented() {
  # 지금 코드가 게이트에 못 미치는 지표만 실측값(내림)을 하한(floor)으로 두고, 그 값과 빈틈을 경계 지도 문서의 커버리지 절에 적는다.
  # 게이트 미만 floor 는 빈틈이라 그 값과 '빈틈' 을 적는다. 게이트 이상 floor 는 래칫(TASK-72 — 실측이 게이트를 넘은 뒤 떨어지지 않게 묶는다)이라
  # 그 값과 '래칫' 을 적는다. 어느 쪽이든 Sonar 게이트 값 자체는 바꾸지 않는다
  local sec v bgate fgate
  sec="$(awk '/^## 커버리지 하한/ { f = 1; next } /^## / { f = 0 } f' "$DOC")"
  [ -n "$sec" ] || { echo "$DOC 에 '## 커버리지 하한' 절이 없다"; return 1; }
  bgate="0.$(sonar_gate backend)"; fgate="$(sonar_gate frontend)"
  floor_ok() {  # <이름> <floor> <게이트>
    local kind=래칫 row
    awk -v a="$2" -v b="$3" 'BEGIN { exit !(a < b) }' && kind=빈틈
    # 종류(빈틈·래칫)는 절 어디가 아니라 그 floor 값이 있는 표 행에 있어야 한다(TASK-72 리뷰: 절 전체를 보면 늘 통과했다)
    row="$(grep -F "**$2**" <<<"$sec" | grep '^| '"$1"' ' | head -1)"
    [ -n "$row" ] || { echo "$1 floor $2 가 커버리지 표의 $1 행에 없다"; return 1; }
    grep -q "| $kind" <<<"$row" || { echo "$1 floor $2 행의 마지막 칸이 $kind 로 시작하지 않는다: $row"; return 1; }
  }
  while IFS= read -r v; do
    [ -z "$v" ] || floor_ok 백엔드 "$v" "$bgate" || return 1
  done < <(sed -nE 's/^val coverageFloor = mapOf\((.*)\)$/\1/p' "$GRADLE" | grep -oE '"0\.[0-9]+"' | tr -d '"')
  while IFS= read -r v; do
    [ -z "$v" ] || floor_ok 프론트 "$v" "$fgate" || return 1
  done < <(sed -nE 's/^const COVERAGE_FLOOR = \{(.*)\};$/\1/p' "$VITEST" | grep -oE '[0-9]+(\.[0-9]+)?')
}
check "TASK-71#3 TASK-72#4 실측 floor 는 그 값과 함께 게이트 미만이면 빈틈, 게이트 이상이면 래칫으로 경계 지도 커버리지 절에 적혀 있다" t_floor_gap_documented
t_floor_headroom() {
  # floor 규칙: 실측(%)에서 0.5%p 여유를 뺀 값을 정수 %로 내린다 — 동시성 테스트의 분기 한두 개 흔들림으로 CI coverage job 이 빨개지지 않게
  python3 - "$DOC" "$GRADLE" "$VITEST" <<'PY'
import math, re, sys
doc, gradle, vitest = (open(p, encoding="utf-8").read() for p in sys.argv[1:4])
rows = re.findall(r"^\| (백엔드|프론트) (\S+) \| \d+ \| ([\d.]+)% [^|]*\| \*\*([\d.]+)\*\*", doc, flags=re.M)
cfg = [float(v) * 100 for v in re.findall(r'"(0\.\d+)"', (re.search(r"^val coverageFloor = mapOf\((.*)\)$", gradle, re.M) or ["", ""])[1])]
cfg += [float(v) for v in re.findall(r"[\d.]+", (re.search(r"^const COVERAGE_FLOOR = \{(.*)\};$", vitest, re.M) or ["", ""])[1])]
bad = []
doc_floors = []
for side, metric, measured, floor in rows:
    f = float(floor) * (100 if float(floor) < 1 else 1)
    doc_floors.append(round(f, 3))
    want = math.floor(float(measured) - 0.5)
    if abs(f - want) > 1e-9:
        bad.append(f"{side} {metric}: floor {f:g}% ≠ 내림(실측 {measured}% - 0.5%p) = {want}%")
if sorted(doc_floors) != sorted(round(c, 3) for c in cfg):
    bad.append(f"문서 floor {sorted(doc_floors)} ≠ 설정 floor {sorted(cfg)}")
if not rows:
    bad.append("커버리지 표에 floor(**값**) 행이 없다")
print("\n".join(bad)); sys.exit(1 if bad else 0)
PY
}
check "TASK-71#3 floor 는 실측에서 0.5%p 여유를 두고 정수 %로 내린 값이고, 문서 표와 build.gradle.kts·vitest.config.mts 값이 같다" t_floor_headroom
t_frontend_floor_enforced() {
  # vitest thresholds 가 floor 를 적힌 그대로 건다 — Math.min(게이트, floor) 같은 식은 게이트 위의 floor 를 조용히 깎는다(TASK-72 리뷰)
  if grep -qE '^const COVERAGE_FLOOR = \{[^}]*branches' "$VITEST"; then
    grep -qE '^\s+branches: COVERAGE_FLOOR\.branches,$' "$VITEST" || { echo "thresholds.branches 가 COVERAGE_FLOOR.branches 그대로가 아니다"; grep -n 'branches:' "$VITEST"; return 1; }
  else
    grep -qE '^\s+branches: COVERAGE_GATE,$' "$VITEST" || { echo "floor 가 없으면 thresholds.branches 는 COVERAGE_GATE"; return 1; }
  fi
  grep -qE '^\s+lines: COVERAGE_GATE,$' "$VITEST" || { echo "thresholds.lines 가 COVERAGE_GATE 가 아니다"; return 1; }
  ! grep -qE 'Math\.(min|max)\(' "$VITEST" || { echo "thresholds 에 Math.min/max 식 — floor 를 그대로 걸어라"; return 1; }
}
check "TASK-72#4 vitest thresholds 는 floor 를 적힌 그대로 건다(게이트로 깎지 않는다)" t_frontend_floor_enforced
# 역방향: floor 검사들이 실제로 무는지 — 어긋난 지도·설정 사본으로 돌리면 실패해야 한다
# shellcheck disable=SC2030,SC2031 # 사본 경로는 (…) 하위 셸에서만 바꾼다 — 원본 DOC·VITEST 는 그대로 둔다
t_floor_checks_bite() {
  local d; d="$(mktemp -d "$TMP/floor.XXXX")"
  # 래칫 행을 빈틈으로 바꾼 지도(다른 행에 빈틈이 있어도 잡아야 한다)
  sed -E '/^\| 백엔드 BRANCH /s/\| 래칫/| 빈틈/' "$DOC" >"$d/kind.md"
  grep -q '^| 백엔드 BRANCH .*| 빈틈' "$d/kind.md" || { echo "변형 실패(kind)"; return 1; }
  if (DOC="$d/kind.md"; t_floor_gap_documented >/dev/null 2>&1); then echo "행의 종류가 틀린 지도를 놓쳤다"; return 1; fi
  # floor 값을 문서에서만 바꾼 지도(설정과 어긋남)
  sed -E '/^\| 백엔드 BRANCH /s/\*\*0\.91\*\*/**0.90**/' "$DOC" >"$d/value.md"
  if (DOC="$d/value.md"; t_floor_headroom >/dev/null 2>&1); then echo "문서·설정 floor 불일치를 놓쳤다"; return 1; fi
  # Math.min 으로 floor 를 깎는 vitest 설정
  sed -E 's/^([[:space:]]+)branches: COVERAGE_FLOOR\.branches,$/\1branches: Math.min(COVERAGE_GATE, COVERAGE_FLOOR.branches),/' "$VITEST" >"$d/vitest.mts"
  grep -q 'Math.min' "$d/vitest.mts" || { echo "변형 실패(vitest)"; return 1; }
  if (VITEST="$d/vitest.mts"; t_frontend_floor_enforced >/dev/null 2>&1); then echo "Math.min 으로 깎은 floor 를 놓쳤다"; return 1; fi
  # 올바른 원본은 통과한다
  t_floor_gap_documented >/dev/null && t_frontend_floor_enforced >/dev/null
}
check "TASK-72#4 floor 검사는 행의 종류가 틀린 지도·문서와 설정이 어긋난 floor·Math.min 으로 깎은 vitest 설정을 잡는다(역방향)" t_floor_checks_bite
check "TASK-71#3 make sonar-scan 의 프론트 커버리지는 하한을 끈다(판정은 Sonar 게이트 — 하한 실패로 분석이 빠지지 않게)" \
  sh -c 'grep -qF "npm run test:coverage -- --coverage.thresholds.lines=0 --coverage.thresholds.branches=0" scripts/sonar.sh && ! grep -qE "gradlew[^#]*jacocoTestCoverageVerification" scripts/sonar.sh'
check "TASK-71#3 CI 가 make test-coverage 를 돌린다(ci.yml)" grep -qE '^\s+run: make test-coverage$' .github/workflows/ci.yml

# 카드 DoD 증거 검사: card_notes <번호> <문자열> — task-<번호> 카드의 '## Implementation Notes' 아래에 문자열이 그대로 있으면 0.
# 찾기는 awk 하나로 끝낸다(TASK-81): 예전 'awk … | grep -qF' 는 grep 이 먼저 끝나면 awk 가 SIGPIPE(141)로 죽고 pipefail 이
# 그것을 실패로 셌다 — VM 에서 300번 중 2번(PIPESTATUS 141 0). 문자열은 ENVIRON 으로 넘긴다(awk -v 는 \ 를 풀어 버린다).
# CARD_DIR 은 역방향 검사가 사본 카드로 돌릴 때만 바꾼다.
card_notes() {
  local card; card="$(find "${CARD_DIR:-backlog/tasks}" -maxdepth 1 -name "task-$1 -*.md")"
  [ -n "$card" ] || { echo "TASK-$1 카드 없음"; return 1; }
  [ "$(printf '%s\n' "$card" | wc -l)" -eq 1 ] || { echo "TASK-$1 카드가 여럿: $card"; return 1; }
  NEEDLE="$2" awk '/^## Implementation Notes/ { f = 1 } f && index($0, ENVIRON["NEEDLE"]) { ok = 1 } END { exit !ok }' "$card" ||
    { echo "TASK-$1 노트에 없음: $2"; return 1; }
}
t_card_notes_bites() {
  local d; d="$(mktemp -d "$TMP/card.XXXX")"
  printf '%s\n' '# 제목' '찾는 말 (노트 위)' '## Implementation Notes' '앞줄' 'a\tb 그대로' > "$d/task-9 - x.md"
  CARD_DIR="$d" card_notes 9 '찾는 말' >/dev/null && { echo "노트 위에 있는 문자열을 통과시켰다"; return 1; }
  CARD_DIR="$d" card_notes 9 '없는 말' >/dev/null && { echo "없는 문자열을 통과시켰다"; return 1; }
  CARD_DIR="$d" card_notes 8 '앞줄' >/dev/null && { echo "없는 카드를 통과시켰다"; return 1; }
  CARD_DIR="$d" card_notes 9 'a\tb 그대로' || { echo "역슬래시가 든 문자열을 못 찾았다"; return 1; }
  CARD_DIR="$d" card_notes 9 '앞줄' || { echo "노트 안 문자열을 못 찾았다"; return 1; }
}
t_card_notes_no_pipe() {  # 카드 노트 찾기는 파이프 없이 card_notes 하나로(옛 t71~t74_card_notes 가 남지 않게)
  local body; body="$(declare -f card_notes)"
  [[ "$body" != *"| grep"* ]] || { echo "card_notes 가 grep 에 파이프한다"; return 1; }
  ! grep -qE '^t7[1-4]_card_notes\(\)' scripts/test/test_layers_test.sh || { echo "옛 t7x_card_notes 가 남았다"; return 1; }
}
check "TASK-81#1 카드 노트 검사는 파이프 없는 card_notes 하나로 찾는다(VM 20번 연속 통과는 카드 노트 DoD #1)" t_card_notes_no_pipe
check "TASK-81#2 card_notes 는 노트에 없는 문자열·노트 위 문자열·없는 카드에서 실패한다(역방향 사본)" t_card_notes_bites
t_no_awk_pipe_grep_q() {  # 카드 노트·README 절을 awk 로 잘라 grep -q 에 파이프하는 꼴이 다시 생기지 않게(TASK-81#3)
  local hits; hits="$(grep -nE "awk '/\^## [^']*'[^|]*\|[[:space:]]*grep[[:space:]]+-[a-zA-Z]*q" scripts/test/*.sh || true)"
  [ -z "$hits" ] || { echo "awk … | grep -q (pipefail 에서 SIGPIPE 로 간헐 실패):"; echo "$hits"; return 1; }
}
check "TASK-81#3 셸 테스트에 'awk 절 자르기 | grep -q' 꼴이 없다" t_no_awk_pipe_grep_q

# TASK-71 DoD: 실행·리뷰 증거가 카드 Implementation Notes 에 남았는지 본다
check "TASK-71#D1 커밋 훅 make test 녹색 기록이 노트에 있다" card_notes 71 "make test(VM) all tests passed"
check "TASK-71#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 71 "독립 리뷰 서브에이전트 지적 반영"

# TASK-72 DoD: 실행·리뷰 증거가 카드 Implementation Notes 에 남았는지 본다
check "TASK-72#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 72 "make test(VM) all tests passed"
check "TASK-72#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 72 "독립 리뷰 서브에이전트 지적 반영"

# ================================================================ TASK-74#1 lib·hooks 모듈마다 단위 테스트
# src/lib·src/hooks 의 모든 모듈(<이름>.ts·.tsx, 생성 타입 api-schema.gen.ts 제외)에 같은 이름의 단위 테스트(<이름>.test.ts·.tsx)가 있다.
# 전체 분기 하한(vitest.config.mts)만으로는 테스트 없는 작은 모듈을 새로 더해도 전체 비율이 하한 위에 머물러 빠진다(TASK-74 리뷰).
unit_guard() {  # <frontend 디렉터리>
  local root="$1" f base missing="" n=0
  for f in "$root"/src/lib/*.ts "$root"/src/lib/*.tsx "$root"/src/hooks/*.ts "$root"/src/hooks/*.tsx; do
    [ -e "$f" ] || continue
    case "$f" in *.test.ts | *.test.tsx | */api-schema.gen.ts) continue ;; esac
    n=$((n + 1))
    base="${f%.*}"
    [ -e "$base.test.ts" ] || [ -e "$base.test.tsx" ] || missing="$missing ${f#"$root"/}"
  done
  [ "$n" -gt 0 ] || { echo "src/lib·src/hooks 에 모듈이 없다"; return 1; }
  [ -z "$missing" ] || { echo "단위 테스트(<이름>.test.ts·.tsx)가 없는 모듈:$missing"; return 1; }
}
t_unit_all() { unit_guard frontend; }
check "TASK-74#1 src/lib·src/hooks 의 모든 모듈(api-schema.gen.ts 제외)에 같은 이름의 단위 테스트가 있다" t_unit_all
t_unit_guard_bites() {
  local d; d="$(mktemp -d "$TMP/unit.XXXX")"
  mkdir -p "$d/src/lib" "$d/src/hooks"
  : >"$d/src/lib/api-schema.gen.ts"; : >"$d/src/lib/a.ts"; : >"$d/src/lib/a.test.ts"; : >"$d/src/hooks/use-b.ts"
  if unit_guard "$d" >/dev/null 2>&1; then echo "테스트 없는 훅 모듈을 놓쳤다"; return 1; fi
  : >"$d/src/hooks/use-b.test.tsx"
  unit_guard "$d" || { echo "고친 사본까지 막았다(생성 타입은 빼야 한다)"; return 1; }
}
check "TASK-74#1 단위 테스트 지킴이는 테스트 없는 새 모듈을 잡고 생성 타입은 뺀다(역방향)" t_unit_guard_bites

# ================================================================ TASK-74#2 자동 접근성(axe)
# 모든 slice 테스트 파일(페이지·컴포넌트 렌더)이 axe 도우미를 부르고, 모든 페이지(page.tsx)가 그런 테스트 파일 하나에서 렌더된다(새 화면에서 빠지지 않게)
a11y_guard() {  # <frontend 디렉터리>
  python3 - "$1" <<'PY'
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
slice_tests = sorted(p for d in ("src/app", "src/components") for p in (root / d).rglob("*.test.tsx"))
bad = []
axe_files = []
for p in slice_tests:
    text = p.read_text(encoding="utf-8")
    if not re.search(r"\bawait expectNoA11yViolations\(", text):
        bad.append(f"{p.relative_to(root)}: axe 단언(await expectNoA11yViolations(...))이 없다")
    else:
        axe_files.append(text)
axe_text = "\n".join(axe_files)
for page in sorted((root / "src/app").rglob("page.tsx")):
    rel = page.parent.relative_to(root / "src/app").as_posix()
    rel = "" if rel == "." else "/" + rel
    src = page.read_text(encoding="utf-8")
    imports = re.findall(r'from "(@/(?:app|components)/[^"]+)"', src)
    imports += [f"@/app{rel}/{m}" for m in re.findall(r'from "\./([^"]+)"', src)]
    imports = [i for i in imports if not i.startswith("@/components/guards")]
    own = f"@/app{rel}/page"
    if not any(f'"{i}"' in axe_text for i in imports + [own]) and not (rel == "" and 'from "./page"' in axe_text):
        bad.append(f"src/app{rel}/page.tsx: 이 페이지의 화면({imports or own})을 렌더하고 axe 를 단언하는 테스트가 없다")
if not slice_tests:
    bad.append("slice 테스트 파일이 없다")
print("\n".join(bad)); sys.exit(1 if bad else 0)
PY
}
t_a11y_all() { a11y_guard frontend; }
check "TASK-74#2 모든 slice 테스트 파일이 axe 단언(expectNoA11yViolations)을 하고, 모든 page.tsx 의 화면이 axe 단언 테스트에서 렌더된다" t_a11y_all
t_a11y_guard_bites() {
  local d; d="$(mktemp -d "$TMP/a11y.XXXX")"
  mkdir -p "$d/src/app/new" "$d/src/components"
  printf 'import { X } from "@/app/new/new-view";\nexport default X;\n' >"$d/src/app/new/page.tsx"
  printf 'it("a", () => { render(<A />); });\n' >"$d/src/components/a.test.tsx"
  if a11y_guard "$d" >/dev/null 2>&1; then echo "axe 단언 없는 slice 테스트·검사 안 된 페이지를 놓쳤다"; return 1; fi
  printf 'import { X } from "@/app/new/new-view";\nit("a", async () => { await expectNoA11yViolations(); });\n' >"$d/src/components/a.test.tsx"
  a11y_guard "$d" || { echo "고친 사본까지 막았다"; return 1; }
}
check "TASK-74#2 axe 지킴이는 단언 없는 slice 테스트와 어떤 axe 테스트도 렌더하지 않는 새 페이지를 잡는다(역방향)" t_a11y_guard_bites
check "TASK-74#2 axe-core 는 devDependencies 에 정확한 버전으로 고정돼 있고 lock 파일에 같은 버전이 있다" \
  sh -c 'python3 -c "
import json,re,sys
p=json.load(open(\"frontend/package.json\"));l=json.load(open(\"frontend/package-lock.json\"))[\"packages\"]
for n in (\"axe-core\",\"@stryker-mutator/core\",\"@stryker-mutator/vitest-runner\"):
    v=p[\"devDependencies\"].get(n,\"\")
    assert re.fullmatch(r\"\d+\.\d+\.\d+\",v), (n,v)
    assert n not in p.get(\"dependencies\",{}), n
    assert l[\"node_modules/\"+n][\"version\"]==v, (n,v)
"'

# ================================================================ TASK-74#3 변이 테스트(Stryker·PIT)
STRYKER=frontend/stryker.config.mjs
MUT_CORE=(src/lib/api.ts src/lib/auth.ts src/lib/errors.ts src/lib/board-query.ts src/lib/uploads.ts src/lib/drafts.ts src/lib/tags.ts)
t_stryker_config() {
  local f
  [ -f "$STRYKER" ] || { echo "$STRYKER 없음"; return 1; }
  grep -qE 'testRunner: "vitest"' "$STRYKER" || { echo "vitest 러너가 아니다"; return 1; }
  grep -qE '^\s+concurrency: [12],' "$STRYKER" || { echo "concurrency 는 1~2(5GB VM)"; return 1; }
  grep -qE '"test:mutation": "stryker run"' frontend/package.json || { echo "package.json scripts.test:mutation 이 stryker run 이 아니다"; return 1; }
  for f in "${MUT_CORE[@]}"; do grep -qF "\"$f\"" "$STRYKER" || { echo "변이 대상에 $f 가 없다"; return 1; }; done
  [ "$(grep -oE '"src/[^"]+\.ts"' "$STRYKER" | sort -u | wc -l | tr -d ' ')" = 7 ] || { echo "변이 대상은 핵심 모듈 7개만"; return 1; }
  grep -qE 'configFile: "vitest\.mutation\.config\.mts"' "$STRYKER" || { echo "변이용 vitest 설정(unit 테스트만)을 써야 한다"; return 1; }
  if ! grep -qF '"src/lib/**/*.test.{ts,tsx}"' frontend/vitest.mutation.config.mts || grep -qE 'src/(app|components)' frontend/vitest.mutation.config.mts; then
    echo "vitest.mutation.config.mts 는 lib 단위 테스트만 돈다(페이지 렌더 테스트를 변이마다 돌리지 않는다)"; return 1
  fi
}
check "TASK-74#3 TASK-96#3 Stryker 설정: vitest 러너, concurrency 1~2, 대상은 핵심 모듈 7개(api·auth·errors·board-query·uploads·drafts·tags), lib 단위 테스트만" \
  t_stryker_config
t_pit_config() {
  grep -qE 'id\("info\.solidsoft\.pitest"\) version "[0-9]+\.[0-9]+\.[0-9]+"' "$GRADLE" || { echo "gradle-pitest-plugin 이 정확한 버전으로 없다"; return 1; }
  if ! grep -qE 'pitestVersion = "[0-9]+\.[0-9]+\.[0-9]+"' "$GRADLE" || ! grep -qE 'junit5PluginVersion = "[0-9]+\.[0-9]+\.[0-9]+"' "$GRADLE"; then
    echo "pitest·junit5 플러그인 버전 고정 없음"; return 1
  fi
  grep -qE 'threads = 2$' "$GRADLE" || { echo "PIT threads 는 2(5GB VM)"; return 1; }
  grep -qE 'excludedGroups = setOf\("slice", "integration"\)' "$GRADLE" || { echo "PIT 는 단위 층 테스트만(slice·integration 태그 제외 — 컨테이너를 변이마다 띄우지 않는다)"; return 1; }
  for t in 'com.example.board.auth.*"' 'com.example.board.security.*"' 'com.example.board.post.PostService' 'com.example.board.attachment.AttachmentService'; do
    grep -qF "\"$t" "$GRADLE" || { echo "PIT 대상에 $t 가 없다"; return 1; }
  done
  grep -qE 'mutationThreshold = [0-9]+$' "$GRADLE" || { echo "PIT mutationThreshold 하한 없음"; return 1; }
}
check "TASK-74#3 PIT 설정: gradle-pitest-plugin·pitest·junit5 플러그인 버전 고정, threads 2, 단위 층만, 대상 auth·security·글 서비스·첨부 서비스, 변이 점수 하한" t_pit_config
# shellcheck disable=SC2031 # DOC 는 역방향 검사의 (…) 하위 셸에서만 바꾼다 — 여기서는 원본을 읽는다
t_mutation_floors() {
  # 변이 점수 하한 = 실측 점수(%)를 정수로 내린 뒤 2점 뺀 값(타임아웃 변이 흔들림 여유). 문서 표 값과 설정 값이 같아야 한다
  python3 - "$DOC" "$GRADLE" "$STRYKER" <<'PY'
import math, re, sys
doc, gradle, stryker = (open(p, encoding="utf-8").read() for p in sys.argv[1:4])
sec = doc.split("## 변이 테스트", 1)[1].split("\n## ", 1)[0] if "## 변이 테스트" in doc else ""
rows = dict((name, (float(m), int(f))) for name, m, f in re.findall(r"^\| (PIT|Stryker) \|[^\n]*?\| ([\d.]+)% [^|\n]*\| \*\*(\d+)\*\* \|", sec, flags=re.M))
bad = []
for tool in ("PIT", "Stryker"):
    if tool not in rows:
        bad.append(f"문서 '## 변이 테스트' 표에 {tool} 행(실측 %·**하한**)이 없다"); continue
    measured, floor = rows[tool]
    if floor != math.floor(measured) - 2:
        bad.append(f"{tool}: 하한 {floor} ≠ 내림(실측 {measured}) - 2")
cfg = {"PIT": re.search(r"mutationThreshold = (\d+)$", gradle, re.M), "Stryker": re.search(r"break: (\d+)", stryker)}
for tool, m in cfg.items():
    if not m: bad.append(f"{tool} 설정에 하한이 없다")
    elif tool in rows and int(m.group(1)) != rows[tool][1]: bad.append(f"{tool}: 설정 하한 {m.group(1)} ≠ 문서 {rows[tool][1]}")
print("\n".join(bad)); sys.exit(1 if bad else 0)
PY
}
check "TASK-74#3 변이 점수 하한은 실측을 내린 뒤 2점 여유를 둔 값이고, 문서 표와 build.gradle.kts(mutationThreshold)·stryker.config.mjs(thresholds.break)가 같다" t_mutation_floors
check "TASK-74#3 변이 보고서(frontend/reports·.stryker-tmp)는 소스 헤더 대상이 아니고 git 이 무시한다" \
  sh -c 'grep -qF "\"frontend/reports/**\"" .source-header.json && grep -qF "\"**/.stryker-tmp/**\"" .source-header.json && git check-ignore -q frontend/reports/mutation/mutation.html && git check-ignore -q frontend/.stryker-tmp/x'
check "TASK-74#3 README 테스트 절이 make test-mutation 을 안내한다" grep -qF 'make test-mutation' README.md

# TASK-73 DoD: 변이 출력·실행·리뷰 증거가 카드 Implementation Notes 에 남았는지 본다
check "TASK-73#D1 필드 변경 변이 출력이 노트에 있다" card_notes 73 "### DoD #1 필드 변이 출력"
check "TASK-73#D2 make test(VM) 녹색 기록이 노트에 있다" card_notes 73 "make test(VM) all tests passed"
check "TASK-73#D3 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 73 "독립 리뷰 서브에이전트 지적 반영"

# TASK-74 DoD: 변이 점수·axe 결과·실행·리뷰 증거가 카드 Implementation Notes 에 남았는지 본다
check "TASK-74#D1 변이 점수·axe 결과 출력이 노트에 있다" card_notes 74 "### DoD #1 변이 점수·axe 결과"
check "TASK-74#D2 make test(VM) 녹색 기록이 노트에 있다" card_notes 74 "make test(VM) all tests passed"
check "TASK-74#D3 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 74 "독립 리뷰 서브에이전트 지적 반영"

# TASK-81 DoD: SIGPIPE 재현·20번 실행·make test 기록이 카드 Implementation Notes 에 남았는지 본다
check "TASK-81#D1 SIGPIPE 재현·20번 연속 실행 기록이 노트에 있다" card_notes 81 "### DoD #1 SIGPIPE 재현·20번 실행 기록"
check "TASK-81#D2 make test(VM) 녹색 기록이 노트에 있다" card_notes 81 "make test(VM) all tests passed"

# TASK-79 DoD(검사는 repo_test.sh, 카드 노트 검사 도우미가 여기 있어 여기 둔다)
check "TASK-79#D1 고치기 전 실패 재현 출력이 노트에 있다" card_notes 79 "### DoD #1 고치기 전 실패 재현"
check "TASK-79#D2 make test(VM) 녹색 기록이 노트에 있다" card_notes 79 "make test(VM) all tests passed"

# TASK-80 AC #2·DoD(VM 이름 되돌린 뒤 임시 env 없이 접속한 실측은 노트로만 남는다)
check "TASK-80#2 임시 env 없이 make vm-status 가 접속한 출력이 노트에 있다" card_notes 80 "### AC #2 임시 env 없이 make vm-status"
check "TASK-80#D1 make vm-status·make test(VM) 녹색 기록이 노트에 있다" card_notes 80 "make test(VM) all tests passed"
check "TASK-80#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 80 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-84#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 84 "make test(VM) all tests passed"
check "TASK-84#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 84 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-88#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 88 "make test(VM) all tests passed"
check "TASK-88#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 88 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-85#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 85 "make test(VM) all tests passed"
check "TASK-85#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 85 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-89#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 89 "make test(VM) all tests passed"
check "TASK-89#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 89 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-86#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 86 "make test(VM) all tests passed"
check "TASK-86#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 86 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-90#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 90 "make test(VM) all tests passed"
check "TASK-90#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 90 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-87#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 87 "make test(VM) all tests passed"
check "TASK-87#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 87 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-91#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 91 "make test(VM) all tests passed"
check "TASK-91#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 91 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-92#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 92 "make test(VM) all tests passed"
check "TASK-92#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 92 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-93#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 93 "make test(VM) all tests passed"
check "TASK-93#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 93 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-94#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 94 "make test(VM) all tests passed"
check "TASK-94#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 94 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-95#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 95 "make test(VM) all tests passed"
check "TASK-95#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 95 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-96#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 96 "make test(VM) all tests passed"
check "TASK-96#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 96 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-97#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 97 "make test(VM) all tests passed"
check "TASK-97#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 97 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-98#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 98 "make test(VM) all tests passed"
check "TASK-98#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 98 "독립 리뷰 서브에이전트 지적 반영"
check "TASK-99#D1 make test(VM) 녹색 기록이 노트에 있다" card_notes 99 "make test(VM) all tests passed"
check "TASK-99#D2 독립 리뷰 지적 반영 기록이 노트에 있다" card_notes 99 "독립 리뷰 서브에이전트 지적 반영"

echo "test-layers: $passes passed, $failures failed"
[ "$failures" -eq 0 ]
