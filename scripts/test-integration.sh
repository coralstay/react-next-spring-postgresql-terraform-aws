#!/usr/bin/env bash
# ---
# title: test-integration
# description: 맥이면 개발 VM 으로 넘기고, 떠 있는 k3s 는 멈추고 SonarQube 가 떠 있으면 거부한 뒤 Testcontainers 백엔드 통합 층(JUnit 태그 integration)만 돌리는 스크립트(make test-integration)
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-06'
# updated_date: '2026-12-08'
# ---
# [설계 메모]
# 통합 테스트 (TASK-36#6): Testcontainers(PostgreSQL·MinIO)를 쓰는 백엔드 테스트만 돌린다. make test-integration 이 부른다.
# 시작할 때 VM 안 k3s 가 떠 있으면 멈추고 출력한다 — 5GB VM 에서 k3s 와 Testcontainers 를 같이 띄우지 않는다(make test 도 같다).
# TASK-71#2 통합 층만 돈다: @IntegrationTest 메타 애너테이션이 단 @Tag("integration") 클래스(전체 기동 + Testcontainers). 단위·슬라이스는
# make test-unit·test-slice(scripts/test-layer.sh), 전체는 make test 다. 층 나누기는 docs/test-boundaries.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# TASK-64#5 맥이면 사전 검사 후 Rocky 개발 VM 안에서 돈다(scripts/_vm.sh)
# shellcheck source=scripts/_vm.sh
source "$ROOT/scripts/_vm.sh"
vm_proxy_if_mac "make test-integration"

"$ROOT/scripts/k8s.sh" stop-if-running "make test-integration"
# TASK-67#2 SonarQube 가 떠 있으면 거부한다(B1 — 5GB VM 에서 같이 띄우지 않는다). 커밋 훅의 make test 에도 적용된다
"$ROOT/scripts/sonar.sh" refuse-if-running "make test-integration"

echo "==> backend (Testcontainers)"
(cd "$ROOT/backend" && ./gradlew test -PtestLayer=integration --console=plain)
