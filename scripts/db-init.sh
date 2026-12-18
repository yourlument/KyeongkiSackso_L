#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "$0")/lib.sh"

load_env
APP_TAG="$(current_tag)"
if [[ -z "$APP_TAG" ]]; then
  APP_TAG=init
  log "앱 이미지 빌드 (korlink-web:init)"
  docker build -t korlink-web:init .
fi
export APP_TAG
start_db
migrate_db
log "기본 데이터(약관, 카테고리, 관리자 계정) 입력"
compose run --rm --no-deps -e ADMIN_EMAIL -e ADMIN_PASSWORD web node_modules/.bin/tsx prisma/seed.ts
log "DB 준비 완료"
