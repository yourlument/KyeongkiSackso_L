import { readFileSync } from "node:fs";
import path from "node:path";
import { PrismaClient, type CategoryItemType, type TermType } from "@prisma/client";
import bcrypt from "bcryptjs";
import { encField } from "../src/lib/crypto/pii";

type InitialData = {
  terms: {
    id: string;
    type: TermType;
    version: string;
    title: string;
    summary: string | null;
    content: string;
    contentHtml: string | null;
    required: boolean;
    isActive: boolean;
  }[];
  categories: {
    id: string;
    code: string;
    name: string;
    level: number;
    parentId: string | null;
    itemType: CategoryItemType | null;
    sortOrder: number;
    naraDtilCode: string | null;
    naraQuery: string | null;
  }[];
};

const prisma = new PrismaClient();

async function seedTerms(terms: InitialData["terms"]) {
  let created = 0;
  for (const term of terms) {
    const exists = await prisma.term.findFirst({
      where: { type: term.type },
      select: { id: true },
    });
    if (exists) continue;
    await prisma.term.create({ data: term });
    created += 1;
  }
  return created;
}

async function seedCategories(categories: InitialData["categories"]) {
  let created = 0;
  for (const category of categories) {
    const exists = await prisma.category.findFirst({
      where: { OR: [{ id: category.id }, { code: category.code }] },
      select: { id: true },
    });
    if (exists) continue;
    await prisma.category.create({ data: category });
    created += 1;
  }
  return created;
}

async function seedAdmin() {
  const email = process.env.ADMIN_EMAIL?.trim().toLowerCase();
  const password = process.env.ADMIN_PASSWORD;
  if (!email || !password) return "건너뜀 (ADMIN_EMAIL, ADMIN_PASSWORD 미설정)";
  if (!/^(?=.*[A-Za-z])(?=.*\d)(?=.*[^A-Za-z0-9]).{8,}$/.test(password)) {
    throw new Error("ADMIN_PASSWORD는 영문, 숫자, 특수문자를 포함해 8자 이상이어야 합니다.");
  }
  const exists = await prisma.user.findUnique({ where: { email }, select: { id: true } });
  if (exists) return `이미 있음 (${email})`;
  await prisma.user.create({
    data: {
      email,
      passwordHash: await bcrypt.hash(password, 10),
      role: "ADMIN",
      status: "ACTIVE",
      name: encField("User", "name", "관리자")!,
    },
  });
  return `생성 (${email})`;
}

async function main() {
  const file = path.join(process.cwd(), "prisma", "initial-data.json");
  const data = JSON.parse(readFileSync(file, "utf8")) as InitialData;
  console.log(`약관 ${await seedTerms(data.terms)}건 추가`);
  console.log(`카테고리 ${await seedCategories(data.categories)}건 추가`);
  console.log(`관리자 계정 ${await seedAdmin()}`);
}

main()
  .catch((error) => {
    console.error(error);
    process.exitCode = 1;
  })
  .finally(() => prisma.$disconnect());
