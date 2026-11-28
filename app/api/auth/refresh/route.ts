import { NextResponse } from "next/server";
import { eq } from "drizzle-orm";
import { getUser, issueToken } from "@/lib/auth";
import { db, hasDb, schema } from "@/lib/db";

export const runtime = "nodejs";

// Swaps a still-valid Bearer token for a fresh one, so the app stays signed in
// as long as it's opened at least once every 30 days. Re-reads the account so
// a deleted user can't refresh, and the change-password flag stays current.
export async function POST() {
  if (!hasDb()) return NextResponse.json({ error: "Database not configured" }, { status: 400 });
  const current = await getUser();
  if (!current) return NextResponse.json({ error: "Not signed in" }, { status: 401 });
  const row = await db().query.users.findFirst({ where: eq(schema.users.id, current.id) });
  if (!row) return NextResponse.json({ error: "Not signed in" }, { status: 401 });
  const user = { id: row.id, email: row.email, mustChangePassword: row.mustChangePassword };
  return NextResponse.json({ ok: true, user, token: await issueToken(user) });
}
