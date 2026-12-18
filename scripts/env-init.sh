#!/usr/bin/env bash
set -euo pipefail

URL="${1:-}"
[[ "$URL" =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || { echo "사용법: ./scripts/env-init.sh https://도메인" >&2; exit 64; }
cd "$(dirname "$0")/.."
[[ ! -e .env.production ]] || { echo ".env.production 이 이미 있어 그대로 둡니다. 새로 만들려면 먼저 다른 이름으로 옮겨 주세요." >&2; exit 1; }

umask 077
python3 - "$URL" <<'PY'
import re
import secrets
import sys

url = sys.argv[1]
text = open(".env.production.example", encoding="utf-8").read()
text = text.replace("__APP_URL__", url)
text = text.replace("__DATABASE_URL__", f"postgresql://korlink:{secrets.token_hex(24)}@127.0.0.1:5432/korlink?schema=public")
text = re.sub(r"__SECRET_(\d+)__", lambda m: secrets.token_hex(int(m.group(1))), text)
if url.startswith("http://"):
    text += 'ALLOW_INSECURE_COOKIE="1"\n'
with open(".env.production", "x", encoding="utf-8") as file:
    file.write(text)
PY
echo ".env.production 을 만들었습니다. 비밀번호와 암호화 키는 무작위 값입니다. 안전한 곳에 사본을 보관하고 결제·메일 등 나머지 값을 채워 주세요."
