#!/usr/bin/env bash
set -euo pipefail

DOMAIN="${1:-}"
EXTRA="${2:-}"
[[ -n "$DOMAIN" ]] || { echo "사용법: sudo ./scripts/server-setup.sh 도메인 [추가도메인]   예) sudo ./scripts/server-setup.sh korlink.biz www.korlink.biz" >&2; exit 64; }
[[ "$(id -u)" == "0" ]] || { echo "sudo 로 실행해 주세요." >&2; exit 1; }
. /etc/os-release
[[ "$ID" == "ubuntu" ]] || { echo "Ubuntu 22.04 또는 24.04 에서 실행해 주세요. 현재: $PRETTY_NAME" >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y ca-certificates curl python3 openssl ufw nginx certbot python3-certbot-nginx docker.io docker-buildx docker-compose-v2
systemctl enable --now docker nginx
if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != "root" ]]; then usermod -aG docker "$SUDO_USER"; fi

MEM_MB="$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)"
if (( MEM_MB < 7500 )) && [[ -z "$(swapon --noheadings --show)" ]]; then
  fallocate -l 4G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

cat > /etc/nginx/sites-available/korlink.conf <<NGINX
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN $EXTRA;

    client_max_body_size 64m;

    location / {
        proxy_pass http://127.0.0.1:3020;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_read_timeout 600s;
    }
}
NGINX
ln -sfn /etc/nginx/sites-available/korlink.conf /etc/nginx/sites-enabled/korlink.conf
nginx -t
systemctl reload nginx

SSH_PORTS="$(sshd -T 2>/dev/null | awk '$1 == "port" {print $2}' || true)"
for port in ${SSH_PORTS:-22}; do ufw allow "$port/tcp"; done
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

echo
echo "서버 준비가 끝났습니다. 로그아웃했다가 다시 접속한 뒤(docker 권한 적용) 다음 단계로 진행해 주세요."
