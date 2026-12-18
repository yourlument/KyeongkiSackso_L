#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "$0")/lib.sh"

load_env
OLD_TAG="$(current_tag)"
APP_TAG="${1:-$(previous_tag)}"
export APP_TAG
[[ -n "$APP_TAG" ]] || die "되돌릴 이전 버전이 없습니다."
[[ "$APP_TAG" != "$OLD_TAG" ]] || die "이미 korlink-web:$APP_TAG 버전이 실행 중입니다."
docker image inspect "korlink-web:$APP_TAG" >/dev/null 2>&1 || die "이미지가 없습니다: korlink-web:$APP_TAG  (사용 가능: $(docker images korlink-web --format '{{.Tag}}' | tr '\n' ' '))"

start_app
wait_healthy || { compose logs --tail 80 web || true; die "되돌린 버전이 정상 응답하지 않습니다."; }
echo "$APP_TAG" > "$STATE_DIR/current"
if [[ -n "$OLD_TAG" ]]; then echo "$OLD_TAG" > "$STATE_DIR/previous"; fi
log "되돌리기 완료: korlink-web:$APP_TAG"
