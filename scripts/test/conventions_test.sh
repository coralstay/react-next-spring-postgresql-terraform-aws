#!/usr/bin/env bash
# ---
# title: conventions_test
# description: 관례 문서(docs/conventions.md) 형식 검사 — 영역 절·기술 소절이 빌드·설정 파일에서 뽑은 기술 목록과 맞는지, 규칙 행마다 출처 링크·등급·확인 날짜와 버전·검사 방법이 있는지, 저장소 결정과 부딪히는 관례가 실제 있는 문서를 가리키는지를 본다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# task: TASK-84, TASK-88, TASK-85, TASK-89, TASK-86, TASK-90, TASK-87, TASK-91, TASK-94, TASK-95, TASK-96
# created_date: '2026-12-26'
# updated_date: '2027-01-01'
# ---
# [왜] 리팩토링 기준인 관례 문서가 출처 없는 취향으로 흐르지 않게, 규칙마다 출처·등급·확인 판·검사 방법이 있는지 기계로 지킨다(TASK-84,
#   관례의 뜻·갈래·출처 등급은 backlog doc-5). 다룰 기술 목록은 사람이 적지 않고 저장소에서 뽑아 빠진 기술을 잡는다.
# [동작] 입력: docs/conventions.md(CONV_DOC 로 바꿀 수 있다) → 영역별 기술 목록을 git ls-files 로 뽑고 → 파이썬 검사기가 영역 절·기술 소절·
#   규칙 표 칸·부딪히는 관례 근거 링크를 본다 → 진짜 문서를 한 군데씩 망가뜨린 사본으로 검사기가 정말 잡는지 뒤집어 본다 → ok/FAIL 과 합계.
# [확인] 이 파일 자체가 검사다. scripts/test.sh 가 make test 에서 부른다(TASK-84#1).
# [한계] 형식만 본다 — 규칙 내용·출처, 검사 칸의 'ESLint <규칙>' 이 실제로 켜진 규칙인지, 격차 수가 맞는지는 독립 리뷰(TASK-84~90·87 DoD)의 몫. 지금은 셸·Make·백엔드·프론트·인프라 영역이 있다.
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
      local coord
      {
        [ -n "$(git ls-files 'backend/*.java')" ] && echo "Java"
        [ -n "$(git ls-files 'backend/*.gradle.kts')" ] && echo "Gradle Kotlin DSL"
        while IFS= read -r coord; do be_classify "$coord"; done < <(be_decls backend/build.gradle.kts)
      } | grep -v '^제외 ' | awk '!seen[$0]++'
      ;;
    프론트)
      local pkg
      {
        [ -n "$(git ls-files 'frontend/*.ts' 'frontend/*.tsx')" ] && echo "TypeScript"
        while IFS= read -r pkg; do fe_classify "$pkg"; done < <(fe_decls frontend/package.json)
      } | grep -v '^제외 ' | awk '!seen[$0]++'
      ;;
    인프라)
      local f
      while IFS= read -r f; do infra_classify "$f"; done < <(infra_files) | grep -v '^제외 ' | awk '!seen[$0]++'
      ;;
    *) echo "알 수 없는 영역: $1" >&2; return 2 ;;
  esac
}

# 빌드 스크립트의 플러그인·의존성 선언 줄(주석 아닌 줄)에서 좌표만 뽑는다. 출력: plugin:<id> 또는 <group>:<artifact>.  # ---- 2
be_decls() {
  sed -nE \
    -e 's/^[[:space:]]*id\("([^"]+)"\).*/plugin:\1/p' \
    -e 's/^[[:space:]]*(java|jacoco)[[:space:]]*$/plugin:\1/p' \
    -e 's/^[[:space:]]*(implementation|runtimeOnly|compileOnly|testImplementation|testRuntimeOnly)\((platform\()?"([^":]+:[^":]+).*/\3/p' \
    "$1"
}

