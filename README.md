# KORLINK

지자체 공공조달 플랫폼입니다. 공무원(구매담당자) 화면, 공급업체 화면, 관리자 화면, 서버 API가 **Next.js 앱 하나**에 들어 있습니다.

| 구분 | 위치 |
| --- | --- |
| 공무원·공용 화면 | `src/app` (`search`, `products`, `cart`, `checkout`, `quotes`, `community`, `info`, `news`, `mypage` 등) |
| 공급업체 화면 | `src/app/partner` |
| 관리자 화면 | `src/app/admin` |
| 서버 API | `src/app/api` |
| 업무 로직, 외부 연동 | `src/lib` |
| DB 구조와 마이그레이션 | `prisma/schema.prisma`, `prisma/migrations` |
| 기본 데이터(약관, 카테고리) | `prisma/initial-data.json`, `prisma/seed.ts` |
| 서버 스크립트 | `scripts` |

사용 기술: Next.js 16, React 19, TypeScript, Tailwind CSS 4, Prisma 6, PostgreSQL 16, Docker, nginx

---

## 1. 새 서버에 처음부터 설치하기

### 준비물

- Ubuntu 24.04 서버 (2코어, 메모리 4GB, 디스크 40GB 이상). 메모리가 8GB보다 적으면 설치 스크립트가 스왑 4GB를 만듭니다.
- `sudo` 권한이 있는 계정
- 클라우드 방화벽(보안 그룹)에서 22, 80, 443 포트 열기. 3020, 5432 포트는 열지 않습니다.
- 도메인. DNS의 A 레코드를 새 서버 IP로 바꿉니다.

### 순서

소스 폴더를 서버에 올린 뒤 그 폴더 안에서 실행합니다. 아래 `korlink.biz` 자리에 실제 도메인을 넣어 주세요.

```bash
# 1) Docker, nginx, 인증서 도구, 방화벽 설치
sudo ./scripts/server-setup.sh korlink.biz www.korlink.biz
#    끝나면 로그아웃했다가 다시 접속합니다.

# 2) 환경변수 파일 만들기 (비밀번호와 암호화 키가 무작위로 채워집니다)
./scripts/env-init.sh https://korlink.biz
nano .env.production      # 결제, 메일, 공공데이터 키를 채웁니다. 3장 표 참고

# 3) DB 만들기 + 기본 데이터 + 관리자 계정
ADMIN_EMAIL=admin@example.com ADMIN_PASSWORD='영문숫자특수문자8자이상' ./scripts/db-init.sh

# 4) 빌드하고 실행
./scripts/deploy.sh

# 5) HTTPS 인증서 발급 (도메인이 새 서버를 가리킨 뒤에 실행)
sudo ./scripts/ssl-setup.sh admin@example.com korlink.biz www.korlink.biz
```

끝나면 `https://도메인/login` 에서 3)의 관리자 계정으로 로그인합니다.

이미 쓰던 `.env.production` 이 있으면 2) 대신 그 파일을 소스 폴더에 넣습니다. `DATABASE_URL` 에 적힌 사용자, 비밀번호, DB 이름으로 3)에서 DB가 만들어집니다.

> **`DATA_ENC_KEY` 를 잃어버리면 안 됩니다.** 회원 이름과 전화번호, 사업자번호, 대표자, 주소가 이 키로 암호화되어 DB에 저장됩니다. 기존 DB를 옮겨 올 때는 반드시 그 DB를 쓰던 때의 키를 그대로 넣어야 합니다.

## 2. 운영

| 할 일 | 명령 |
| --- | --- |
| 새 버전 배포 | 소스를 바꾼 뒤 `./scripts/deploy.sh` |
| 바로 이전 버전으로 되돌리기 | `./scripts/rollback.sh` |
| 특정 버전으로 되돌리기 | `docker images korlink-web` 로 번호 확인 후 `./scripts/rollback.sh 번호` |
| DB 백업 | `./scripts/db-backup.sh` (`backups` 폴더에 저장) |
| DB 복원 | `./scripts/db-restore.sh backups/파일.sql.gz` |
| 로그 보기 | `docker logs -f korlink-web` |
| 정기결제 작업 로그 | `docker logs -f korlink-subscription-renew` |

- **배포**는 이미지 빌드 → DB 백업 → DB 마이그레이션 → 교체 → 상태 확인 순서로 진행합니다. 새 버전이 응답하지 않으면 이전 버전으로 자동으로 돌아갑니다. 교체할 때 몇 초 동안 접속이 끊길 수 있습니다.
- **되돌리기**는 앱만 이전 버전으로 바꾸고 DB는 그대로 둡니다. DB 구조까지 되돌려야 하면 배포 직전에 자동으로 만들어진 백업을 `db-restore.sh` 로 복원합니다. 백업 이후에 쌓인 데이터는 없어집니다.
- 백업 파일은 서버 안에만 저장됩니다. 다른 곳에도 주기적으로 복사해 두세요.
- 업로드 파일은 `STORAGE_DRIVER=local` 이면 `storage` 폴더에 저장됩니다. 이 폴더도 백업 대상입니다.

### 정기 작업

