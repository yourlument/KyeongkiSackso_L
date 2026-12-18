#!/usr/bin/env bash
set -euo pipefail

EMAIL="${1:-}"
shift || true
[[ -n "$EMAIL" && $# -ge 1 ]] || { echo "사용법: sudo ./scripts/ssl-setup.sh 이메일 도메인 [추가도메인]" >&2; exit 64; }
[[ "$(id -u)" == "0" ]] || { echo "sudo 로 실행해 주세요." >&2; exit 1; }
args=()
for domain in "$@"; do args+=(-d "$domain"); done
certbot --nginx --non-interactive --agree-tos --redirect -m "$EMAIL" "${args[@]}"
certbot renew --dry-run
systemctl list-timers certbot.timer --no-pager