# 좌표 하나를 관례 문서의 기술 소절 이름으로 옮긴다. 소절 없이 두는 것은 '제외 <이유>', 모르는 것은 '미분류 <좌표>'(검사가 실패한다).
be_classify() {
  case "$1" in
    plugin:java) echo "Java" ;;
    plugin:org.springframework.boot | plugin:io.spring.dependency-management) echo "Spring Boot" ;;
    org.springframework.boot:spring-boot-starter-data-jpa*) echo "Spring Data JPA" ;;
    org.springframework.boot:spring-boot-starter-flyway* | org.flywaydb:*) echo "Flyway" ;;
    org.springframework.boot:spring-boot-starter-security*) echo "Spring Security" ;;
    org.springframework.boot:spring-boot-starter-validation*) echo "Bean Validation" ;;
    org.springframework.boot:spring-boot-testcontainers | org.testcontainers:*) echo "Testcontainers" ;;
    org.springframework.boot:spring-boot-starter-*) echo "Spring Boot" ;;
    org.junit.platform:* | org.junit.jupiter:*) echo "JUnit" ;;
    plugin:jacoco | plugin:org.sonarqube | plugin:info.solidsoft.pitest) echo "제외 품질 도구" ;;
    com.googlecode.libphonenumber:* | software.amazon.awssdk:* | net.javacrumbs.shedlock:* | org.postgresql:* | io.swagger.core.v3:* | org.wiremock:* | org.springdoc:* | com.networknt:*) echo "제외 라이브러리" ;;
    *) echo "미분류 $1" ;;
  esac
}
# package.json 의 dependencies·devDependencies 이름을 한 줄에 하나씩(TASK-86). 인자: package.json 경로.
fe_decls() {
  python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); [print(n) for k in ("dependencies", "devDependencies") for n in d.get(k, {})]' "$1"
}
# 인프라 설정 파일 후보(추적 파일): Terraform·HCL·tfvars, YAML(backlog/ 빼고), 컨테이너 빌드 파일(TASK-87). 한 줄에 경로 하나.
infra_files() {
  git ls-files '*.tf' '*.hcl' '*.tfvars' '*.yml' '*.yaml' | grep -v '^backlog/'
  git ls-files | grep -E '(^|/)(Dockerfile|Containerfile)[^/]*$'
}
# 경로를 인프라 소절 이름이나 '제외 …' 로 옮긴다. 모르는 YAML 은 '미분류'(t87_all_classified 가 실패한다).
infra_classify() {
  local base="${1##*/}"
  case "$1" in
    *.tf | *.tftest.hcl | *.terraform.lock.hcl | infra/*.hcl | *.tfvars) echo "Terraform" ;;
    deploy/k8s/*.yaml | deploy/k8s/*.yml) echo "Kubernetes" ;;
    .github/workflows/*.yml | .github/workflows/*.yaml) echo "GitHub Actions" ;;
    infracost*.yml) echo "제외 비용 도구" ;;
    *)
      case "$base" in # Compose·컨테이너 빌드 파일은 디렉터리 이름이 아니라 파일 이름으로 본다
        compose.y*ml | compose.*.y*ml | docker-compose.y*ml | docker-compose.*.y*ml) echo "Compose" ;;
        Dockerfile* | Containerfile*) echo "Dockerfile" ;;
        *) echo "미분류 $1" ;;
      esac
      ;;
  esac
}
# 패키지 이름을 프론트 소절 이름이나 '제외 …' 로 옮긴다. 모르는 이름은 '미분류'(t86_all_classified 가 실패한다).
fe_classify() {
  case "$1" in
    next) echo "Next.js" ;;
    react | react-dom | @types/react | @types/react-dom | @vitejs/plugin-react) echo "React" ;;
    typescript | @types/node) echo "TypeScript" ;;
    tailwindcss | @tailwindcss/* | tw-animate-css) echo "Tailwind CSS" ;;
    eslint | eslint-config-next) echo "ESLint" ;;
    vitest | jsdom) echo "Vitest" ;;
    @testing-library/*) echo "Testing Library" ;;
    @playwright/test) echo "Playwright" ;;
    @stryker-mutator/* | @vitest/coverage-*) echo "제외 품질 도구" ;;
    @tanstack/react-query) echo "TanStack Query" ;;
    @base-ui/react | class-variance-authority | cn | lucide-react | shadcn | msw | ajv | ajv-formats | axe-core | openapi-typescript) echo "제외 라이브러리" ;;
    *) echo "미분류 $1" ;;
  esac
}

# 문서 검사기. 인자: 문서 경로, 영역 이름, 기술 이름들. 실패하면 이유를 모두 찍고 1.  # ---- 3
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
           "https://docs.spring.io/spring-data/jpa/reference/", "https://docs.spring.io/spring-security/reference/",
           "https://jakarta.ee/specifications/bean-validation/", "https://docs.gradle.org/",
           "https://documentation.red-gate.com/flyway/", "https://docs.junit.org/", "https://java.testcontainers.org/",
           "https://nextjs.org/docs/", "https://react.dev/", "https://www.typescriptlang.org/", "https://tailwindcss.com/docs/",
           "https://eslint.org/docs/", "https://vitest.dev/", "https://testing-library.com/docs/", "https://playwright.dev/docs/",
           "https://tanstack.com/query/",
           "https://developer.hashicorp.com/terraform/", "https://kubernetes.io/docs/", "https://docs.docker.com/", "https://docs.github.com/en/actions/"],
    "준공식": ["https://google.github.io/styleguide/", "https://github.com/koalaman/shellcheck/wiki/"],
}
# 기술마다 출처로 쓸 수 있는 주소 앞부분(등급 검사와 따로 본다 — Java 규칙에 셸 가이드를 달면 잡는다). 목록에 없는 기술은 등급 검사만 한다.
BOOT, SF = "https://docs.spring.io/spring-boot/", "https://docs.spring.io/spring-framework/reference/"
TECH_SOURCES = {
    "Bash": ["https://www.gnu.org/software/bash/manual/", "https://google.github.io/styleguide/shellguide.html",
             "https://github.com/koalaman/shellcheck/wiki/"],
    "Makefile": ["https://www.gnu.org/software/make/manual/"],
    "Java": ["https://docs.oracle.com/javase/specs/jls/", "https://docs.oracle.com/en/java/javase/",
             "https://google.github.io/styleguide/javaguide.html"],
    "Spring Boot": [BOOT, SF],
    "Spring Data JPA": ["https://docs.spring.io/spring-data/jpa/reference/"],
    "Spring Security": ["https://docs.spring.io/spring-security/reference/"],
    "Bean Validation": [BOOT, SF, "https://jakarta.ee/specifications/bean-validation/"],
    "Gradle Kotlin DSL": ["https://docs.gradle.org/"],
    "Flyway": ["https://documentation.red-gate.com/flyway/"],
    "JUnit": ["https://docs.junit.org/"],
    "Testcontainers": ["https://java.testcontainers.org/", BOOT],
    "Next.js": ["https://nextjs.org/docs/"],
    "React": ["https://react.dev/"],
    "TypeScript": ["https://www.typescriptlang.org/"],
    "Tailwind CSS": ["https://tailwindcss.com/docs/"],
    "ESLint": ["https://eslint.org/docs/"],
    "Vitest": ["https://vitest.dev/"],
    "Testing Library": ["https://testing-library.com/docs/"],
    "Playwright": ["https://playwright.dev/docs/"],
    "TanStack Query": ["https://tanstack.com/query/"],
    "Terraform": ["https://developer.hashicorp.com/terraform/"],
    "Kubernetes": ["https://kubernetes.io/docs/"],
    "Compose": ["https://docs.docker.com/compose/", "https://docs.docker.com/reference/compose-file/"],
    "Dockerfile": ["https://docs.docker.com/build/", "https://docs.docker.com/reference/dockerfile/"],
    "GitHub Actions": ["https://docs.github.com/en/actions/"],
}
# 검사 칸은 이 중 하나로 시작한다: 사람 판단, 저장소에 없는 도구 제안, 아는 도구, 백틱으로 감싼 명령
CHECK_STARTS = ("사람 판단", "(제안) ", "shellcheck", "source-header lint", "grep", "ESLint ", "terraform ", "kubeconform", "actionlint", "`")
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
        for t in links:
            if tech in TECH_SOURCES and not t.startswith(tuple(TECH_SOURCES[tech])):
                errors.append(f"{tech} {rid}: 출처 {t} 는 기술 '{tech}' 의 허용 주소가 아니다")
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
        m = re.match(r"([A-Z][A-Z0-9]*-\d+)\b", r[0]) if r else None  # K8-1 처럼 숫자가 든 머리글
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

# 격차 문서 검사기. 인자: 관례 문서, 격차 문서, 영역 이름. 경로 칸은 저장소 루트(현재 디렉터리) 기준. 실패하면 이유를 모두 찍고 1.  # ---- 4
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
    rule_ids += [cells(l)[0] for l in body.splitlines() if re.match(r"\| [A-Z][A-Z0-9]*-\d+ \|", l)]  # K8-1 처럼 숫자가 든 머리글도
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
# 영역마다 단위 ID 머리글과 지킬 테스트로 받는 경로가 다르다(셸 절 단위가 B1 이나 Java 테스트를 적으면 실패)
SH_TEST = (r"scripts/test/[a-z0-9_]+_test\.sh", "scripts/test/*_test.sh")
JAVA_TEST = (r"backend/src/test/java/[A-Za-z0-9_/]+Test\.java", "backend/src/test/java/**/*Test.java")
FE_TEST = (r"frontend/(?!.*\.\.)(src/[A-Za-z0-9_/.-]+\.test\.tsx?|e2e/[a-z0-9_-]+\.spec\.ts)", "frontend/src/**/*.test.ts(x)·frontend/e2e/*.spec.ts")
TF_TEST = (r"infra/(?!.*\.\.)[a-z0-9_/]+/tests/[a-z0-9_]+\.tftest\.hcl", "infra/**/tests/*.tftest.hcl")
AREA_UNITS = {"셸·Make": ("S", [SH_TEST]), "백엔드": ("B", [SH_TEST, JAVA_TEST]), "프론트": ("F", [SH_TEST, FE_TEST]),
              "인프라": ("I", [SH_TEST, TF_TEST])}
if area not in AREA_UNITS:
    print(f"영역 '{area}' 의 단위 머리글·테스트 경로가 정해지지 않았다(AREA_UNITS)"); sys.exit(1)
prefix, test_kinds = AREA_UNITS[area]
test_re = "|".join(k[0] for k in test_kinds)
test_desc = " 나 ".join(k[1] for k in test_kinds)
uids = [r[0] for r in urows]
for r in urows:
    uid, _, rules, files, tests, risk, prio = r
    if not re.fullmatch(rf"{prefix}\d+(-\d+)?", uid):
        errors.append(f"단위 '{uid}': ID 는 {prefix}<n> 이나 {prefix}<n>-<k> 여야 한다(이 영역의 머리글 {prefix})")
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
        if not re.fullmatch(test_re, p):
            errors.append(f"단위 {uid}: 지킬 테스트는 {test_desc} 여야 한다: {p}")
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

# 사본 자리($TMP/docs/bad.md) 둘레에 저장소를 심볼릭 링크로 깐다 — 사본의 상대 링크(../backlog/…, frontend.md, ../scripts/…)가 진짜처럼 풀린다.
bad_copy_dir() {
  [ -d "$TMP/docs" ] && return 0
  mkdir -p "$TMP/docs"
  local e
  for e in "$ROOT"/* "$ROOT"/.[!.]*; do [ -e "$e" ] && [ "$(basename "$e")" != docs ] && ln -s "$e" "$TMP/"; done
  for e in "$ROOT"/docs/*; do ln -s "$e" "$TMP/docs/"; done
}
# 대조군: 손대지 않은 사본은 통과해야 한다(사본 자리 때문에 생기는 오류가 없다). 인자: 영역 이름, 기술 이름들.
copy_passes() {
  bad_copy_dir
  cp "$DOC" "$TMP/docs/bad.md"
  conv_lint "$TMP/docs/bad.md" "$@"
}
# 망가진 표본 문서로 검사기가 정말 잡는지 본다. 인자: 파이썬 정규식, 바꿀 글, 기대 오류 조각(첫 일치 하나만 바꾼다).  # ---- 5
t84_bites() {
  local pat="$1" repl="$2" want="$3" out
  bad_copy_dir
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

# 망가진 격차 문서 사본으로 검사기가 정말 잡는지 본다. 인자: 파이썬 정규식, 바꿀 글, 기대 오류 조각.  # ---- 6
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
BE_WANT=("Bean Validation" "Flyway" "Gradle Kotlin DSL" "JUnit" "Java" "Spring Boot" "Spring Data JPA" "Spring Security" "Testcontainers")
t85_tech_list() {
  local got want
  got="$(printf '%s\n' "${BE_TECHS[@]}" | LC_ALL=C sort)"; want="$(printf '%s\n' "${BE_WANT[@]}" | LC_ALL=C sort)"
  [ "$got" = "$want" ] || { echo "백엔드 기술 목록이 기대와 다르다:"; diff <(echo "$want") <(echo "$got"); return 1; }
}
# 선언 줄을 하나도 빠뜨리지 않는다: 미분류 좌표가 있으면 실패(새 의존성을 더하면 소절이나 제외 이유를 정해야 한다).
t85_all_classified() {
  local coord out n=0
  while IFS= read -r coord; do
    n=$((n + 1)); out="$(be_classify "$coord")"
    [[ "$out" != 미분류* ]] || { echo "$out — be_classify 에 소절이나 제외를 정한다"; return 1; }
  done < <(be_decls backend/build.gradle.kts)
  [ "$n" -ge 30 ] || { echo "선언 줄이 $n 개뿐이다(뽑는 식이 빗나갔다)"; return 1; }
}
t85_classify_bites() {
  local f="$TMP/build.gradle.kts" got
  printf '%s\n' 'plugins {' '	id("org.springframework.boot") version "4.1.1"' '}' \
    '	// implementation("org.flywaydb:flyway-core")' '	implementation("com.example:new-lib:1.0")' >"$f"
  got="$(be_decls "$f" | while IFS= read -r c; do be_classify "$c"; done)"
  [ "$got" = "$(printf 'Spring Boot\n미분류 com.example:new-lib')" ] || { echo "주석 줄을 뽑았거나 모르는 좌표를 넘겼다: $got"; return 1; }
}
t85_doc_ok() { conv_lint "$DOC" "$BE_AREA" "${BE_TECHS[@]}"; }
# 백엔드 절을 망가뜨린 사본으로 검사기가 잡는지 본다. t84_bites 가 읽는 AREA·TECHS 를 이 함수 안에서만 백엔드로 바꾼다.  # ---- 7
t85_bites() {
  local AREA="$BE_AREA"
  local -a TECHS=("${BE_TECHS[@]}")
  t84_bites "$@"
}

FE_AREA="프론트"
mapfile -t FE_TECHS < <(area_techs "$FE_AREA")
FE_WANT=("ESLint" "Next.js" "Playwright" "React" "Tailwind CSS" "TanStack Query" "Testing Library" "TypeScript" "Vitest")
t86_tech_list() {
  local got want
  got="$(printf '%s\n' "${FE_TECHS[@]}" | LC_ALL=C sort)"; want="$(printf '%s\n' "${FE_WANT[@]}" | LC_ALL=C sort)"
  [ "$got" = "$want" ] || { echo "프론트 기술 목록이 기대와 다르다:"; diff <(echo "$want") <(echo "$got"); return 1; }
}
t86_all_classified() {
  local pkg out n=0
  while IFS= read -r pkg; do
    n=$((n + 1)); out="$(fe_classify "$pkg")"
    [[ "$out" != 미분류* ]] || { echo "$out — fe_classify 에 소절이나 제외를 정한다"; return 1; }
  done < <(fe_decls frontend/package.json)
  [ "$n" -ge 30 ] || { echo "패키지가 $n 개뿐이다(뽑는 식이 빗나갔다)"; return 1; }
}
t86_classify_bites() {
  local f="$TMP/package.json" got
  printf '%s\n' '{"name": "x", "scripts": {"next": "next dev"}, "dependencies": {"next": "16.4.3", "left-pad": "1.0.0"}, "devDependencies": {"vitest": "^5"}}' >"$f"
  got="$(fe_decls "$f" | while IFS= read -r c; do fe_classify "$c"; done)"
  [ "$got" = "$(printf 'Next.js\n미분류 left-pad\nVitest')" ] || { echo "scripts 를 뽑았거나 모르는 패키지를 넘겼다: $got"; return 1; }
}
t86_doc_ok() { conv_lint "$DOC" "$FE_AREA" "${FE_TECHS[@]}"; }
copy_passes_all() {
  copy_passes "$AREA" "${TECHS[@]}" && copy_passes "$BE_AREA" "${BE_TECHS[@]}" && copy_passes "$FE_AREA" "${FE_TECHS[@]}" &&
    copy_passes "$IN_AREA" "${IN_TECHS[@]}"
}
# 프론트 절을 망가뜨린 사본으로 본다 — t85_bites 와 같은 방식(동적 범위로 AREA·TECHS 를 바꾼다).
t86_bites() {
  local AREA="$FE_AREA"
  local -a TECHS=("${FE_TECHS[@]}")
  t84_bites "$@"
}

# 추적 파일 목록(표준 입력)에 도구 설정 파일이 없으면 0. 인자: 이름 패턴(기본은 셸 도구).
no_tool_config() {
  local pat="${1:-$SHELL_TOOL_CONFIGS}" hits
  hits="$(grep -E "$pat")"
  [ -z "$hits" ] || { echo "도구 설정 파일이 추적돼 있다: $hits"; return 1; }
}
t88_no_tool_config() { no_tool_config < <(git ls-files); }
t88_no_tool_config_bites() {
  if printf 'scripts/a.sh\n.shellcheckrc\n' | no_tool_config >/dev/null; then
    echo ".shellcheckrc 를 통과시켰다"; return 1
  fi
  printf 'scripts/a.sh\ndocs/editorconfig.md\n' | no_tool_config
}

# 백엔드 품질 도구(제안만 했다 — TASK-89#3)의 설정 파일 이름과 Gradle 플러그인
BE_TOOL_CONFIGS='(^|/)(checkstyle[^/]*\.xml|google_checks\.xml|sun_checks\.xml|[^/]*ruleset[^/]*\.xml|suppressions[^/]*\.xml|pmd[^/]*\.xml|spotbugs[^/]*\.xml|\.?errorprone[^/]*|([^/]+\.)?init\.gradle(\.kts)?)$|^backend/config/'
t89_gap_ok() { gap_lint "$DOC" "$GAP_DOC" "$BE_AREA"; }
# 격차 문서의 백엔드 절을 망가뜨린 사본으로 본다. t88_bites 가 읽는 AREA 를 이 함수 안에서만 백엔드로 바꾼다(t85_bites 와 같은 방식).
t89_bites() {
  local AREA="$BE_AREA"
  t88_bites "$@"
}
t89_no_tool_config() { no_tool_config "$BE_TOOL_CONFIGS" < <(git ls-files); }
t89_no_tool_config_bites() {
  if printf 'backend/build.gradle.kts\nbackend/config/checkstyle/checkstyle.xml\n' | no_tool_config "$BE_TOOL_CONFIGS" >/dev/null; then
    echo "checkstyle.xml 을 통과시켰다"; return 1
  fi
  local f
  for f in google_checks.xml backend/pmd-ruleset.xml quality.init.gradle.kts; do
    if printf 'backend/build.gradle.kts\n%s\n' "$f" | no_tool_config "$BE_TOOL_CONFIGS" >/dev/null; then echo "$f 를 통과시켰다"; return 1; fi
  done
  printf 'backend/build.gradle.kts\ndocs/checkstyle-notes.md\n' | no_tool_config "$BE_TOOL_CONFIGS"
}
# 빌드 파일에 품질 도구 플러그인(Checkstyle·PMD·SpotBugs·Error Prone·Spotless)이 없으면 0. 인자: 빌드 파일.  # ---- 8
no_quality_plugin() {
  local hits
  # 주석 줄(// …)은 뺀다. 코어 플러그인은 맨 이름·`이름`·id("이름") 꼴, 뒤에 줄 끝 주석이나 설정 블록({)이 와도 잡는다
  # shellcheck disable=SC2016 # 백틱은 Kotlin 백틱 이름 글자다 — 펼치지 않는다
  hits="$(grep -nE '^[[:space:]]*(`?(checkstyle|pmd)`?|id\("(checkstyle|pmd)"\))[[:space:]]*(//.*|\{.*)?$|id\("(com\.github\.spotbugs|net\.ltgt\.errorprone|com\.diffplug\.spotless)"\)|error_prone_core|errorprone\(' "$1" | grep -vE '^[0-9]+:[[:space:]]*//')"
  [ -z "$hits" ] || { echo "품질 도구 플러그인이 빌드 파일에 있다: $hits"; return 1; }
}
t89_no_quality_plugin() { no_quality_plugin backend/build.gradle.kts; }
t89_no_quality_plugin_bites() {
  local f="$TMP/plugins.gradle.kts"
  printf '%s\n' 'plugins {' '	java' '	checkstyle' '}' >"$f"
  if no_quality_plugin "$f" >/dev/null; then echo "checkstyle 플러그인을 통과시켰다"; return 1; fi
  printf '%s\n' 'plugins {' '	id("net.ltgt.errorprone") version "4.0.0"' '}' >"$f"
  if no_quality_plugin "$f" >/dev/null; then echo "errorprone 플러그인을 통과시켰다"; return 1; fi
  local line
  # shellcheck disable=SC2016 # 백틱은 Kotlin 백틱 이름 글자다 — 펼치지 않는다
  for line in '	id("checkstyle")' '	checkstyle  // 품질' '	`checkstyle`' 'checkstyle {' '	errorprone("com.google.errorprone:error_prone_core:2.36.0")'; do
    printf '%s\n' 'plugins {' '	java' "$line" '}' >"$f"
    if no_quality_plugin "$f" >/dev/null; then echo "통과시켰다: $line"; return 1; fi
  done
  printf '%s\n' 'plugins {' '	java' '	// checkstyle 은 TASK-89 제안만' '	// errorprone("…:error_prone_core") 도 제안만' '}' >"$f"
  no_quality_plugin "$f"
}
IN_AREA="인프라"
mapfile -t IN_TECHS < <(area_techs "$IN_AREA")
IN_WANT=("Compose" "Dockerfile" "GitHub Actions" "Kubernetes" "Terraform")
t87_tech_list() {
  local got want
  got="$(printf '%s\n' "${IN_TECHS[@]}" | LC_ALL=C sort)"; want="$(printf '%s\n' "${IN_WANT[@]}" | LC_ALL=C sort)"
  [ "$got" = "$want" ] || { echo "인프라 기술 목록이 기대와 다르다:"; diff <(echo "$want") <(echo "$got"); return 1; }
}
t87_all_classified() {
  local f out n=0
  while IFS= read -r f; do
    n=$((n + 1)); out="$(infra_classify "$f")"
    [[ "$out" != 미분류* ]] || { echo "$out — infra_classify 에 소절이나 제외를 정한다"; return 1; }
  done < <(infra_files)
  [ "$n" -ge 60 ] || { echo "인프라 파일이 $n 개뿐이다(뽑는 식이 빗나갔다)"; return 1; }
}
t87_classify_bites() {
  local got
  got="$(printf '%s\n' infra/main/x.tf infra/main/tests/a.tftest.hcl deploy/k8s/base/a.yaml deploy/k8s/x/compose.yaml .github/workflows/ci.yml \
    deploy/x/compose.yaml frontend/e2e/docker-compose.e2e.yml backend/Dockerfile deploy/sonar/scanner/Containerfile infracost.yml \
    config/app.yml deploy/compose/app.yml x/decompose.yaml | while IFS= read -r f; do infra_classify "$f"; done)"
  [ "$got" = "$(printf 'Terraform\nTerraform\nKubernetes\nKubernetes\nGitHub Actions\nCompose\nCompose\nDockerfile\nDockerfile\n제외 비용 도구\n미분류 config/app.yml\n미분류 deploy/compose/app.yml\n미분류 x/decompose.yaml')" ] ||
    { echo "분류가 틀렸다: $got"; return 1; }
}
t87_doc_ok() { conv_lint "$DOC" "$IN_AREA" "${IN_TECHS[@]}"; }
# 인프라 절을 망가뜨린 사본으로 본다 — t85_bites 와 같은 방식.
t87_bites() {
  local AREA="$IN_AREA"
  local -a TECHS=("${IN_TECHS[@]}")
  t84_bites "$@"
}

FE_TOOL_CONFIGS='(^|/)(\.prettierrc[^/]*|prettier\.config\.[cm]?[jt]s|\.prettierignore|\.eslintrc[^/]*)$'
t90_gap_ok() { gap_lint "$DOC" "$GAP_DOC" "$FE_AREA"; }
# 격차 문서의 프론트 절을 망가뜨린 사본으로 본다(t89_bites 와 같은 방식).
t90_bites() {
  local AREA="$FE_AREA"
  t88_bites "$@"
}
t90_no_tool_config() { no_tool_config "$FE_TOOL_CONFIGS" < <(git ls-files); }
t90_no_tool_config_bites() {
  local f
  for f in frontend/.prettierrc frontend/.prettierrc.json frontend/prettier.config.mjs frontend/.eslintrc.json; do
    if printf 'frontend/package.json\n%s\n' "$f" | no_tool_config "$FE_TOOL_CONFIGS" >/dev/null; then echo "$f 를 통과시켰다"; return 1; fi
  done
  printf 'frontend/eslint.config.mjs\ndocs/prettier-notes.md\n' | no_tool_config "$FE_TOOL_CONFIGS"
}
# package.json 에 제안만 한 프론트 도구 패키지가 없으면 0. 인자: package.json 경로.  # ---- 9
no_fe_tool_dep() {
  local hits
  hits="$(fe_decls "$1" | grep -xE 'prettier|prettier-plugin-tailwindcss|@tanstack/eslint-plugin-query|eslint-plugin-testing-library')"
  [ -z "$hits" ] || { echo "제안만 한 도구 패키지가 package.json 에 있다: $hits"; return 1; }
  # Prettier·옛 ESLint 는 package.json 의 최상위 키도 설정으로 읽는다
  hits="$(python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); [print(k) for k in ("prettier", "eslintConfig") if k in d]' "$1")"
  [ -z "$hits" ] || { echo "도구 설정 키가 package.json 에 있다: $hits"; return 1; }
}
t90_no_fe_tool_dep() { no_fe_tool_dep frontend/package.json; }

# 인프라 품질 도구(제안만 했다 — TASK-91#3)의 설정 파일 이름
IN_TOOL_CONFIGS='(^|/)(\.tflint\.hcl|\.hadolint\.ya?ml|hadolint\.ya?ml|\.?zizmor\.ya?ml)$'
t91_gap_ok() { gap_lint "$DOC" "$GAP_DOC" "$IN_AREA"; }
# 격차 문서의 인프라 절을 망가뜨린 사본으로 본다(t90_bites 와 같은 방식).
t91_bites() {
  local AREA="$IN_AREA"
  t88_bites "$@"
}
# 부딪히는 관례 표의 첫 칸이 K8-8 처럼 숫자가 든 머리글이어도 받는지(TASK-91 전에는 [A-Z]+ 라 거절했다) — 손댄 사본이 통과해야 한다
t91_conflict_k8_ok() {
  bad_copy_dir
  python3 -c 'import re, sys; t = sys.stdin.read(); n = re.sub(r"^\| GA-2 남의 액션은", "| K8-8 이미지 태그는", t, count=1, flags=re.M); sys.exit(1) if n == t else sys.stdout.write(n)' <"$DOC" >"$TMP/docs/bad.md" ||
    { echo "표본(GA-2 부딪힘 행)이 없다"; return 1; }
  conv_lint "$TMP/docs/bad.md" "$IN_AREA" "${IN_TECHS[@]}"
}
t91_no_tool_config() { no_tool_config "$IN_TOOL_CONFIGS" < <(git ls-files); }
t91_no_tool_config_bites() {
  local f
  for f in .tflint.hcl infra/main/.tflint.hcl .hadolint.yaml backend/hadolint.yml .github/zizmor.yml zizmor.yaml; do
    if printf 'infra/main/main.tf\n%s\n' "$f" | no_tool_config "$IN_TOOL_CONFIGS" >/dev/null; then echo "$f 를 통과시켰다"; return 1; fi
  done
  printf 'infra/main/main.tf\ndocs/tflint-notes.md\n' | no_tool_config "$IN_TOOL_CONFIGS"
}
t90_no_fe_tool_dep_bites() {
  local f="$TMP/fe-package.json" d
  for d in prettier prettier-plugin-tailwindcss @tanstack/eslint-plugin-query eslint-plugin-testing-library; do
    printf '{"devDependencies": {"eslint": "9", "%s": "1"}}\n' "$d" >"$f"
    if no_fe_tool_dep "$f" >/dev/null; then echo "$d 를 통과시켰다"; return 1; fi
  done
  for d in '"prettier": {"semi": false}' '"eslintConfig": {}'; do
    printf '{"devDependencies": {"eslint": "9"}, %s}\n' "$d" >"$f"
    if no_fe_tool_dep "$f" >/dev/null; then echo "설정 키 $d 를 통과시켰다"; return 1; fi
  done
  printf '%s\n' '{"scripts": {"prettier": "x"}, "devDependencies": {"eslint-config-next": "16"}}' >"$f"
  no_fe_tool_dep "$f"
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
check "TASK-85#1 빌드 파일에서 백엔드 기술 9개를 뽑는다" t85_tech_list
check "TASK-85#1 빌드 파일의 플러그인·의존성 선언 줄이 모두 기술이나 제외로 나뉜다" t85_all_classified
check "TASK-85#1 주석 줄은 뽑지 않고 모르는 의존성은 미분류로 잡는다" t85_classify_bites
check "TASK-85#1 백엔드 절과 기술마다 소절이 있다(TASK-85#2·#3 형식 검사 포함)" t85_doc_ok
check "TASK-85#1 백엔드 절을 지우면 실패한다" t85_bites '^## 백엔드$' '## 서버' "'## 백엔드' 절이 없다"
check "TASK-85#1 기술 소절을 지우면 실패한다" t85_bites '^### Flyway$' '### 플라이웨이' "'### Flyway' 소절이 없다"
check "TASK-85#2 출처 칸의 링크를 지우면 실패한다" t85_bites '^(\| JV-1 \|.*?)\]\(https://[^)]*\)' '\1]' "출처에 https 링크가 없다"
check "TASK-85#2 확인 칸에 버전이 없으면 실패한다" t85_bites '^(\| SB-1 \|.*)\| (\d{4}-\d{2}-\d{2}) · [^|]*\|' '\1| \2 |' "확인 칸은 'YYYY-MM-DD · 버전'"
check "TASK-85#2 검사 칸을 비우면 실패한다" t85_bites '^(\| GR-1 \|.*)\|[^|]+\|\s*$' '\1| |' "'검사' 칸이 비었다"
check "TASK-85#2 공식 출처를 준공식이라 하면 실패한다" t85_bites '^(\| SB-1 \|.*)\| 공식 \|' '\1| 준공식 |' "의 허용 주소가 아니다"
check "TASK-85#2 출처가 등급의 허용 주소가 아니면 실패한다" t85_bites '^(\| FW-1 \|.*?)\]\(https://[^)]*\)' '\1](https://www.baeldung.com/x)' "의 허용 주소가 아니다"
check "TASK-85#2 출처가 그 기술의 허용 주소가 아니면(Java 규칙에 Bash 매뉴얼) 실패한다" t85_bites '^(\| JV-1 \|.*?)\]\(https://[^)]*\)' '\1](https://www.gnu.org/software/bash/manual/x.html)' "는 기술 'Java' 의 허용 주소가 아니다"
check "TASK-85#3 부딪히는 관례가 없는 규칙 ID 를 가리키면 실패한다" t85_bites '^\| JV-10 밖' '| JV-99 밖' "있는 규칙 ID 로 시작하지 않는다"
check "TASK-85#3 근거 칸에 링크가 없으면 실패한다" t85_bites '^(\| JV-10 .*\| )\[TASK-68.*\|\s*$' '\1근거 없음 |' "근거 칸에 링크가 없다"
check "TASK-85#3 백엔드의 부딪히는 관례 소절을 지우면 실패한다" t85_bites '(^## 백엔드$[\s\S]*?)^### 저장소 결정과 부딪히는 관례$' '\1### 기타' "부딪히는 관례' 소절이 없다"

echo "# conventions 프론트 (TASK-86)"
check "TASK-86#1 package.json 에서 프론트 기술 9개를 뽑는다" t86_tech_list
check "TASK-86#1 package.json 의 패키지가 모두 기술이나 제외로 나뉜다" t86_all_classified
check "TASK-86#1 scripts 는 뽑지 않고 모르는 패키지는 미분류로 잡는다" t86_classify_bites
check "TASK-86#1 프론트 절과 기술마다 소절이 있다(TASK-86#2·#3 형식 검사 포함)" t86_doc_ok
check "TASK-86#1 손대지 않은 사본은 셸·Make·백엔드·프론트·인프라 모두 통과한다(망가뜨린 사본 검사의 대조군)" copy_passes_all
check "TASK-86#1 프론트 절을 지우면 실패한다" t86_bites '^## 프론트$' '## 화면' "'## 프론트' 절이 없다"
check "TASK-86#1 기술 소절을 지우면 실패한다" t86_bites '^### Testing Library$' '### 테스팅 라이브러리' "'### Testing Library' 소절이 없다"
check "TASK-86#2 출처 칸의 링크를 지우면 실패한다" t86_bites '^(\| NX-3 \|.*?)\]\(https://[^)]*\)' '\1]' "출처에 https 링크가 없다"
check "TASK-86#2 확인 칸에 버전이 없으면 실패한다" t86_bites '^(\| RE-1 \|.*)\| (\d{4}-\d{2}-\d{2}) · [^|]*\|' '\1| \2 |' "확인 칸은 'YYYY-MM-DD · 버전'"
check "TASK-86#2 검사 칸을 비우면 실패한다" t86_bites '^(\| TS-1 \|.*)\|[^|]+\|\s*$' '\1| |' "'검사' 칸이 비었다"
check "TASK-86#2 검사 칸이 정해진 꼴이 아니면 실패한다" t86_bites '^(\| RE-2 \|.*)\|[^|]+\|\s*$' '\1| 린트 |' "는 사람 판단·(제안)·도구 이름"
check "TASK-86#2 출처가 등급의 허용 주소가 아니면 실패한다" t86_bites '^(\| TW-1 \|.*?)\]\(https://[^)]*\)' '\1](https://www.w3schools.com/x)' "의 허용 주소가 아니다"
check "TASK-86#2 출처가 그 기술의 허용 주소가 아니면(React 규칙에 Next.js 문서) 실패한다" t86_bites '^(\| RE-1 \|.*?)\]\(https://[^)]*\)' '\1](https://nextjs.org/docs/app)' "는 기술 'React' 의 허용 주소가 아니다"
check "TASK-86#3 부딪히는 관례가 없는 규칙 ID 를 가리키면 실패한다" t86_bites '^\| NX-3 동적' '| NX-99 동적' "있는 규칙 ID 로 시작하지 않는다"
check "TASK-86#3 근거 칸에 링크가 없으면 실패한다" t86_bites '^(\| NX-3 동적.*\| )\[decision-10.*\|\s*$' '\1근거 없음 |' "근거 칸에 링크가 없다"
check "TASK-86#3 프론트의 부딪히는 관례 소절을 지우면 실패한다" t86_bites '(^## 프론트$[\s\S]*?)^### 저장소 결정과 부딪히는 관례$' '\1### 기타' "부딪히는 관례' 소절이 없다"

echo "# refactor-gap 인프라 (TASK-91)"
check "TASK-91#1 격차 문서 인프라 절이 관례 규칙과 1:1 이고 칸이 정해진 꼴이다(TASK-91#2·#3 형식 포함)" t91_gap_ok
check "TASK-91#1 인프라 격차 행을 지우면 실패한다" t91_bites '^\| TF-2 \|.*\n' '' "TF-2: 관례 규칙인데 격차 행이 없다"
check "TASK-91#1 인프라 격차 행 순서가 바뀌면 실패한다" t91_bites '^(\| K8-1 \|.*\n)(\| K8-2 \|.*\n)' '\2\1' "순서가 관례 문서 규칙 순서와 다르다"
check "TASK-91#1 인프라 명령 M-n 의 코드 블록이 없으면 실패한다" t91_bites '^(\| TF-5 \|[^|]*\| )명령 M-1' '\1명령 M-99' "'#### M-n' 소절과 bash 코드 블록이 없다"
# shellcheck disable=SC2016
check "TASK-91#1 인프라 표본 파일이 없으면 실패한다" t91_bites '표본: `backend/Dockerfile`' '표본: `backend/없는/Dockerfile`' "표본 파일이 없다"
check "TASK-91#1 인프라 격차 칸이 수나 '격차 없음' 이 아니면 실패한다" t91_bites '^\| TF-5 \| 99 곳' '| TF-5 | 거의 모든 곳' "격차 칸은"
check "TASK-91#2 인프라 단위 ID 가 영역 머리글 꼴이 아니면 실패한다" t91_bites '^\| I1 \|' '| S1 |' "ID 는 I<n>"
check "TASK-91#2 인프라 예상 파일 수가 한 PR 크기(10)를 넘으면 실패한다" t91_bites '^(\| I1 \|[^|]*\|[^|]*\| )\d+ \|' '\g<1>11 |' "예상 파일 수는 1~10"
# shellcheck disable=SC2016
check "TASK-91#2 지킬 Terraform 테스트 파일이 없으면 실패한다" t91_bites '^(\| I1 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`infra/main/tests/nothere.tftest.hcl`' "지킬 테스트 파일이 없다"
# shellcheck disable=SC2016
check "TASK-91#2 지킬 테스트가 Terraform 코드면 실패한다" t91_bites '^(\| I1 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`infra/main/main.tf`' "지킬 테스트는 scripts/test/*_test.sh 나 infra/**/tests/*.tftest.hcl 여야 한다"
# shellcheck disable=SC2016
check "TASK-91#2 지킬 테스트 경로에 .. 가 있으면 실패한다" t91_bites '^(\| I1 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`infra/main/../main/tests/main.tftest.hcl`' "지킬 테스트는 scripts/test/*_test.sh 나 infra/**/tests/*.tftest.hcl 여야 한다"
# 표본 식(TASK-97): 행 이름 대신 꼴로 찾는다 — 단위가 끝나 격차 행·단위 행이 바뀌어도 다음 행을 잡는다. 바꾸는 것은 맞는 첫 행 하나(count=1)
# P_GAP_* 는 문서 맨 앞(셸 절)부터 찾는다 — 셸 절의 수 격차가 모두 0 이 되면 다른 절 행을 고치게 되어 '망가뜨렸는데 통과했다' 로 실패한다. 그때 이 식을 고친다
P_GAP_NUM='^(\| [A-Z]+-[0-9]+ \| )[0-9]+ '  # 격차가 수인 첫 행의 수
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
P_GAP_CMD='^(\| [A-Z]+-[0-9]+ \| [0-9]+ [^|]*\| )`[^`]*`'  # 격차가 수이고 잰 방법이 `명령` 인 첫 행
P_GAP_CAND='^(\| [A-Z]+-[0-9]+ \| [0-9]+ [^|]*\| .*\| )S[0-9][-0-9]*(, S[0-9][-0-9]*)* \|$'  # 격차가 수인 첫 행의 후보 칸
# shellcheck disable=SC2016
P_SH_TEST='^(\| S[0-9][-0-9]* \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`'  # 셸 절 첫 단위 행의 지킬 테스트
P_SH_FILES='^(\| S[0-9][-0-9]* \|[^|]*\|[^|]*\| )[0-9]+ \|'  # 셸 절 첫 단위 행의 예상 파일 수
P_SH_RULE='^(\| S[0-9][-0-9]* \|[^|]*\| )[A-Z]+-[0-9]+'  # 셸 절 첫 단위 행의 규칙 칸
# shellcheck disable=SC2016
check "TASK-91#2 셸·Make 절 단위가 Terraform 테스트를 지킬 테스트로 적으면 실패한다" t88_bites "$P_SH_TEST" '\1`infra/main/tests/main.tftest.hcl`' "지킬 테스트는 scripts/test/*_test.sh 여야 한다"
check "TASK-91#1 부딪히는 관례 표가 K8-8 처럼 숫자가 든 규칙 ID 를 받는다" t91_conflict_k8_ok
check "TASK-91#2 인프라 격차 행이 단위 표에 없는 후보를 가리키면 실패한다" t91_bites '^(\| K8-6 \|.*\| )I3 \|$' '\1I99 |' "후보 단위 I99 가 단위 표에 없다"
check "TASK-91#3 인프라 도구 제안의 한계 칸을 비우면 실패한다" t91_bites '^(\| TFLint[^|]*\|[^|]*\|[^|]*\|[^|]*\| )[^|]+\|' '\1 |' "'한계 (Limit)' 칸이 비었다"
check "TASK-91#3 인프라 도구 설정 파일(tflint·hadolint·zizmor)이 저장소에 없다" t91_no_tool_config
check "TASK-91#3 인프라 도구 설정 파일 검사는 .tflint.hcl 을 잡고 비슷한 이름은 넘긴다" t91_no_tool_config_bites

echo "# conventions 인프라 (TASK-87)"
check "TASK-87#1 추적 파일에서 인프라 기술 5개를 뽑는다" t87_tech_list
check "TASK-87#1 인프라 설정 파일이 모두 기술이나 제외로 나뉜다" t87_all_classified
check "TASK-87#1 분류는 경로마다 맞는 소절로 가고 모르는 YAML 은 미분류로 잡는다" t87_classify_bites
check "TASK-87#1 인프라 절과 기술마다 소절이 있다(TASK-87#2·#3 형식 검사 포함)" t87_doc_ok
check "TASK-87#1 인프라 절을 지우면 실패한다" t87_bites '^## 인프라$' '## 운영' "'## 인프라' 절이 없다"
check "TASK-87#1 기술 소절을 지우면 실패한다" t87_bites '^### GitHub Actions$' '### 깃허브 액션' "'### GitHub Actions' 소절이 없다"
check "TASK-87#2 출처 칸의 링크를 지우면 실패한다" t87_bites '^(\| TF-1 \|.*?)\]\(https://[^)]*\)' '\1]' "출처에 https 링크가 없다"
check "TASK-87#2 확인 칸에 버전이 없으면 실패한다" t87_bites '^(\| K8-1 \|.*)\| (\d{4}-\d{2}-\d{2}) · [^|]*\|' '\1| \2 |' "확인 칸은 'YYYY-MM-DD · 버전'"
check "TASK-87#2 검사 칸을 비우면 실패한다" t87_bites '^(\| CO-1 \|.*)\|[^|]+\|\s*$' '\1| |' "'검사' 칸이 비었다"
check "TASK-87#2 검사 칸이 정해진 꼴이 아니면 실패한다" t87_bites '^(\| DF-1 \|.*)\|[^|]+\|\s*$' '\1| 린트 |' "는 사람 판단·(제안)·도구 이름"
check "TASK-87#2 출처가 그 기술의 허용 주소가 아니면(Compose 규칙에 Kubernetes 문서) 실패한다" t87_bites '^(\| CO-1 \|.*?)\]\(https://[^)]*\)' '\1](https://kubernetes.io/docs/concepts/)' "는 기술 'Compose' 의 허용 주소가 아니다"
# shellcheck disable=SC2016
check "TASK-87#2 출처가 그 기술의 허용 주소가 아니면(Dockerfile 규칙에 Compose 문서) 실패한다" t87_bites '^(\| DF-1 \|.*?)\]\(https://[^)]*\)' '\1](https://docs.docker.com/compose/how-tos/production/)' "는 기술 'Dockerfile' 의 허용 주소가 아니다"
check "TASK-87#3 부딪히는 관례가 없는 규칙 ID 를 가리키면 실패한다" t87_bites '^\| GA-2 ' '| GA-99 ' "있는 규칙 ID 로 시작하지 않는다"
check "TASK-87#3 인프라의 부딪히는 관례 소절을 지우면 실패한다" t87_bites '(^## 인프라$[\s\S]*?)^### 저장소 결정과 부딪히는 관례$' '\1### 기타' "부딪히는 관례' 소절이 없다"

echo "# refactor-gap (TASK-88)"
check "TASK-88#1 격차 문서가 관례 규칙과 1:1 이고 칸이 정해진 꼴이다(TASK-88#2·#3 형식 포함)" t88_gap_ok
check "TASK-88#1 격차 행을 지우면 실패한다" t88_bites '^\| SH-5 \|.*\n' '' "SH-5: 관례 규칙인데 격차 행이 없다"
check "TASK-88#1 관례에 없는 규칙 행이면 실패한다" t88_bites '^\| SH-5 \|' '| SH-99 |' "관례 문서에 없는 규칙의 격차 행이다"
check "TASK-88#1 격차 행 순서가 바뀌면 실패한다" t88_bites '^(\| SH-1 \|.*\n)(\| SH-2 \|.*\n)' '\2\1' "순서가 관례 문서 규칙 순서와 다르다"
check "TASK-88#1 격차 칸이 수나 '격차 없음' 이 아니면 실패한다" t88_bites "$P_GAP_NUM" '\1몇 ' "격차 칸은"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#1 잰 방법이 정해진 꼴이 아니면 실패한다" t88_bites "$P_GAP_CMD" '\1대충 봤다' "잰 방법은"
check "TASK-88#1 명령 M-n 의 코드 블록이 없으면 실패한다" t88_bites '^(\| SH-6 \|[^|]*\| )명령 M-1' '\1명령 M-99' "'#### M-n' 소절과 bash 코드 블록이 없다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#1 표본 파일이 없으면 실패한다" t88_bites '표본: `scripts/k8s.sh`' '표본: `scripts/없는.sh`' "표본 파일이 없다"
check "TASK-88#1 격차가 없는데 후보가 있으면 실패한다" t88_bites '^(\| SH-5 \|.*\| )없음 \|$' '\1S1 |' "격차가 없는데 후보가"
check "TASK-88#2 격차가 있는데 후보가 없으면 실패한다" t88_bites "$P_GAP_CAND" '\1없음 |' "격차가 있는데 후보 단위가 없다"
check "TASK-88#2 단위 표에 없는 후보를 가리키면 실패한다" t88_bites "$P_GAP_CAND" '\1S99 |' "후보 단위 S99 가 단위 표에 없다"
check "TASK-88#2 예상 파일 수가 한 PR 크기(10)를 넘으면 실패한다" t88_bites "$P_SH_FILES" '\g<1>11 |' "예상 파일 수는 1~10"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#2 지킬 테스트 파일이 없으면 실패한다" t88_bites "$P_SH_TEST" '\1`scripts/test/nothere_test.sh`' "지킬 테스트 파일이 없다"
check "TASK-88#2 위험이 정해진 값이 아니면 실패한다" t88_bites '^(\| S[0-9][-0-9]* \|.*\| )(낮음|중간|높음) (\| [123] \|)$' '\1모름 \3' "위험은 낮음·중간·높음"
check "TASK-88#2 우선순위가 정해진 값이 아니면 실패한다" t88_bites '^(\| S[0-9][-0-9]* \|.*\| (?:낮음|중간|높음) \| )[123] \|$' '\1급함 |' "우선순위는 1·2·3"
check "TASK-88#2 단위 규칙 칸과 격차 행 후보 칸이 어긋나면 실패한다" t88_bites "$P_SH_RULE" '\1MK-2' "규칙 MK-2 의 격차 행 후보 칸에 S"
check "TASK-88#3 도구 제안의 한계 칸을 비우면 실패한다" t88_bites '^(\| shfmt \|[^|]*\|[^|]*\|[^|]*\| )[^|]+\|' '\1 |' "'한계 (Limit)' 칸이 비었다"
check "TASK-88#3 도구 제안 표 머리가 Why·How·Verify·Limit 가 아니면 실패한다" t88_bites '\| 한계 \(Limit\) \|' '| 비고 |' "새 도구 제안: 표 머리가"
check "TASK-88#1 격차가 0 인데 수로 적으면 실패한다" t88_bites "$P_GAP_NUM" '\g<1>0 ' "격차가 0 이면 '격차 없음' 으로 적는다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#1 잰 명령이 읽기 도구로 시작하지 않으면(예: true) 실패한다" t88_bites "$P_GAP_CMD" '\1`true`' "잰 명령은"
check "TASK-88#1 어느 행도 가리키지 않는 잰 명령 블록이 있으면 실패한다" t88_bites '^(\| SH-6 \|[^|]*\| )명령 M-1' '\1명령 M-2' "M-1: 어느 격차 행도 가리키지 않는 잰 명령이다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-88#2 지킬 테스트가 테스트 파일이 아니면(README.md) 실패한다" t88_bites "$P_SH_TEST" '\1`README.md`' "지킬 테스트는 scripts/test/*_test.sh 여야 한다"
check "TASK-88#3 도구 소절에 '없음' 줄이 있어도 표는 검사한다" t88_bites '^(\| 도구 \|.*\n\|---.*\n)(\| ShellCheck[^|]*\|[^|]*\|[^|]*\|[^|]*\| )[^|]+\|' '없음\n\1\2 |' "'한계 (Limit)' 칸이 비었다"
check "TASK-89#2 셸·Make 절 단위가 다른 영역 머리글(B1)이면 실패한다" t88_bites '^\| S[0-9][-0-9]* \|' '| B1 |' "ID 는 S<n>"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-89#2 셸·Make 절 단위가 Java 테스트를 지킬 테스트로 적으면 실패한다" t88_bites "$P_SH_TEST" '\1`backend/src/test/java/com/example/board/HealthEndpointTest.java`' "지킬 테스트는 scripts/test/*_test.sh 여야 한다"
check "TASK-88#3 셸 도구 설정 파일(.shellcheckrc·.editorconfig)이 저장소에 없다" t88_no_tool_config
check "TASK-88#3 도구 설정 파일 검사는 .shellcheckrc 를 잡고 비슷한 이름은 넘긴다" t88_no_tool_config_bites

echo "# refactor-gap 백엔드 (TASK-89)"
check "TASK-89#1 격차 문서 백엔드 절이 관례 규칙과 1:1 이고 칸이 정해진 꼴이다(TASK-89#2·#3 형식 포함)" t89_gap_ok
check "TASK-89#1 백엔드 격차 행을 지우면 실패한다" t89_bites '^\| JV-2 \|.*\n' '' "JV-2: 관례 규칙인데 격차 행이 없다"
check "TASK-89#1 백엔드 격차 행 순서가 바뀌면 실패한다" t89_bites '^(\| JV-1 \|.*\n)(\| JV-2 \|.*\n)' '\2\1' "순서가 관례 문서 규칙 순서와 다르다"
check "TASK-89#1 백엔드 명령 M-n 의 코드 블록이 없으면 실패한다" t89_bites '^(\| JV-1 \|[^|]*\| )명령 M-1' '\1명령 M-99' "'#### M-n' 소절과 bash 코드 블록이 없다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-89#1 백엔드 표본 파일이 없으면 실패한다" t89_bites '표본: `backend/src/test/java/com/example/board/common/ParameterErrorTest.java`' '표본: `backend/src/test/java/없는Test.java`' "표본 파일이 없다"
check "TASK-89#1 백엔드 격차 칸이 수나 '격차 없음' 이 아니면 실패한다" t89_bites '^\| SB-3 \| 7 곳' '| SB-3 | 몇 곳' "격차 칸은"
check "TASK-89#2 백엔드 단위 ID 가 영역 머리글 꼴이 아니면 실패한다" t89_bites '^\| B3 \|' '| b3 |' "ID 는 B<n>"
check "TASK-89#2 백엔드 예상 파일 수가 한 PR 크기(10)를 넘으면 실패한다" t89_bites '^(\| B1 \|[^|]*\|[^|]*\| )10 \|' '\g<1>11 |' "예상 파일 수는 1~10"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-89#2 지킬 Java 테스트 파일이 없으면 실패한다" t89_bites '^(\| B3 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`backend/src/test/java/com/example/board/NothereTest.java`' "지킬 테스트 파일이 없다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-89#2 지킬 테스트가 main 코드면 실패한다" t89_bites '^(\| B3 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`backend/src/main/java/com/example/board/BoardApplication.java`' "지킬 테스트는 scripts/test/*_test.sh 나 backend/src/test/java/**/*Test.java 여야 한다"
check "TASK-89#2 백엔드 격차 행이 단위 표에 없는 후보를 가리키면 실패한다" t89_bites '^(\| TC-1 \|.*\| )B3 \|$' '\1B99 |' "후보 단위 B99 가 단위 표에 없다"
check "TASK-89#3 백엔드 도구 제안의 한계 칸을 비우면 실패한다" t89_bites '^(\| Error Prone[^|]*\|[^|]*\|[^|]*\|[^|]*\| )[^|]+\|' '\1 |' "'한계 (Limit)' 칸이 비었다"
check "TASK-89#3 백엔드 도구 설정 파일(checkstyle·pmd·spotbugs·errorprone)이 저장소에 없다" t89_no_tool_config
check "TASK-89#3 백엔드 도구 설정 파일 검사는 checkstyle.xml 을 잡고 비슷한 이름은 넘긴다" t89_no_tool_config_bites
check "TASK-89#3 build.gradle.kts 에 품질 도구 플러그인이 없다" t89_no_quality_plugin
check "TASK-89#3 품질 도구 플러그인 검사는 checkstyle·errorprone 을 잡고 주석 줄은 넘긴다" t89_no_quality_plugin_bites

echo "# refactor-gap 프론트 (TASK-90)"
check "TASK-90#1 격차 문서 프론트 절이 관례 규칙과 1:1 이고 칸이 정해진 꼴이다(TASK-90#2·#3 형식 포함)" t90_gap_ok
check "TASK-90#1 프론트 격차 행을 지우면 실패한다" t90_bites '^\| NX-2 \|.*\n' '' "NX-2: 관례 규칙인데 격차 행이 없다"
check "TASK-90#1 프론트 격차 행 순서가 바뀌면 실패한다" t90_bites '^(\| RE-1 \|.*\n)(\| RE-2 \|.*\n)' '\2\1' "순서가 관례 문서 규칙 순서와 다르다"
check "TASK-90#1 프론트 명령 M-n 의 코드 블록이 없으면 실패한다" t90_bites '^(\| NX-4 \|[^|]*\| )명령 M-1' '\1명령 M-99' "'#### M-n' 소절과 bash 코드 블록이 없다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-90#1 프론트 표본 파일이 없으면 실패한다" t90_bites '표본: `frontend/src/components/admin/pager.tsx`' '표본: `frontend/src/없는.tsx`' "표본 파일이 없다"
check "TASK-90#1 프론트 격차 칸이 수나 '격차 없음' 이 아니면 실패한다" t90_bites '^\| ES-2 \| 2 곳' '| ES-2 | 두 곳' "격차 칸은"
check "TASK-90#2 프론트 단위 ID 가 영역 머리글 꼴이 아니면 실패한다" t90_bites '^\| F1 \|' '| B1 |' "ID 는 F<n>"
check "TASK-90#2 프론트 예상 파일 수가 한 PR 크기(10)를 넘으면 실패한다" t90_bites '^(\| F3-1 \|[^|]*\|[^|]*\| )10 \|' '\g<1>11 |' "예상 파일 수는 1~10"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-90#2 지킬 프론트 테스트 파일이 없으면 실패한다" t90_bites '^(\| F1 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`frontend/src/app/nothere.test.tsx`' "지킬 테스트 파일이 없다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-90#2 지킬 테스트가 화면 코드면 실패한다" t90_bites '^(\| F1 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`frontend/src/components/board/post-editor.tsx`' "지킬 테스트는 scripts/test/*_test.sh 나 frontend/src/**/*.test.ts(x)·frontend/e2e/*.spec.ts 여야 한다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-90#2 지킬 테스트 경로에 .. 가 있으면 실패한다" t90_bites '^(\| F1 \|[^|]*\|[^|]*\|[^|]*\| )`[^`]*`' '\1`frontend/src/../src/app/page.test.tsx`' "지킬 테스트는 scripts/test/*_test.sh 나 frontend/src/**/*.test.ts(x)·frontend/e2e/*.spec.ts 여야 한다"
# shellcheck disable=SC2016 # 백틱은 마크다운 글자다 — 펼치지 않는다
check "TASK-90#2 셸·Make 절 단위는 프론트 테스트를 지킬 테스트로 받지 않는다" t88_bites "$P_SH_TEST" '\1`frontend/src/app/page.test.tsx`' "지킬 테스트는 scripts/test/*_test.sh 여야 한다"
check "TASK-90#2 프론트 격차 행이 단위 표에 없는 후보를 가리키면 실패한다" t90_bites '^(\| RE-5 \|.*\| )F1 \|$' '\1F99 |' "후보 단위 F99 가 단위 표에 없다"
check "TASK-90#3 프론트 도구 제안의 한계 칸을 비우면 실패한다" t90_bites '^(\| prettier-plugin-tailwindcss[^|]*\|[^|]*\|[^|]*\|[^|]*\| )[^|]+\|' '\1 |' "'한계 (Limit)' 칸이 비었다"
check "TASK-90#3 프론트 도구 설정 파일(prettier·옛 eslintrc)이 저장소에 없다" t90_no_tool_config
check "TASK-90#3 프론트 도구 설정 파일 검사는 .prettierrc 를 잡고 비슷한 이름은 넘긴다" t90_no_tool_config_bites
check "TASK-90#3 package.json 에 제안만 한 도구 패키지가 없다" t90_no_fe_tool_dep
check "TASK-90#3 도구 패키지 검사는 제안 패키지를 잡고 scripts 이름·비슷한 패키지는 넘긴다" t90_no_fe_tool_dep_bites

# TASK-94 S3 결정(decision-12)이 관례 문서·격차 문서에 반영됐는지 본다. 인자: 관례 문서, 격차 문서. 걸린 이유를 출력하고 있으면 1.  # ---- 10
s3_decision() {
  python3 - "$1" "$2" <<'PY'
import glob, os, re, sys
conv, gap = (open(p, encoding="utf-8").read() for p in sys.argv[1:3])
err = []
dec = glob.glob("backlog/decisions/decision-12 - *.md")
if len(dec) != 1 or not re.search(r"^status: accepted$", open(dec[0], encoding="utf-8").read(), re.M):
    err.append("decision-12 결정 문서가 하나(status: accepted)가 아니다")
shell = conv.split("\n## 백엔드")[0]
conflict = shell.split("### 저장소 결정과 부딪히는 관례")[-1] if "### 저장소 결정과 부딪히는 관례" in shell else ""
for rid in ("SH-1", "SH-2", "SH-4", "SH-24"):
    rows = [l for l in conflict.splitlines() if re.match(rf"\| {rid} [^|]", l)]
    links = re.findall(r"\]\(<\.\./(backlog/decisions/decision-12 - [^>]+)>\)", rows[0]) if len(rows) == 1 else []
    if not links or not all(os.path.isfile(p) for p in links):
        err.append(f"관례 문서 셸 절 부딪힘 표에 {rid} 행이 하나이고 있는 decision-12 를 가리키지 않는다")
m = re.search(r"^결정 문서 없이 지금 코드가 관례와 다른 곳.*$", shell, re.M)
if not m or re.search(r"\bSH-(1|2|4|24)\b", m.group(0)):
    err.append("셸 절 '결정 문서 없이' 목록에 결정으로 옮긴 SH-1·SH-2·SH-4·SH-24 가 남았다")
for rid in ("SH-1", "SH-2", "SH-4"):
    if not re.search(rf"^\| {rid} \| 격차 없음\(저장소 결정 decision-12 .*\| 없음 \|$", gap, re.M):
        err.append(f"격차 문서 {rid} 행이 '격차 없음(저장소 결정 decision-12 …)' · 후보 없음이 아니다")
# S10 단위가 하나씩 끝나면 후보 칸에서 빠지고, 마지막(S10-4)이 끝나면 '격차 없음(저장소 결정 decision-12 …) | 없음' 이 된다
if not re.search(r"^\| SH-24 \| (\d+ 줄\(저장소 결정 decision-12 의 상한 160 자 넘음.*\| S10-[1-4](, S10-[1-4])*"
                 r"|격차 없음\(저장소 결정 decision-12 .*\| 없음) \|$", gap, re.M):
    err.append("격차 문서 SH-24 행이 160 자 기준 격차·후보 S10-1~S10-4(남은 것) 이거나 격차 없음(결정)이 아니다")
if re.search(r"^\| S3 \|", gap, re.M):
    err.append("격차 문서 단위 표에 정한 결정 단위 S3 이 남았다")
m7 = re.search(r"^#### M-7\n(.*?)^#### ", gap.split("## 백엔드")[0], re.S | re.M)
if not m7 or m7.group(1).count("len(l) > 160") != 2 or "len(l) > 80" in m7.group(1):
    err.append("셸 절 명령 M-7 이 160 자 기준으로 재지 않는다")
print("\n".join(err)); sys.exit(1 if err else 0)
PY
}
t94_s3() { s3_decision "$DOC" "$GAP_DOC"; }
check "TASK-94#2 S3 결정(decision-12): 관례 문서 부딪힘 표에 SH-1·SH-2·SH-4·SH-24 행, 격차 문서는 결정·160 자 기준·S3 행 없음" t94_s3
t94_bites() {  # 역방향: 하나씩 망가뜨린 사본마다 걸린다
  local pat repl doc
  while IFS=$'\t' read -r doc pat repl; do
    PAT="$pat" REPL="$repl" python3 -c \
      'import os, re, sys; sys.stdout.write(re.sub(os.environ["PAT"], os.environ["REPL"], sys.stdin.read(), count=1, flags=re.M))' \
      <"$doc" >"$TMP/t94-bad.md"
    cmp -s "$doc" "$TMP/t94-bad.md" && { echo "식이 문서를 바꾸지 못했다: $pat"; return 1; }
    if [ "$doc" = "$DOC" ]; then
      s3_decision "$TMP/t94-bad.md" "$GAP_DOC" >/dev/null && { echo "못 잡았다: $pat"; return 1; }
    else
      s3_decision "$DOC" "$TMP/t94-bad.md" >/dev/null && { echo "못 잡았다: $pat"; return 1; }
    fi
  done <<EOF
$DOC	^\| SH-24 한 줄.*\n
$DOC	^(결정 문서 없이 지금 코드가 관례와 다른 곳[^:]*: )	\1SH-4(하이픈 이름),
$DOC	^(결정 문서 없이 지금 코드가 관례와 다른 곳[^:]*: )	\1SH-24 줄 길이,
$GAP_DOC	^(\| SH-2 \| )격차 없음	\g<1>28 파일
$GAP_DOC	^(\| SH-24 \|.*\| )S10-1, S10-2, S10-3, S10-4 \|$	\1S3 |
$GAP_DOC	len\(l\) > 160	len(l) > 80
EOF
  return 0  # 반복문의 마지막 '… && { … }' 가 짧게 끊긴 1 이 함수 값이 되지 않게
}
check "TASK-94#2 S3 결정 검사는 부딪힘 행 빠짐·목록에 되살림(괄호 있는 꼴·없는 꼴)·격차 행 되돌림·후보 S3·80 자 명령을 잡는다(역방향 사본)" t94_bites
t94_decision_doc() {  # 결정 문서가 accepted 이고 네 규칙과 유저 선택을 다룬다
  local d; d="$(ls backlog/decisions/decision-12\ -\ *.md 2>/dev/null)" && [ -f "$d" ] || { echo "decision-12 없음"; return 1; }
  grep -q '^status: accepted$' "$d" && grep -q '^## Context$' "$d" && grep -q '^## Decision$' "$d" && grep -q '^## Consequences$' "$d" &&
    grep -q '유저가 .*Why·How·Verify·Limit' "$d" && for r in SH-1 SH-2 SH-4 SH-24; do grep -q "^- ${r}: " "$d" || return 1; done
}
check "TASK-94#1 decision-12 가 accepted 이고 유저가 비교표에서 고른 SH-1·SH-2·SH-4·SH-24 결정을 Context·Decision·Consequences 로 남겼다" t94_decision_doc
t94_drafts() {  # 코드 변경 몫(S10-1~4)이 draft 나 카드로 열려 있고 결정을 가리키며, 단위 표 행과 수가 맞는다
  local u f
  for u in S10-1 S10-2 S10-3 S10-4; do
    f="$(grep -l "^title: '\\[리팩토링\\] ${u} 셸·Make" backlog/drafts/*.md backlog/tasks/*.md backlog/archive/tasks/*.md 2>/dev/null | head -1)"
    [ -n "$f" ] || { echo "${u} draft·카드 없음"; return 1; }
    grep -q 'decision-12' "$f" || { echo "${u} 가 decision-12 를 가리키지 않는다: $f"; return 1; }
  done
}
check "TASK-94#3 코드 변경 몫은 이 카드 밖 draft·카드 S10-1~S10-4 로 열려 있고 각각 decision-12 를 가리킨다" t94_drafts

# TASK-95 S4 결정(decision-13)이 관례 문서·격차 문서에 반영됐는지 본다. 인자: 관례 문서, 격차 문서. 걸린 이유를 출력하고 있으면 1.  # ---- 11
s4_decision() {
  python3 - "$1" "$2" <<'PY'
import glob, os, re, sys
conv, gap = (open(p, encoding="utf-8").read() for p in sys.argv[1:3])
err = []
dec = glob.glob("backlog/decisions/decision-13 - *.md")
if len(dec) != 1 or not re.search(r"^status: accepted$", open(dec[0], encoding="utf-8").read(), re.M):
    err.append("decision-13 결정 문서가 하나(status: accepted)가 아니다")
shell = conv.split("\n## 백엔드")[0]
conflict = shell.split("### 저장소 결정과 부딪히는 관례")[-1] if "### 저장소 결정과 부딪히는 관례" in shell else ""
for rid in ("SH-6", "SH-7", "SH-8", "SH-9", "SH-10", "SH-16"):
    rows = [l for l in conflict.splitlines() if re.match(rf"\| {rid} [^|]", l)]
    links = re.findall(r"\]\(<\.\./(backlog/decisions/decision-13 - [^>]+)>\)", rows[0]) if len(rows) == 1 else []
    if not links or not all(os.path.isfile(p) for p in links):
        err.append(f"관례 문서 셸 절 부딪힘 표에 {rid} 행이 하나이고 있는 decision-13 을 가리키지 않는다")
m = re.search(r"^결정 문서 없이 지금 코드가 관례와 다른 곳.*$", shell, re.M)
if not m or re.search(r"\bSH-(6|7|8|9|10|16)\b", m.group(0)):
    err.append("셸 절 '결정 문서 없이' 목록에 결정으로 옮긴 SH-6~SH-10·SH-16 이 남았다")
gs = gap.split("\n## 백엔드")[0]
done = r"격차 없음\(저장소 결정 decision-13 .*\| 없음"
for rid in ("SH-9", "SH-16"):
    if not re.search(rf"^\| {rid} \| {done} \|$", gs, re.M):
        err.append(f"격차 문서 {rid} 행이 '격차 없음(저장소 결정 decision-13 …)' · 후보 없음이 아니다")
# 단위가 하나씩 끝나면 후보 칸에서 빠지고, 다 끝나면 '격차 없음(저장소 결정 decision-13 …) | 없음' 이 된다
want = {"SH-6": (r"\d+ 함수\(실행 스크립트·라이브러리", "S11-[1-3]"), "SH-7": (r"\d+ 파일\(실행 스크립트", "S8-[12]"),
        "SH-8": (r"\d+ 파일\(실행 스크립트", "S8-[12]"), "SH-10": (r"\d+ 파일\(실행 스크립트", "S8-[1-3]")}
for rid, (gapre, unit) in want.items():
    if not re.search(rf"^\| {rid} \| ({gapre}.*저장소 결정 decision-13 .*\| {unit}(, {unit})*|{done}) \|$", gs, re.M):
        err.append(f"격차 문서 {rid} 행이 decision-13 범위로 잰 격차·후보 {unit}(남은 것)이거나 격차 없음(결정)이 아니다")
for rid in ("SH-8", "SH-10"):
    r = re.search(rf"^\| {rid} \|.*$", gs, re.M)
    if not r or r"\| grep -v '/test/' \| grep -v '/_[^/]*\.sh$' \| wc -l" not in r.group(0):
        err.append(f"격차 문서 {rid} 잰 명령이 라이브러리·테스트를 빼지 않는다")
def block(n):
    b = re.search(rf"^#### {n}\n(.*?)^#### ", gs, re.S | re.M)
    return b.group(1) if b else ""
if 'if "/test/" in f:\n        continue' not in block("M-1"):
    err.append("셸 절 명령 M-1 이 테스트 스크립트 함수를 빼지 않는다")
if 'if "/test/" in f or re.search(r"/_[^/]*\\.sh$", f):\n        continue' not in block("M-2"):
    err.append("셸 절 명령 M-2 가 라이브러리·테스트를 빼지 않는다")
if re.search(r"^\| S4 \|", gap, re.M):
    err.append("격차 문서 단위 표에 정한 결정 단위 S4 가 남았다")
print("\n".join(err)); sys.exit(1 if err else 0)
PY
}
t95_s4() { s4_decision "$DOC" "$GAP_DOC"; }
check "TASK-95#2 S4 결정(decision-13): 관례 문서 부딪힘 표에 SH-6~SH-10·SH-16 행, 격차 문서는 결정·실행 스크립트 기준·S4 행 없음" t95_s4
t95_bites() {  # 역방향: 하나씩 망가뜨린 사본마다 걸린다
  local pat repl doc
  while IFS=$'\t' read -r doc pat repl; do
    case "$doc" in DOC) doc="$DOC" ;; GAP) doc="$GAP_DOC" ;; *) echo "첫 칸이 DOC·GAP 이 아니다: $doc"; return 1 ;; esac
    PAT="$pat" REPL="$repl" python3 -c \
      'import os, re, sys; sys.stdout.write(re.sub(os.environ["PAT"], os.environ["REPL"], sys.stdin.read(), count=1, flags=re.M))' \
      <"$doc" >"$TMP/t95-bad.md"
    cmp -s "$doc" "$TMP/t95-bad.md" && { echo "식이 문서를 바꾸지 못했다: $pat"; return 1; }
    if [ "$doc" = "$DOC" ]; then
      s4_decision "$TMP/t95-bad.md" "$GAP_DOC" >/dev/null && { echo "못 잡았다: $pat"; return 1; }
    else
      s4_decision "$DOC" "$TMP/t95-bad.md" >/dev/null && { echo "못 잡았다: $pat"; return 1; }
    fi
  done <<'EOF'