- 이용권 정기결제, 탈퇴 회원 정리, 지난 시도 횟수 기록 삭제: `korlink-subscription-renew` 컨테이너가 15분마다 자동으로 실행합니다.
- 나라장터 물품 목록 갱신(선택): 서버 crontab에 등록합니다.

```bash
0 * * * * curl -s -m 30 "http://127.0.0.1:3020/api/nara/sync?token=NARA_SYNC_TOKEN값" >/dev/null
```

## 3. 환경변수

값은 `.env.production`(운영) 또는 `.env`(개발)에 넣습니다. 이 두 파일은 저장소에 올리지 않습니다.

### 필수

| 이름 | 설명 |
| --- | --- |
| `DATABASE_URL` | PostgreSQL 주소. `postgresql://사용자:비밀번호@127.0.0.1:5432/DB이름?schema=public` |
| `APP_URL` | 서비스 주소. 예: `https://korlink.biz` |
| `PORT` | 앱 포트. 기본 3020. 바꾸면 nginx 설정(`/etc/nginx/sites-available/korlink.conf`)도 바꿉니다 |
| `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET` | 로그인 토큰 서명 키. 바꾸면 모든 사용자가 다시 로그인해야 합니다 |
| `DATA_ENC_KEY` | 개인정보 암호화 키. 16진수 64자 |
| `SUBSCRIPTION_CRON_TOKEN` | 정기결제 작업 인증값. 32자 이상 |

### 파일 저장소

| 이름 | 설명 |
| --- | --- |
| `STORAGE_DRIVER` | `local`(서버 디스크), `s3`(AWS S3), `r2`(Cloudflare R2) |
| `STORAGE_DIR` | `local` 일 때 저장 폴더. 서버에서는 `/app/storage` |
| `S3_REGION`, `S3_BUCKET` | `s3` 일 때 필수 |
| `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY` | EC2에 S3 권한 역할(IAM Role)을 붙이면 비워 둡니다. 아니면 둘 다 넣습니다 |
| `S3_PUBLIC_BASE`, `S3_ENDPOINT`, `S3_FORCE_PATH_STYLE` | 선택. 비워 두면 파일을 `/api/files/파일키` 로 보여 줍니다 |
| `R2_ACCOUNT_ID`, `R2_BUCKET`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `R2_PUBLIC_BASE` | `r2` 일 때만 |

### 결제 (NICEPAY)

| 이름 | 설명 |
| --- | --- |
| `NICEPAY_MODE` | `test`(공개 테스트 상점, 실제 청구 없음) 또는 `production`(실제 결제) |
| `NICEPAY_PAYMENT_ENABLED` | 결제 사용 `1`, 사용 안 함 `0` |
| `NICEPAY_MID`, `NICEPAY_MERCHANT_KEY` | 주문 결제 상점 아이디와 키. `production` 이면 필수 |
| `NICEPAY_RETURN_BASE_URL` | 결제 후 돌아올 주소. 서비스 주소와 같게. 운영은 HTTPS 필수 |
| `NICEPAY_BILLING_ENABLED`, `NICEPAY_BILLING_MID`, `NICEPAY_BILLING_MERCHANT_KEY` | 공급업체 이용권 정기결제 |
| `NICEPAY_PAYOUT_ENABLED`, `NICEPAY_PAYOUT_MID`, `NICEPAY_PAYOUT_AUTH_KEY`, `NICEPAY_PAYOUT_ACCOUNT_DESC` | 공급업체 정산금 지급대행 |
| `NICEPAY_ACCOUNT_ENABLED`, `NICEPAY_ACCOUNT_MID`, `NICEPAY_ACCOUNT_MERCHANT_KEY` | 정산 계좌 1원 인증. MID와 키를 비우면 주문 결제 값을 씁니다 |

### 그 밖의 연동 (비우면 해당 기능만 동작하지 않습니다)

