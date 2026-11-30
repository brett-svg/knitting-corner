import { NextResponse } from "next/server";
import { listInvites } from "@/lib/invite-data";
import { requireAdmin, serverError } from "@/lib/api";
import { db, schema } from "@/lib/db";
import { generateCode, parseInviteInput } from "@/lib/invites";

export const runtime = "nodejs";

// Every invite, newest first, with who joined through each. Admins only.
export async function GET() {
  const { fail } = await requireAdmin();
  if (fail) return fail;
  try {
    return NextResponse.json({ invites: await listInvites() });
  } catch (err) {
    return serverError(err);
  }
}

// Body: { label, maxUses, days }. The code is generated, never chosen, so it can't be guessed.
export async function POST(req: Request) {
  const { user, fail } = await requireAdmin();
  if (fail) return fail;
  const input = parseInviteInput(await req.json().catch(() => ({})));
  if (!input.ok) return NextResponse.json({ error: input.error }, { status: 400 });
  try {
    const expiresAt = new Date(Date.now() + input.days * 24 * 60 * 60 * 1000);
    // A collision among ~10^12 codes is vanishingly rare, but retry rather than fail.
    for (let attempt = 0; attempt < 3; attempt++) {
      const [row] = await db()
        .insert(schema.invites)
        .values({ code: generateCode(), label: input.label, createdBy: user.id, maxUses: input.maxUses, expiresAt })
        .onConflictDoNothing()
        .returning({ id: schema.invites.id });
      if (row) return NextResponse.json({ ok: true, id: row.id });
    }
    throw new Error("Couldn't create a unique code. Try again.");
  } catch (err) {
    return serverError(err);
  }
}
