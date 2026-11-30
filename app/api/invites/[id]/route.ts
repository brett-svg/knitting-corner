import { NextResponse } from "next/server";
import { eq } from "drizzle-orm";
import { db, schema } from "@/lib/db";
import { notFound, requireAdmin, serverError } from "@/lib/api";

export const runtime = "nodejs";

// Body: { "revoked": true } turns the code off; false turns it back on.
// People who already joined keep their accounts either way.
export async function PATCH(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { fail } = await requireAdmin();
  if (fail) return fail;
  const { id } = await params;
  const body = (await req.json().catch(() => ({}))) as { revoked?: unknown };
  if (typeof body.revoked !== "boolean")
    return NextResponse.json({ error: "Send { revoked: true | false }" }, { status: 400 });
  try {
    const [row] = await db()
      .update(schema.invites)
      .set({ revokedAt: body.revoked ? new Date() : null })
      .where(eq(schema.invites.id, id))
      .returning({ id: schema.invites.id });
    return row ? NextResponse.json({ ok: true }) : notFound();
  } catch (err) {
    return serverError(err);
  }
}