DOC	^\| SH-16 [^|].*\n
DOC	^(\| SH-6 함수.*), \[decision-13 [^]]*\]\(<[^>]*>\) \|$	\1 |
DOC	^(결정 문서 없이 지금 코드가 관례와 다른 곳[^:]*: )	\1SH-16(되살림),
GAP	^(\| SH-9 \| )격차 없음	\g<1>16 곳
GAP	^(\| SH-6 \|.*\| )S11-1, S11-2, S11-3 \|$	\1S4 |
GAP	^(\| SH-10 \|.*) .\| grep -v '/test/'	\1
GAP	^(\| SH-8 \|.*) .\| grep -v '/test/'	\1
GAP	^(\| SH-7 \|.*\| )S8-1, S8-2 \|$	\1S4, S8-1, S8-2 |
GAP	^(    if "/test/" in f) or re\.search.*\):$	\1:
GAP	^    if "/test/" in f:\n        continue.*\n
GAP	^(\| S[0-9][-0-9]* \|)	| S4 | 결정 | SH-6 | 2 | `scripts/test/conventions_test.sh` | 낮음 | 1 |\n\1
EOF
  return 0  # 반복문의 마지막 '… && { … }' 가 짧게 끊긴 1 이 함수 값이 되지 않게
}
check "TASK-95#2 S4 결정 검사는 부딪힘 행 빠짐·링크 빠짐·목록에 되살림·격차 행 되돌림·후보 S4·명령의 거르기 빠짐·S4 행 되살림을 잡는다(역방향 사본)" t95_bites
t95_decision_doc() {  # 결정 문서가 accepted 이고 여섯 규칙과 유저 선택을 다룬다
  local d; d="$(ls backlog/decisions/decision-13\ -\ *.md 2>/dev/null)" && [ -f "$d" ] || { echo "decision-13 없음"; return 1; }
  if ! { grep -q '^status: accepted$' "$d" && grep -q '^## Context$' "$d" && grep -q '^## Decision$' "$d" && grep -q '^## Consequences$' "$d" &&
    grep -q '유저가 .*Why·How·Verify·Limit' "$d"; }; then
    echo "decision-13 머리·절·유저 선택 줄이 없다"; return 1
  fi
  for r in SH-6 SH-7 SH-8 SH-9 SH-10 SH-16; do grep -q "^- ${r}: " "$d" || { echo "Decision 에 ${r} 줄이 없다"; return 1; }; done
}
check "TASK-95#1 decision-13 이 accepted 이고 유저가 비교표에서 고른 SH-6~SH-10·SH-16 결정을 Context·Decision·Consequences 로 남겼다" t95_decision_doc
t95_drafts() {  # 코드 변경 몫(S8-3·S11-1~3)이 draft 나 카드로 열려 있고 결정을 가리킨다
  local u f
  for u in S8-3 S11-1 S11-2 S11-3; do
    f="$(grep -l "^title: '\\[리팩토링\\] ${u} 셸·Make" backlog/drafts/*.md backlog/tasks/*.md backlog/archive/tasks/*.md 2>/dev/null | head -1)"
    [ -n "$f" ] || { echo "${u} draft·카드 없음"; return 1; }
    grep -q 'decision-13' "$f" || { echo "${u} 가 decision-13 을 가리키지 않는다: $f"; return 1; }
  done
}
check "TASK-95#3 코드 변경 몫은 이 카드 밖 draft·카드 S8-3·S11-1~S11-3 으로 열려 있고 각각 decision-13 을 가리킨다" t95_drafts

