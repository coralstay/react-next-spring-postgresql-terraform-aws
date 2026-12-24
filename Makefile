# repo 루트의 .env(example.env 를 복사)는 로컬 실행 타깃(dev-db, dev-storage, dev-db-down, backend-run, frontend-dev, k8s-up, k8s-profile)의
# 레시피 안에서만 읽는다(TASK-35#4, OPS-41). 전역으로 include·export 하지 않는다 — 배포(deploy*, put-secrets, tf-outputs)·smoke·
# test·e2e 에 로컬 값(AWS_PROFILE, DRY_RUN 같은)이 섞이거나, 명령줄·환경변수로 준 DRY_RUN=1 을 덮지 않게. 없으면 기본값을 쓴다.
# 로컬 실행 타깃에서도 이미 정의된 변수(환경변수, make 명령줄 변수)는 덮지 않는다 — make dev-db POSTGRES_PORT=5433 이 파일 값보다 우선한다
# (scripts/local-env.sh: 정의되지 않은 키만 export 문으로 출력). 셸 문법으로 읽으므로 값에 공백·특수문자가 있으면 따옴표로 감싸고,
# 문법 오류면 타깃이 실패한다. compose(podman compose 의 docker-compose 공급자)는 같은 디렉터리의 .env 를 스스로도 읽지만 셸 환경변수가 우선한다.
LOCAL_ENV = local_env="$$(./scripts/local-env.sh .env)" && eval "$$local_env" &&

.PHONY: help test test-unit test-slice test-integration test-contract contract-update test-e2e test-nfr test-platform test-mutation test-coverage vm-create vm-start vm-stop vm-status vm-ssh vm-authorize k8s-up k8s-profile k8s-smoke k8s-stop k8s-down k8s-status dev-db dev-storage dev-db-down backend-run backend-test backend-build frontend-install frontend-dev frontend-test frontend-build \
	deploy deploy-backend deploy-frontend put-secrets tf-outputs smoke e2e diagrams cost cost-diff sonar-up sonar-down sonar-status sonar-scan

help: ## 타깃 목록
	@grep -E '^[a-zA-Z_-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  %-18s %s\n", $$1, $$2}'

test: ## 리포·k8s 매니페스트·Terraform·백엔드·프론트 테스트 일괄 실행 (떠 있는 k3s 는 먼저 멈춘다)
	./scripts/test.sh

# --- 테스트 피라미드 계층 (TASK-71, docs/test-boundaries.md). make test 는 커밋 훅이 부르는 기존 전체 집합 그대로다(TASK-71#B1 — 무거운 층을 더하지 않는다).
# 층 타깃은 그 층만 돈다: 백엔드는 JUnit 태그(-PtestLayer), 프론트는 vitest 프로젝트(unit·slice). 맥이면 VM 안에서 돈다(vm_proxy_if_mac).
# 아직 테스트가 없는 층(contract·nfr·platform·mutation)은 담당 카드를 알리고 0 으로 끝난다.
test-unit: ## 단위 층만: 백엔드 태그 없는 JUnit(스프링·컨테이너 없음) + 프론트 vitest unit(lib·hooks)
	./scripts/test-layer.sh unit

test-slice: ## 슬라이스 층만: 백엔드 @Tag("slice")(부분 컨텍스트·stub 서버) + 프론트 vitest slice(페이지·컴포넌트 렌더 + MSW)
	./scripts/test-layer.sh slice

test-integration: ## 통합 층만: 백엔드 @Tag("integration")(@IntegrationTest — 전체 기동 + Testcontainers PostgreSQL·MinIO) (떠 있는 k3s 는 먼저 멈춘다)
	./scripts/test-integration.sh

test-contract: ## 계약 층(백엔드↔프론트 API, TASK-73): 백엔드 @Tag("contract")(스펙 생성·contract/openapi.json 비교·오류 코드 스캔) + 프론트 vitest 전체(생성 타입·오류 매핑·모든 MSW 모의·요청의 스펙 검사)
	./scripts/test-layer.sh contract

