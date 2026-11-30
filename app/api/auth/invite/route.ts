import { NextResponse } from "next/server";
import { eq } from "drizzle-orm";
import { db, hasDb, schema } from "@/lib/db";
import { allowInviteCheck, tooManyRequests } from "@/lib/rate-limit";
import { inviteProblem, inviteStatus, normalizeCode } from "@/lib/invites";

export const runtime = "nodejs";

// GET /api/auth/invite?code=ABCD-EFGH — public, so the sign-up form can say
// "You're invited to Fall retreat" (or what's wrong) before anyone types a password.
export async function GET(req: Request) {
  if (!hasDb()) return NextResponse.json({ error: "Database not configured" }, { status: 400 });
  if (!allowInviteCheck(req)) return tooManyRequests();
  const code = normalizeCode(new URL(req.url).searchParams.get("code"));
  if (!code) return NextResponse.json({ valid: false, error: inviteProblem("missing") });
  const invite = await db().query.invites.findFirst({ where: eq(schema.invites.code, code) });
  const status = invite ? inviteStatus(invite) : "missing";
  if (status !== "open" || !invite) {
    return NextResponse.json({ valid: false, error: inviteProblem(status) });
  }
  return NextResponse.json({ valid: true, label: invite.label });
}
