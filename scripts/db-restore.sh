#!/usr/bin/env bash
set -euo pipefail
. "$(dirname "$0")/lib.sh"

FILE="${1:-}"
[[ -f "$FILE" ]] || die "사용법: ./scripts/db-restore.sh backups/파일.sql.gz"
FILE="$(readlink -f "$FILE")"
load_env
gzip -t "$FILE" || die "백업 파일이 손상되었습니다: $FILE"
echo "현재 DB($DB_NAME)의 모든 데이터를 지우고 $FILE 내용으로 바꿉니다. 지금 상태는 먼저 백업합니다."
read -r -p "계속하려면 DB 이름($DB_NAME)을 입력해 주세요: " answer
[[ "$answer" == "$DB_NAME" ]] || die "취소했습니다."

start_db
backup_db
APP_TAG="$(current_tag)"
export APP_TAG
if [[ -n "$APP_TAG" ]]; then compose stop web subscription-renew; fi
{
  echo 'DROP SCHEMA public CASCADE; CREATE SCHEMA public;'
  gzip -dc "$FILE" | sed '/^CREATE SCHEMA public;$/d'
} | compose exec -T db psql -v ON_ERROR_STOP=1 --single-transaction -q -U "$DB_USER" -d "$DB_NAME" >/dev/null
if [[ -n "$APP_TAG" ]]; then start_app; wait_healthy || die "앱이 정상 응답하지 않습니다."; fi
log "복원 완료. 복원 직전 상태의 백업: $BACKUP_FILE"
