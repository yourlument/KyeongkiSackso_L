import { NextResponse } from "next/server";
import { prisma } from "@/lib/db";
import { verifyPassword } from "@/lib/auth/password";
import { issueTokens } from "@/lib/auth/token-service";
import { setAuthCookies } from "@/lib/auth/session";
import { loginSchema } from "@/lib/validators/auth";
import { decrypt } from "@/lib/crypto/pii";
import { clientIp } from "@/lib/client-ip";
import { rlHit, rlReset } from "@/lib/rate-limit";

const LOGIN_WINDOW_SEC = 10 * 60;
const LOGIN_MAX_PER_CLIENT = 10;
const LOGIN_MAX_PER_ACCOUNT = 50;

export async function POST(req: Request) {
  const body = await req.json().catch(() => null);
  const parsed = loginSchema.safeParse(body);
  if (!parsed.success) {
    return NextResponse.json(
      { message: "이메일 또는 비밀번호가 올바르지 않습니다.\n다시 확인해주세요." },
      { status: 400 },
    );
  }

  const { email, password } = parsed.data;

  const account = email.toLowerCase();
  const clientKey = `login-client:${clientIp(req.headers)}:${account}`;
  const accountKey = `login-account:${account}`;
  if (
    (await rlHit(clientKey, LOGIN_WINDOW_SEC)) > LOGIN_MAX_PER_CLIENT ||
    (await rlHit(accountKey, LOGIN_WINDOW_SEC)) > LOGIN_MAX_PER_ACCOUNT
  ) {
    return NextResponse.json(
      { message: "이메일 또는 비밀번호가 올바르지 않습니다.\n다시 확인해주세요." },
      { status: 429 },
    );
  }

  const user = await prisma.user.findUnique({
    where: { email },
    include: { supplierCompany: true },
  });

  if (!user || !(await verifyPassword(password, user.passwordHash))) {
    return NextResponse.json(
      { message: "이메일 또는 비밀번호가 올바르지 않습니다.\n다시 확인해주세요." },
      { status: 401 },
    );
  }

  await rlReset(clientKey, accountKey);

  if (user.status !== "ACTIVE") {
    return NextResponse.json({ message: "이용이 제한된 계정입니다" }, { status: 403 });
  }

  if (user.role === "SUPPLIER") {
    if (user.supplierCompany?.isRestricted) {
      return NextResponse.json({ message: "이용이 제한된 계정입니다" }, { status: 403 });
    }
    if (user.supplierCompany?.approvalStatus !== "APPROVED") {
      return NextResponse.json(
        { message: "관리자 승인 대기 중인 계정입니다" },
        { status: 403 },
      );
    }
  }

  const { accessToken, refreshToken } = await issueTokens(user.id, user.role);
  await setAuthCookies(accessToken, refreshToken);

  return NextResponse.json({
    user: { id: user.id, email: user.email, name: decrypt(user.name), role: user.role },
  });
}
