#!/usr/bin/env bash

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT/.env.production"
STATE_DIR="$ROOT/.deploy"
BACKUP_DIR="$ROOT/backups"
cd "$ROOT"

log() { printf '\n[%s] %s\n' "$(date '+%H:%M:%S')" "$*"; }
die() { printf '\n오류: %s\n' "$*" >&2; exit 1; }

load_env() {
  [[ -f "$ENV_FILE" ]] || die ".env.production 이 없습니다. 먼저 ./scripts/env-init.sh 를 실행하거나 파일을 넣어 주세요."
  local values
  values="$(python3 - "$ENV_FILE" <<'PY'
import shlex
import sys
from urllib.parse import unquote, urlsplit

env = {}
for line in open(sys.argv[1], encoding="utf-8"):
    line = line.strip()
    if line and not line.startswith("#") and "=" in line:
        key, value = line.split("=", 1)
        value = value.strip()
        if len(value) > 1 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        env[key.strip()] = value
url = urlsplit(env.get("DATABASE_URL", ""))
if not (url.username and url.password and url.path.strip("/")):
    sys.exit("DATABASE_URL 형식이 올바르지 않습니다.")
out = {
    "DB_USER": unquote(url.username),
    "DB_PASSWORD": unquote(url.password),
    "DB_NAME": url.path.strip("/"),
    "DB_PORT": str(url.port or 5432),
    "DB_HOST": url.hostname or "",
    "APP_PORT": env.get("PORT") or "3020",
}
for key, value in out.items():
    print(f"export {key}={shlex.quote(value)}")
PY
)" || die ".env.production 의 DATABASE_URL 을 확인해 주세요."
  eval "$values"
  [[ "$DB_HOST" == "127.0.0.1" || "$DB_HOST" == "localhost" ]] || die "이 스크립트는 서버 안의 DB(127.0.0.1)만 지원합니다. 현재 주소: $DB_HOST"
}

compose() { APP_TAG="${APP_TAG:-none}" docker compose -f "$ROOT/docker-compose.prod.yml" "$@"; }

start_db() {
  log "DB 시작"
  compose up -d --wait db
}

migrate_db() {
  log "DB 마이그레이션 (이미지 korlink-web:$APP_TAG)"
  compose run --rm --no-deps web npx prisma migrate deploy
}

db_has_tables() {
  [[ "$(compose exec -T db psql -U "$DB_USER" -d "$DB_NAME" -Atc "select count(*) from information_schema.tables where table_schema='public'")" != "0" ]]
}

backup_db() {
  mkdir -p "$BACKUP_DIR"
  chmod 700 "$BACKUP_DIR"
  BACKUP_FILE="$BACKUP_DIR/korlink_$(date '+%Y%m%d_%H%M%S').sql.gz"
  (umask 077; compose exec -T db pg_dump -U "$DB_USER" -d "$DB_NAME" --no-owner --no-privileges | gzip > "$BACKUP_FILE.part")
  mv "$BACKUP_FILE.part" "$BACKUP_FILE"
  log "DB 백업 완료: $BACKUP_FILE"
}

start_app() {
  log "앱 시작 (korlink-web:$APP_TAG)"
  compose up -d --no-build web subscription-renew
}

wait_healthy() {
  local code
  for _ in $(seq 1 60); do
    code="$(curl -s -o /dev/null -m 5 -w '%{http_code}' "http://127.0.0.1:$APP_PORT/login" || true)"
    if [[ "$code" == "200" ]] && curl -fs -o /dev/null -m 5 "http://127.0.0.1:$APP_PORT/api/terms"; then
      log "상태 확인 정상 (HTTP 200)"
      return 0
    fi
    sleep 2
  done
  return 1
}

current_tag() { cat "$STATE_DIR/current" 2>/dev/null || true; }
previous_tag() { cat "$STATE_DIR/previous" 2>/dev/null || true; }