echo "conventions: $passes passed, $failures failed"
[ "$failures" -eq 0 ]

# ======== 노트 ========
# 1 area_techs
#   설명: 문서가 다룰 기술을 사람이 적지 않고 저장소에서 뽑는다 — 추적 파일에 *.sh 가 있으면 Bash, Makefile 이 있으면 Makefile.
#   백엔드(TASK-85)는 추적 파일(*.java·*.gradle.kts)과, be_decls 가 backend/build.gradle.kts 에서 뽑은 선언 좌표를 be_classify 로 옮긴 이름이다.
# 2 be_decls
#   설명: plugins 블록의 id("…")·java·jacoco 와 implementation 같은 의존성 줄만, 줄 첫머리(빈칸 뒤)에서 맞춰 뽑는다 — 주석 줄은 // 로 시작해 걸리지 않는다.
#   be_classify 는 좌표를 소절 이름으로 옮기고, 소절 없이 두는 품질 도구(jacoco·sonarqube·pitest)와 라이브러리 API(AWS SDK·shedlock 등)는
#   '제외' 로 적는다. 모르는 좌표는 '미분류' 라 t85_all_classified 가 실패한다 — 새 의존성을 더한 사람이 소절을 쓰거나 제외 이유를 정한다.
#   한계: 버전 카탈로그(alias(libs…))로 옮기면 좌표가 이 파일에 없으니 이 함수를 같이 고친다(t85_all_classified 의 줄 수 하한이 그때 깨진다).
#   프론트(TASK-86)는 fe_decls 가 frontend/package.json 의 dependencies·devDependencies 이름을 뽑고 fe_classify 가 소절·제외로 옮긴다
#   (scripts 의 이름은 뽑지 않는다). 모르는 패키지는 '미분류' 라 t86_all_classified 가 실패한다. 인프라(TASK-87)는 infra_files 가 추적한
#   Terraform·HCL·tfvars·YAML(backlog/ 빼고)·Dockerfile·Containerfile 경로를 뽑고 infra_classify 가 경로 꼴로(Compose·Dockerfile 은 디렉터리가 아니라 파일 이름으로) 소절·제외를 정한다 — 모르는 YAML 은
#   '미분류' 라 t87_all_classified 가 실패한다(새 설정 파일을 더한 사람이 소절이나 제외를 정한다). @tailwindcss/*·@testing-library/*·@stryker-mutator/*·
#   @vitest/coverage-* 는 묶음 이름으로 받는다(백엔드 org.testcontainers:* 와 같은 정책) — 같은 묶음의 새 패키지는 실패 없이 그 소절로 가니, 다른 기술이면 갈래를 따로 둔다. 인프라 카드(TASK-87)가 case 갈래를 더한다.
# 3 conv_lint
#   설명: doc-5 의 표 형식(ID·갈래·규칙·출처·등급·확인·검사)을 기계로 본다. 규칙 내용이 맞는지는 독립 리뷰(DoD)의 몫이고, 여기서는 빈 칸·
#   https 출처·등급과 기술별 허용 주소(TECH_SOURCES)·'날짜 · 버전'·갈래 이름·ID 중복·근거 링크가 저장소 안 실제 파일인지만 본다.
#   검사 칸 첫머리(CHECK_STARTS)는 영역을 가리지 않는다 — 'ESLint ' 는 프론트(TASK-86), 'terraform '·'kubeconform'·'actionlint' 는 인프라(TASK-87)를 위해 더했고,
#   다른 영역 행에 적어도 형식으로는 통과한다.
# 4 gap_lint
#   설명: 격차 문서(docs/refactor-gap.md)의 영역 절(셸·Make TASK-88, 백엔드 TASK-89, 프론트 TASK-90, 인프라 TASK-91)을 본다 — 격차 행이 관례 문서 규칙과 같은 ID·같은 순서로 1:1 인지, 격차 칸이
#   '<수> <단위>' 나 '격차 없음' 인지, 잰 방법이 백틱 명령·'명령 M-n'(그 소절과 bash 블록이 있어야)·'표본:'(파일이 있어야)인지,
#   후보 칸과 단위 표의 규칙 칸이 서로를 가리키는지, 단위 ID 가 그 영역 머리글(AREA_UNITS: 셸·Make S, 백엔드 B, 프론트 F, 인프라 I) + 수인지, 단위마다
#   파일 수 1~10·그 영역이 받는 경로의 있는 테스트 파일(셸·Make 는 scripts/test/*_test.sh 만, 백엔드는 Java 테스트도, 프론트는 vitest·Playwright 테스트도, 인프라는 infra/**/tests/*.tftest.hcl 도)·위험·우선순위가 있는지,
#   도구 제안이 Why·How·Verify·Limit 표인지(표가 있으면 '없음' 줄이 있어도 표를 본다), 잰 명령이 읽기 도구로 시작하는지, 가리키지 않는 M-n 블록이 없는지.
#   규칙 ID 는 머리글에 숫자가 들어도(K8-1) 읽는다 — TASK-91 전에는 [A-Z]+ 라 Kubernetes 규칙이 격차 1:1 과 부딪히는 관례 표에서 보이지 않았다.
#   한계: 명령을 돌려 수가 맞는지(도구 판이 달라 make test 에서 재현되지 않는 것이 있다), 칸 글에 알맹이가 있는지는 보지 않는다 — 독립 리뷰의 몫.
# 5 t84_bites
#   설명: 검사기가 늘 통과하는 가짜 녹색이 아닌지, 진짜 문서를 sed 로 한 군데 망가뜨린 사본에 돌려 기대한 오류가 나오는지 본다.
#   사본은 임시 디렉터리의 docs/ 에 두고 bad_copy_dir 가 그 둘레에 저장소 최상위 항목(.github 같은 점 항목 포함)과 docs/* 를 심볼릭 링크로 깔아 상대 링크의 기준을 맞춘다
#   (TASK-86 리뷰 전에는 backlog 만 걸어 frontend.md 같은 근거 링크가 사본에서 늘 '없다' 로 잡혔다 — 손대지 않은 사본이 통과하는지 copy_passes 가 대조한다).
#   sed 식이 아무것도 바꾸지 못하면(문서 모양이 바뀌어 표본이 빗나가면) 그것도 실패로 친다.
# 6 t88_bites
#   설명: t84_bites 와 같은 방식으로 격차 문서 사본을 한 군데 망가뜨려 기대한 오류가 나오는지 본다. 관례 문서는 진짜를 쓴다.
# 7 t85_bites
#   설명: t84_bites 를 그대로 쓰되 영역·기술 목록만 백엔드로 바꾼다. bash 의 local 은 부른 함수에도 보이므로(동적 범위) t84_bites 가 이 값을 읽는다.
#   셸·Make 절에도 같은 이름의 소절('저장소 결정과 부딪히는 관례')이 있어, 그 소절을 지우는 식은 '## 백엔드' 뒤의 것만 겨눈다.
# 8 no_quality_plugin
#   설명: TASK-89#3 은 새 도구를 제안만 하고 저장소에 들이지 않는다 — 설정 파일 이름(BE_TOOL_CONFIGS)과 함께, 빌드 파일에 Checkstyle·PMD 코어 플러그인
#   (맨 이름·백틱 이름·id("…") 줄, 줄 끝 주석이나 설정 블록이 붙어도)·SpotBugs·Error Prone·Spotless 플러그인 id·error_prone_core 의존성이 없는지 본다.
#   주석 줄(// …)은 뺀다. 설정 파일 이름에는 Checkstyle 내장 설정을 꺼내 둔 것(google_checks.xml 등)·PMD ruleset·init 스크립트도 든다.
#   한계: 다른 빌드 파일이나 init 스크립트로 들인 도구는 보지 않는다.
# 9 no_fe_tool_dep
#   설명: TASK-90#3 도 도구를 제안만 한다 — 설정 파일 이름(FE_TOOL_CONFIGS: prettier 설정·옛 .eslintrc)과 함께, package.json 의 dependencies·devDependencies
#   (fe_decls — scripts 이름은 보지 않는다)에 제안한 패키지(prettier·prettier-plugin-tailwindcss·@tanstack/eslint-plugin-query·eslint-plugin-testing-library)가
#   이름 그대로(-x) 없는지, Prettier·옛 ESLint 가 설정으로 읽는 최상위 키(prettier·eslintConfig)가 없는지 본다.
#   한계: npx 로 임시 실행한 흔적이나 전역 설치, eslint.config.mjs 안에서 더한 플러그인은 보지 않는다(플러그인을 쓰려면 의존성이 들어 이 검사가 대신 잡는다).
#   인프라(TASK-91#3)는 설정 파일 이름(IN_TOOL_CONFIGS: .tflint.hcl·hadolint·zizmor 설정)만 본다 — 셋 다 실행 파일·Python 도구라 저장소에 의존성 목록이 없다.
# 10 s3_decision
#   설명: TASK-94(단위 S3)가 유저 선택으로 남긴 decision-12(셸 파일 모양)가 두 문서에 반영됐는지 본다 — 관례 문서 셸 절의 "저장소 결정과 부딪히는 관례" 표에
#   SH-1·SH-2·SH-4·SH-24 행이 하나씩 있고 실제 있는 decision-12 파일을 가리키는지, "결정 문서 없이" 목록에서 그 넷이 빠졌는지, 격차 문서의 SH-1·SH-2·SH-4 가
#   "격차 없음(저장소 결정 decision-12 …)"·후보 없음이고 SH-24 는 160 자 기준 격차·후보 S10-1~S10-4 인지, 단위 표에 S3 이 남지 않았는지, 셸 절 명령 M-7 이 160 자로 재는지.
#   표 구역만 본다 — 규칙 표의 '| SH-1 |' 행과 'SH-2' 가 'SH-24' 에 맞는 것을 피한다. 역방향 사본 여섯 개(행 빠짐·목록 되살림 둘 — 괄호 있는 꼴·없는 꼴 · 격차 되돌림·후보 S3·80 자 명령)가 모두 걸려야 한다.
#   한계: 결정 문서의 본문(이유)이 맞는지는 보지 않는다 — 사람이 읽는다.
# 11 s4_decision
#   설명: TASK-95(단위 S4)가 유저 선택으로 남긴 decision-13(셸 구조)이 두 문서에 반영됐는지 본다 — 관례 문서 셸 절 부딪힘 표에 SH-6·SH-7·SH-8·SH-9·SH-10·SH-16
#   행이 하나씩 있고 실제 있는 decision-13 파일을 가리키는지(SH-6 은 TASK-68 행에 덧붙였다), "결정 문서 없이" 목록에서 빠졌는지, 격차 문서의 SH-9·SH-16 이 격차 없음(결정)이고
#   SH-6 은 실행·라이브러리 함수·후보 S11-1~3, SH-7·SH-8 은 실행 스크립트·후보 S8-1·S8-2, SH-10 은 후보 S8-1~3(남은 것)인지, 잰 명령(M-1·M-2·SH-8·SH-10 칸)이
#   결정이 뺀 라이브러리·테스트를 거르는지, 단위 표에 S4 가 남지 않았는지. 역방향 사본 11 개(행·링크 빠짐, 목록 되살림, SH-9 되돌림, 후보 S4 둘, 명령 거르기 빠짐 넷 — SH-8·SH-10 칸·M-1·M-2, S4 행 되살림)는 heredoc 을 따옴표로 막아('EOF') 정규식의 \ 를 그대로 넘기고, 첫 칸 DOC·GAP 을 함수 안에서 문서로 바꾼다.
#   한계: 결정 문서의 본문(이유)이 맞는지, 잰 수가 맞는지는 보지 않는다 — 사람과 독립 리뷰가 다시 돌려 본다.
