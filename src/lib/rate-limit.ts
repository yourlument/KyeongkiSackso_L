import { createHash } from "node:crypto";
import { prisma } from "./db";

const hashKey = (key: string) => createHash("sha256").update(key).digest("hex");

export async function rlHit(key: string, windowSec: number): Promise<number> {
  const rows = await prisma.$queryRaw<{ count: number }[]>`
    INSERT INTO "rate_limits" ("key", "count", "expires_at")
    VALUES (${hashKey(key)}, 1, now() + make_interval(secs => ${windowSec}::double precision))
    ON CONFLICT ("key") DO UPDATE SET
      "count" = CASE WHEN "rate_limits"."expires_at" <= now() THEN 1 ELSE "rate_limits"."count" + 1 END,
      "expires_at" = CASE WHEN "rate_limits"."expires_at" <= now() THEN EXCLUDED."expires_at" ELSE "rate_limits"."expires_at" END
    RETURNING "count"`;
  return rows[0].count;
}

export async function rlReset(...keys: string[]): Promise<void> {
  await prisma.rateLimit.deleteMany({ where: { key: { in: keys.map(hashKey) } } });
}

export async function purgeExpiredRateLimits(): Promise<void> {
  await prisma.rateLimit.deleteMany({ where: { expiresAt: { lte: new Date() } } });
}
