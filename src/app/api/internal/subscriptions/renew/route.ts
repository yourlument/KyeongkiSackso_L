import { timingSafeEqual } from "node:crypto";
import { NextResponse } from "next/server";
import { runDueSubscriptionRenewals } from "@/lib/subscription-billing";
import { purgeExpiredWithdrawnUsers } from "@/lib/withdrawal-cleanup";
import { purgeExpiredRateLimits } from "@/lib/rate-limit";

export const dynamic = "force-dynamic";

function authorized(req: Request): boolean {
  const expected = process.env.SUBSCRIPTION_CRON_TOKEN ?? "";
  const actual =
    req.headers.get("authorization")?.replace(/^Bearer\s+/i, "") ?? "";
  if (expected.length < 32 || actual.length !== expected.length) return false;
  return timingSafeEqual(Buffer.from(actual), Buffer.from(expected));
}

export async function POST(req: Request) {
  if (!authorized(req))
    return NextResponse.json({ message: "unauthorized" }, { status: 401 });
  const [subscriptions, withdrawals] = await Promise.all([
    runDueSubscriptionRenewals(),
    purgeExpiredWithdrawnUsers(),
    purgeExpiredRateLimits(),
  ]);
  return NextResponse.json({ ok: true, ...subscriptions, withdrawnPurged: withdrawals.purged });
}