contract-update: ## API 계약 파일 다시 만들기: contract/openapi.json(백엔드) + frontend/src/lib/api-schema.gen.ts(openapi-typescript) — 맥이면 VM 에서 만들어 가져온다
	./scripts/contract.sh update

test-e2e: ## E2E 층 = make e2e (Playwright, 로컬 스택, 느림). E2E_ARGS 로 인자 전달
	./scripts/e2e.sh $(E2E_ARGS)

test-nfr: ## 비기능 층(부하·DAST·배포 후 확인) — 아직 없음(TASK-77)
	./scripts/test-layer.sh nfr

test-platform: ## 플랫폼 실측 층(이미지 기동·k3s 스모크) — 아직 없음(TASK-76)
	./scripts/test-layer.sh platform

test-mutation: ## 변이 테스트(TASK-74): 백엔드 PIT(auth·security·글·첨부 서비스, 단위 층) + 프론트 Stryker(핵심 lib 7개) — 변이 점수 출력, 하한 미만이면 실패. 무거워서 make test 에 없다
	./scripts/test-layer.sh mutation

test-coverage: ## 커버리지 하한 강제: 백엔드 JaCoCo LINE·BRANCH + 프론트 vitest thresholds (Sonar CI 게이트와 같은 값, 전체 테스트를 돈다)
	./scripts/test-layer.sh coverage

# --- 로컬 k3s 플랫폼 (TASK-36, README 로컬 k8s). k3s 는 Rocky 개발 VM 안 systemd 서비스다(부팅 때 켜지지 않는다). 모든 타깃이
# scripts/k8s.sh 를 거치고(맥이면 VM 안에서 돈다), 띄우거나 쓰는 타깃(up·profile·smoke)은 같은 사전 검사(VM 메모리·Testcontainers·SonarQube·
# 프로필 예산 deploy/k8s/budgets.txt)를 먼저 지난다. FORCE=1 은 예산 검사만 넘긴다.
PROFILES ?=

k8s-up: ## VM 안 k3s 시작(없으면 고정 버전 설치) + 프로필(기본 core: Postgres·MinIO·backend). PROFILES=core,... FORCE=1 SKIP_BUILD=1
	$(LOCAL_ENV) PROFILES="$(PROFILES)" ./scripts/k8s.sh up

k8s-profile: ## 켤 프로필만 남기고 나머지는 리소스·PVC 삭제(메모리 회수): make k8s-profile PROFILES=core
	$(LOCAL_ENV) PROFILES="$(PROFILES)" ./scripts/k8s.sh profile

k8s-smoke: ## VM 안에서 ServiceLB + Traefik 으로 /api/actuator/health 가 UP 인지 (Host: board.local, 맥에서는 맥에서도)
	./scripts/k8s.sh smoke

k8s-stop: ## k3s 정지(k3s-killall — 데이터 유지, 메모리 회수)
	./scripts/k8s.sh stop

k8s-down: ## k3s 삭제(k3s-uninstall — 데이터까지)
	./scripts/k8s.sh down

k8s-status: ## k3s 상태·켜진 프로필·pod·VM 메모리
	./scripts/k8s.sh status

# --- 로컬 DB·저장소 (TASK-36#9). 맥에는 컨테이너 런타임이 없다 — 맥이면 Rocky 개발 VM 안 podman compose 로 돌고 포트는 VM IP 에 열린다.
# backend-run 은 env 파일 다음에 dev-stack.sh host-env 를 읽어, localhost 로 적힌 DB·MinIO 주소를 VM IP 로 바꿔 붙는다(맥에서만)
DEV_HOST_ENV = dev_host_env="$$(./scripts/dev-stack.sh host-env)" && eval "$$dev_host_env" &&

dev-db: ## 로컬 PostgreSQL 기동 (맥이면 VM 안 podman compose, <VM IP>:5432)
	$(LOCAL_ENV) ./scripts/dev-stack.sh db

dev-storage: ## 로컬 첨부 저장소 MinIO 기동 + 버킷 준비 (맥이면 VM 안, http://<VM IP>:9000, 콘솔 :9001)
	$(LOCAL_ENV) ./scripts/dev-stack.sh storage

