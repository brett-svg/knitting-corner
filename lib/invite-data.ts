// Reads for the admin Invites page and its API.

import { desc, isNotNull } from "drizzle-orm";
import { db, schema } from "@/lib/db";
import { displayCode, inviteStatus, type InviteStatus } from "@/lib/invites";

export type InviteRow = {
  id: string;
  code: string; // display form, "ABCD-EFGH"
  rawCode: string;
  label: string;
  maxUses: number;
  uses: number;
  expiresAt: string | null;
  status: InviteStatus;
  joined: { email: string; at: string }[];
};

export async function listInvites(): Promise<InviteRow[]> {
  const [rows, joins] = await Promise.all([
    db().select().from(schema.invites).orderBy(desc(schema.invites.createdAt)),
    db()
      .select()
      .from(schema.allowedEmails)
      .where(isNotNull(schema.allowedEmails.inviteId))
      .orderBy(desc(schema.allowedEmails.createdAt)),
  ]);
  return rows.map((r) => ({
    id: r.id,
    code: displayCode(r.code),
    rawCode: r.code,
    label: r.label,
    maxUses: r.maxUses,
    uses: r.uses,
    expiresAt: r.expiresAt?.toISOString() ?? null,
    status: inviteStatus(r),
    joined: joins
      .filter((j) => j.inviteId === r.id)
      .map((j) => ({ email: j.email, at: j.createdAt.toISOString() })),
  }));
}