| 이름 | 설명 |
| --- | --- |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_FROM`, `SMTP_PASS` | 메일 발송. **비워 두면 회원이 비밀번호를 재설정할 수 없습니다**(7장). Gmail은 앱 비밀번호를 넣습니다 |
| `NARA_SERVICE_KEY`, `NARA_API_URL`, `NARA_SYNC_TOKEN` | 조달청 나라장터 물품 검색. 공공데이터포털에서 발급 |
| `NTS_API_KEY`, `NTS_API_URL` | 국세청 사업자 상태 확인. 공공데이터포털에서 발급 |
| `OPENAI_API_KEY`, `OPENAI_IMAGE_MODEL`, `OPENAI_IMAGE_SIZE` | 상품 상세 이미지 자동 제작. 장당 요금이 나옵니다 |
| `REDIS_URL` | 캐시(선택). 비워 두면 캐시 없이 동작합니다 |
| `NEXT_PUBLIC_KAKAO_CHANNEL_URL` | 카카오톡 상담 버튼 주소. 빌드할 때 값이 들어가므로 `Dockerfile` 의 빌드 단계에 `ENV` 로 넣고 다시 배포합니다 |
| `ALLOW_INSECURE_COOKIE` | HTTPS 없이 시험할 때만 `1`. 운영에서는 넣지 않습니다 |

## 4. 결제 설정에서 꼭 할 일

NICEPAY 가맹점 관리자의 **결제데이터통보** 메뉴에 아래 주소를 등록합니다. 주문 결제 상점과 이용권(정기결제) 상점 두 곳 모두 등록해야 합니다.

```
https://도메인/api/payments/nicepay/webhook
```

신용카드, 계좌이체, 가상계좌를 선택하고 `OK 체크` 를 켭니다. 등록하지 않으면 가맹점 관리자에서 결제를 취소해도 서비스에 반영되지 않습니다.

## 5. 개발 PC에서 실행하기

Node.js 22와 Docker가 필요합니다.

```bash
corepack enable
pnpm install
cp .env.example .env
sed -i "s/^DATA_ENC_KEY=.*/DATA_ENC_KEY=\"$(openssl rand -hex 32)\"/" .env
docker compose up -d
pnpm exec prisma migrate deploy
ADMIN_EMAIL=admin@example.com ADMIN_PASSWORD='Admin-1234!' pnpm exec tsx --env-file=.env prisma/seed.ts
pnpm dev
```

브라우저에서 `http://localhost:3000` 을 엽니다. DB 구조를 바꿀 때는 `prisma/schema.prisma` 를 고친 뒤 `pnpm db:migrate` 로 마이그레이션 파일을 만듭니다.

## 6. 문제가 생겼을 때

| 증상 | 확인할 것 |
| --- | --- |
| `Permission denied` 로 스크립트가 실행되지 않음 | `chmod +x scripts/*.sh` 실행 |
| 사이트가 502로 나옴 | `docker ps` 로 `korlink-web` 이 실행 중인지, `docker logs korlink-web` 에 오류가 있는지 확인 |
| `DATA_ENC_KEY (hex 64자) 환경변수가 필요합니다.` | `.env.production` 의 `DATA_ENC_KEY` 가 16진수 64자인지 확인 |
| 이름이나 전화번호가 비어 보임 | DB를 만든 때와 `DATA_ENC_KEY` 가 다름 |
| 로그인해도 바로 풀림 | HTTPS로 접속했는지 확인 |
| 비밀번호 재설정에서 "메일을 보내지 못했습니다"가 나옴 | `.env.production` 의 `SMTP_*` 값 확인. 이때 기존 비밀번호는 바뀌지 않습니다 |
| 업로드한 파일이 안 보임 | `STORAGE_DRIVER` 와 저장소 값 확인. S3는 EC2 역할 또는 키의 읽기·쓰기 권한 확인 |
| 인증서 발급 실패 | 도메인이 새 서버 IP를 가리키는지, 80 포트가 열려 있는지 확인 |
| DB 비밀번호를 바꿨는데 접속 안 됨 | DB 비밀번호는 처음 만들 때만 적용됨. `docker exec -it korlink-db psql -U 사용자 -d DB이름` 에서 `ALTER USER` 로 같이 변경 |

## 7. 보안 참고

### 비밀번호 재설정은 메일이 있어야 합니다

임시 비밀번호는 가입 이메일로만 보내고 화면에는 보여 주지 않습니다. 메일 서버가 메일을 받아 준 뒤에만 비밀번호가 바뀝니다. **새 서버를 열기 전에 `SMTP_*` 값을 넣고, 시험 계정으로 비밀번호 재설정 메일이 오는지 꼭 확인해 주세요.**

### 시도 횟수 제한

횟수는 DB의 `rate_limits` 테이블에 셉니다. Redis는 필요 없습니다.

| 기능 | 제한 |
| --- | --- |
| 로그인 | 10분 동안 같은 접속 주소에서 한 계정에 10번, 접속 주소와 관계없이 한 계정에 50번. 로그인에 성공하면 다시 0부터 셉니다 |
| 비밀번호 재설정 | 1시간 동안 한 이메일에 5번, 한 접속 주소에서 30번 |

접속 주소는 nginx가 `X-Forwarded-For` 의 맨 뒤에 붙인 값을 씁니다. nginx 앞에 Cloudflare 같은 프록시를 더 두면 `src/lib/client-ip.ts` 를 그 구성에 맞게 고쳐야 합니다.

### 아직 고치지 않은 점

| 내용 | 위치 |
| --- | --- |
| 업로드한 파일은 주소를 아는 사람이면 로그인 없이 열 수 있습니다. 사업자등록증, 통장 사본도 포함됩니다. 주소는 추측하기 어려운 무작위 값입니다 | `src/app/api/files` |
| `/report` 화면은 로그인하지 않아도 최근 정보공유 글을 보여 줍니다. 정보공유는 원래 공무원과 관리자만 보는 게시판입니다 | `src/app/report` |
| `/milestone` 화면(개발 일정)은 로그인 없이 열립니다. 필요 없으면 지워도 됩니다 | `src/app/milestone` |
| 시험용 사업자번호 하나가 국세청 확인 없이 통과합니다. 실제 서비스를 시작하기 전에 빼는 것이 좋습니다 | `src/lib/nts.ts` 의 `TEST_BIZ_NO` |