dev-db-down: ## 로컬 PostgreSQL·MinIO 중지 (맥이면 VM 안)
	$(LOCAL_ENV) ./scripts/dev-stack.sh down

backend-run: ## 백엔드 실행 (http://localhost:8080/api, 맥이면 VM 의 DB·MinIO 에 붙는다)
	$(LOCAL_ENV) $(DEV_HOST_ENV) cd backend && ./gradlew bootRun

# gradle test·build 는 Testcontainers 를 띄운다 — 떠 있는 k3s 를 먼저 멈춘다(TASK-36#6, 5GB VM)
# TASK-64#5 맥에는 컨테이너 런타임이 없다 — 맥이면 사전 검사 후 Rocky 개발 VM 안에서 같은 타깃을 돌린다(scripts/vm.sh run)
backend-test: ## 백엔드 테스트 (맥이면 VM 안에서, 떠 있는 k3s 는 먼저 멈춘다)
	@if ./scripts/vm.sh on-mac; then ./scripts/vm.sh run make backend-test; else \
	  ./scripts/k8s.sh stop-if-running "make backend-test" && \
	  ./scripts/sonar.sh refuse-if-running "make backend-test" && \
	  cd backend && ./gradlew test; fi

backend-build: ## 백엔드 빌드 (bootJar, 테스트 포함 — 맥이면 VM 안에서, 떠 있는 k3s 는 먼저 멈춘다)
	@if ./scripts/vm.sh on-mac; then ./scripts/vm.sh run make backend-build; else \
	  ./scripts/k8s.sh stop-if-running "make backend-build" && \
	  ./scripts/sonar.sh refuse-if-running "make backend-build" && \
	  cd backend && ./gradlew build; fi

# --- Rocky 개발 VM (TASK-64, README 로컬 개발 환경). 맥의 make test·test-integration·backend-test·backend-build 는 이 VM 안에서 돈다.
vm-create: ## Rocky 9 개발 VM(UTM board-rocky9.8-5.14.0-687.10.1-claude, ssh board-rocky9.8, 5GB·CPU 4·40GB, 저장소 → /repo) 만들기. UTM 자동화 허용 창이 한 번 뜬다
	./scripts/vm.sh create

vm-start: ## 개발 VM 켜기 + ssh 설정(~/.ssh/config.d/board-rocky9.8) 갱신 + 게스트 hostname 확인
	./scripts/vm.sh start

vm-stop: ## 개발 VM 끄기(게스트 정상 종료, 메모리 회수)
	./scripts/vm.sh stop

vm-status: ## 개발 VM 상태·IP·메모리(VM·맥)
	./scripts/vm.sh status

vm-ssh: ## 개발 VM 에 ssh (꺼져 있으면 make vm-start 안내)
	./scripts/vm.sh ssh

vm-authorize: ## 기존 VM 에 enclave-ssh-queue 공개키(~/.ssh/enclave_ssh_queue_ai_claude_code.pub)를 넣고 BatchMode 확인(필요하면 맥 터미널에서 옛 키 암호 1회). DROP_OLD=1 이면 확인 뒤 옛 파일 키 줄 제거
	./scripts/vm.sh authorize $(if $(filter 1,$(DROP_OLD)),--drop-old)

frontend-install: ## 프론트 의존성 설치 (npm ci. frontend-* 타깃은 lock 이 바뀌었을 때만 자동으로 한다)
	./scripts/frontend-deps.sh --force

frontend-dev: ## 프론트 개발 서버 (http://localhost:3000)
	./scripts/frontend-deps.sh
	$(LOCAL_ENV) cd frontend && npm run dev

frontend-test: ## 프론트 테스트
	./scripts/frontend-deps.sh
	cd frontend && npm test

frontend-build: ## 프론트 정적 export (frontend/out)
	./scripts/frontend-deps.sh
	cd frontend && npm run build

diagrams: ## diagrams/*.dot → docs/diagrams/*.svg 렌더 + 문서의 <!--dot:이름--> 블록 갱신 (graphviz 필요)
	python3 scripts/build-diagrams.py

