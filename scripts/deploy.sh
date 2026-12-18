#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "$0")/lib.sh"

load_env
mkdir -p "$STATE_DIR" storage
OLD_TAG="$(current_tag)"
APP_TAG="$(date '+%Y%m%d%H%M%S')"
export APP_TAG

log "이미지 빌드 (korlink-web:$APP_TAG)"
docker build -t "korlink-web:$APP_TAG" .

start_db
if db_has_tables; then backup_db; fi
migrate_db
start_app

if ! wait_healthy; then
  compose logs --tail 80 web || true
  if [[ -n "$OLD_TAG" ]]; then
    log "새 버전이 정상 응답하지 않아 이전 버전(korlink-web:$OLD_TAG)으로 되돌립니다."
    APP_TAG="$OLD_TAG"
    start_app
    wait_healthy || die "이전 버전도 응답하지 않습니다. 위 로그를 확인해 주세요."
  fi
  die "배포 실패"
fi

if [[ -n "$OLD_TAG" ]]; then echo "$OLD_TAG" > "$STATE_DIR/previous"; fi
echo "$APP_TAG" > "$STATE_DIR/current"

docker images korlink-web --format '{{.Tag}}' | grep -E '^[0-9]{14}$' | sort -r | tail -n +4 | while read -r tag; do
  if [[ "$tag" != "$APP_TAG" && "$tag" != "$OLD_TAG" ]]; then docker image rm "korlink-web:$tag" >/dev/null || true; fi
done
log "배포 완료: korlink-web:$APP_TAG (이전 버전: ${OLD_TAG:-없음})"
