#!/usr/bin/env bash
# ---
# title: dev-stack
# description: make dev-db·dev-storage·dev-db-down 진입점 — 맥이면 개발 VM 으로 넘겨 VM 안 podman compose 로 PostgreSQL·MinIO(버킷 준비)를 띄우거나 내리고 VM IP 를 알리며, host-env 는 맥의 backend-run 이 localhost 로 적힌 DB·MinIO 주소를 VM IP 로 바꿔 붙게 export 문을 낸다
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-29'
# updated_date: '2027-01-01'
# ---
# [설계 메모] 로컬 개발 DB·저장소 (TASK-36#9, 유저 결정 2026-10-25). 맥에는 컨테이너 런타임이 없다 — compose 는 Rocky 개발 VM 안 Podman 에서 돈다.
#   db        PostgreSQL(docker-compose.yml 의 postgres) 기동, healthy 까지 기다림
#   storage   MinIO 기동 + 버킷 준비(minio-init 1회)
#   down      둘 다 내림(볼륨은 남는다)
#   host-env  (맥) VM 이 켜져 있으면 DB_URL·UPLOADS_ENDPOINT·UPLOADS_PUBLIC_BASE_PATH 의 localhost·127.0.0.1 을 VM IP 로 바꾼 export 문.
#             DB_URL 이 없으면 기본(jdbc:postgresql://localhost:<POSTGRES_PORT>/<POSTGRES_DB>)을 바꿔 낸다. 다른 주소·리눅스는 아무것도 내지 않는다.
#             make backend-run 이 env 파일(local_env) 다음에 eval 한다 — 맥의 백엔드가 VM 의 PostgreSQL·MinIO 에 붙는다.
# 맥에서 db·storage·down 은 vm_proxy_if_mac(VM 사전 검사·신원 확인·잠금·rsync)으로 VM 안 make dev-<…> 를 돌린다. 포트는 VM 의 모든 주소에
# 열린다(rootless Podman, VM 방화벽 없음) — 맥에서 <VM IP>:5432·:9000·:9001 로 닿는다. 비밀이 아닌 PASS_VARS 만 명령줄로 넘기고,
# 비밀값(POSTGRES_PASSWORD·MINIO_ROOT_PASSWORD)은 VM 의 env 파일(/repo/.env — rsync 가 보내지 않는다)이나 로컬 기본값을 쓴다.
# 테스트용 환경변수: VM_HOST_OS·UTMCTL(scripts/_vm.sh).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/_vm.sh
source "$ROOT/scripts/_vm.sh"

PASS_VARS=(POSTGRES_PORT POSTGRES_DB POSTGRES_USER MINIO_PORT MINIO_CONSOLE_PORT UPLOADS_BUCKET PUBLIC_BASE_URL)

compose() {  # ---- 1
  if command -v podman >/dev/null 2>&1; then podman compose -f "$ROOT/docker-compose.yml" "$@"
  else docker compose -f "$ROOT/docker-compose.yml" "$@"; fi
}

remote_cmd() {
  local v cmd="env"
  for v in "${PASS_VARS[@]}"; do
    [ -z "${!v:-}" ] || cmd+=" $v=$(vm_q "${!v}")"
  done
  printf '%s make %s' "$cmd" "$1"
}

to_vm_ip() {  # ---- 2
  local v="$1" ip="$2"
  case "$v" in
    *://localhost:* | *://localhost/* | *://127.0.0.1:* | *://127.0.0.1/*) v="${v/:\/\/localhost/:\/\/$ip}"; printf '%s' "${v/:\/\/127.0.0.1/:\/\/$ip}" ;;
    *) return 1 ;;
  esac
}

host_env() {
  vm_on_mac || return 0
  [ "$(vm_state)" = started ] || { vm_warn "VM 이 꺼져 있어 DB·MinIO 주소를 VM IP 로 바꾸지 못했다 — make vm-start → make dev-db"; return 0; }
  local ip v new
  ip="$(vm_ip)"; [ -n "$ip" ] || { vm_warn "VM IP 를 찾지 못했다(make vm-status)"; return 0; }
  : "${DB_URL:=jdbc:postgresql://localhost:${POSTGRES_PORT:-5432}/${POSTGRES_DB:-board}}"
  for v in DB_URL UPLOADS_ENDPOINT UPLOADS_PUBLIC_BASE_PATH; do
    [ -n "${!v:-}" ] || continue
    if new="$(to_vm_ip "${!v}" "$ip")"; then printf 'export %s=%s\n' "$v" "$(vm_q "$new")"; fi
  done
  vm_log "맥 백엔드 → VM $ip 의 PostgreSQL·MinIO (make dev-db·dev-storage 가 VM 안에서 띄운다)"
}

on_mac() {  # ---- 3
  local target="$1"
  ( vm_proxy_if_mac "$(remote_cmd "$target")" ) || exit $?
  [ "$target" = dev-db-down ] && exit 0
  local ip; ip="$(vm_ip)"
  vm_log "VM 안에서 떠 있다: PostgreSQL ${ip:-<VM IP>}:${POSTGRES_PORT:-5432} · MinIO http://${ip:-<VM IP>}:${MINIO_PORT:-9000} (콘솔 :${MINIO_CONSOLE_PORT:-9001}).
  맥의 make backend-run 은 env 파일의 localhost 주소를 이 IP 로 바꿔 붙는다(scripts/dev-stack.sh host-env)"
  exit 0
}

case "${1:-}" in
  db) vm_on_mac && on_mac dev-db
      compose up -d --wait postgres ;;
  storage) vm_on_mac && on_mac dev-storage
      compose up -d --wait minio
      compose run --rm minio-init ;;
  down) vm_on_mac && on_mac dev-db-down
      compose down ;;
  host-env) host_env ;;
  *) echo "사용: $0 db|storage|down|host-env" >&2; exit 2 ;;
esac

# ======== 노트 ========
# 1 compose
#   설명: VM 안은 podman compose(공급자는 install.sh 의 docker-compose 플러그인, Podman 사용자 소켓). podman 이 없는 리눅스(다른 개발 환경)는 docker compose.
#   compose 파일의 짧은 이미지 이름은 VM 의 registries.conf 가 푼다(사용자 셸 — 터미널이 없으면 이름이 모두 docker.io/… 여야 한다).
# 2 to_vm_ip <값> <IP>
#   설명: URL 의 호스트가 localhost·127.0.0.1 일 때만 VM IP 로 바꾼다. 사용자가 다른 주소(원격 DB 등)를 적었으면 그대로 둔다.
# 3 on_mac
#   설명: 하위 셸에서 VM 으로 넘긴다(vm_proxy_if_mac 은 끝에 exit 한다). VM 안 실패 코드는 그대로 내고, 성공하면 맥에서 닿을 주소를 알린다.