# --- 비용 추정 (TASK-66, README 비용 추정). Infracost(infracost.yml). 맥이면 VM 안에서 돈다. API 키가 없으면 경고 후 건너뛴다
# 상한: COST_LIMIT > COST_LIMIT_USD(환경변수) > 30(cost-guard 기본). 맥에서는 환경변수가 VM 으로 넘어가지 않아 make 가 인자로 넘긴다
COST_LIMIT ?=
COST_BASE ?= main

cost: ## Terraform 월 비용 추정(infra/platform·비교용 infra/main) + 상한 검사(COST_LIMIT > COST_LIMIT_USD > 30 USD)
	./scripts/cost.sh breakdown $(or $(COST_LIMIT),$(COST_LIMIT_USD))

cost-diff: ## 기준 브랜치(COST_BASE, 기본 main) 대비 월 비용 차이
	./scripts/cost.sh diff $(COST_BASE)

# --- SonarQube (TASK-67, README 코드 품질). Rocky 개발 VM 안 Podman 에 단독으로 띄운다(k3s·make test 와 동시에 띄우지 않는다).
# 맥이면 VM 안에서 돈다. 접속 http://<VM IP>:9000 (make sonar-status 가 주소를 보여 준다)
PURGE ?=

sonar-up: ## SonarQube 기동(VM Podman, 단독 모드) → http://<VM IP>:9000
	./scripts/sonar.sh up

sonar-down: ## SonarQube 내리기(메모리 회수, 분석 이력은 남는다). PURGE=1 이면 볼륨·VM 설정까지 지운다
	./scripts/sonar.sh down $(if $(filter 1,$(PURGE)),--purge)

sonar-status: ## SonarQube 실행 여부·접속 주소·메모리
	./scripts/sonar.sh status

sonar-scan: ## 분석: 백엔드(gradle JaCoCo)·프론트(vitest lcov + 스캐너 컨테이너) → 품질 게이트 실패면 non-zero (sonar-up 먼저)
	./scripts/sonar.sh scan

e2e: ## Playwright E2E: 로컬 스택(compose·백엔드·next dev)을 띄워 chromium 시나리오 실행 후 정리 (맥이면 모두 VM 안, 느림, make test 에 없음, 떠 있는 k3s 는 먼저 멈춘다). E2E_ARGS 로 인자 전달
	./scripts/e2e.sh $(E2E_ARGS)

# --- 배포 (TASK-17). CI(deploy.yml)와 같은 스크립트를 쓴다. 대상 값은 terraform output(infra/main)에서 읽는다(scripts/tf-outputs.sh).
# DRY_RUN=1 이면 aws·docker 명령을 출력만 한다. 예: make deploy DRY_RUN=1
TF_OUTPUTS := ./scripts/tf-outputs.sh --
SECRETS_FILE ?= deploy/secrets.local.txt
PUT_SECRETS_FLAGS ?=

deploy: deploy-backend deploy-frontend ## 운영 배포: 백엔드 이미지 → EC2 → 프론트 (CI 와 같은 스크립트)

deploy-backend: ## 백엔드 이미지 빌드·ECR push(arm64) + EC2 배포(SSM, 헬스·롤백)
	$(TF_OUTPUTS) ./scripts/build-backend.sh
	$(TF_OUTPUTS) ./scripts/deploy-backend.sh

deploy-frontend: ## 프론트 빌드 + S3 sync + CloudFront invalidation
	$(TF_OUTPUTS) ./scripts/deploy-frontend.sh

put-secrets: ## SSM /board/prod 에 앱 env 넣기 (SECRETS_FILE=deploy/secrets.local.txt, 처음엔 PUT_SECRETS_FLAGS=--generate-missing)
	./scripts/put-secrets.sh $(PUT_SECRETS_FLAGS) $(SECRETS_FILE)

tf-outputs: ## 배포 대상 값(terraform output) 보기
	./scripts/tf-outputs.sh

smoke: ## 배포 스모크(읽기 전용): SMOKE_BASE_URL=https://<cloudfront> make smoke (없으면 SKIP)
	./scripts/test/smoke_test.sh
