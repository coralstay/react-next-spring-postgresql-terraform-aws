#!/usr/bin/env bash
# ---
# title: _hosts
# description: 맥 /etc/hosts 의 board.local 이 개발 VM IP 를 가리키는지 보고, 없거나 다르면 사람이 직접 칠 정확한 수정 명령을 안내하는 함수(파일은 고치지 않는다)
# authors: [coralstay]
# license: AGPL-3.0-only
# status: draft
# created_date: '2026-11-29'
# updated_date: '2026-11-29'
# ---
# [설계 메모] 맥 브라우저 접근 (TASK-36#10). 포트 포워딩 없이 맥 브라우저가 http://board.local → VM IP:80(k3s ServiceLB → Traefik)로 간다.
# 이름 하나(board.local)만 맥 /etc/hosts 에 둔다(유저 결정 2026-10-29, doc-4). 이 파일은 읽기만 한다 — 관리자 권한이 필요한 수정은
# 사람이 직접 한다. 그래서 안내 명령(관리자 권한 포함)은 scripts/_vm.sh·vm.sh 가 아니라 여기에만 있다(TASK-64#B1: 그 두 파일에는
# 맥 권한 명령을 쓰지 않는다).
#   hosts_board_ip                 HOSTS_FILE(기본 /etc/hosts)에서 board.local 을 가리키는 IP(마지막 줄). 없으면 빈 값
#   hosts_fix_cmd <IP>             board.local 줄을 지우고 "<IP> board.local" 한 줄을 더하는 명령(그대로 붙여 넣는다)
#   hosts_check <IP>               같으면 0(한 줄 확인), 없거나 다르면 이유와 hosts_fix_cmd·캐시 비우기 명령을 출력하고 1.
#                                  안내는 WARNING 이 아니라 '==> [hosts]' 로 낸다 — 이름은 선택(포트 포워딩·VM IP 로도 된다)이고 호출자는 실패하지 않는다
# 쓰는 곳: make vm-start·vm-status(scripts/vm.sh), make k8s-up·k8s-status·k8s-smoke(scripts/k8s.sh, 맥에서).

BOARD_HOST="board.local"
HOSTS_FILE="${HOSTS_FILE:-/etc/hosts}"

hosts_board_ip() {  # ---- 1
  awk -v h="$BOARD_HOST" '
    { sub(/#.*/, "") }
    NF >= 2 { for (i = 2; i <= NF; i++) if ($i == h) ip = $1 }
    END { print ip }' "$HOSTS_FILE" 2>/dev/null
}

hosts_fix_cmd() {  # ---- 2
  printf "sudo sh -c \"sed -i '' -E '/[[:space:]]board\\\\.local([[:space:]]|\$)/d' /etc/hosts && echo '%s board.local' >> /etc/hosts\"" "$1"
}

hosts_check() {
  local ip="$1" cur
  [ -n "$ip" ] || { echo "==> [hosts] VM IP 를 몰라 맥 /etc/hosts 의 $BOARD_HOST 를 확인하지 못했다(make vm-status)" >&2; return 1; }
  cur="$(hosts_board_ip)"
  if [ "$cur" = "$ip" ]; then
    echo "==> 맥 브라우저: http://$BOARD_HOST ($HOSTS_FILE: $BOARD_HOST → $ip)" >&2
    return 0
  fi
  if [ -z "$cur" ]; then
    echo "==> [hosts] 맥 $HOSTS_FILE 에 $BOARD_HOST 가 없다 — 브라우저로 http://$BOARD_HOST 에 가려면 한 번 직접 넣는다(VM IP $ip)." >&2
  else
    echo "==> [hosts] 맥 $HOSTS_FILE 의 $BOARD_HOST 가 $cur 를 가리키는데 VM IP 는 $ip 다(VM IP 가 바뀌었다) — 직접 고친다." >&2
  fi
  cat >&2 <<EOF
  이 스크립트는 $HOSTS_FILE 을 고치지 않는다(관리자 권한 — 사람이 직접). 아래 두 줄을 그대로 붙여 넣는다:
    $(hosts_fix_cmd "$ip")
    sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
EOF
  return 1
}

# ======== 노트 ========
# 1 hosts_board_ip
#   설명: 주석(#)을 떼고 둘째 칸부터 이름을 본다. 한 줄에 이름이 여럿이어도 찾는다. board.local 이 여러 줄이면 마지막 줄의 IP 다.
# 2 hosts_fix_cmd
#   설명: board.local 이 이름 칸에 있는 줄을 모두 지우고 한 줄만 더한다 — 다시 돌려도 한 줄이다. macOS sed(-i '')·ERE(-E) 문법이다.
#   맥의 .local 은 mDNS 이름이라, 고친 뒤 DNS 캐시를 비워야 바로 반영된다(안내 둘째 줄).
