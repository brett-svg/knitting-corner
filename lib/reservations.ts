// A yarn is "reserved" while any Active project uses it. These keep the flag
// in step when a project's status changes or it's deleted.

import { and, eq, inArray, ne } from "drizzle-orm";
import { schema, type Db } from "@/lib/db";

const { projects, projectYarns, yarns } = schema;

type Tx = Parameters<Parameters<Db["transaction"]>[0]>[0] | Db;

// Recomputes `reserved` for the given yarns from the projects that use them.
// `excludingProjectId` ignores a project that's about to be deleted.
export async function syncReserved(tx: Tx, yarnIds: string[], excludingProjectId?: string) {
  if (!yarnIds.length) return;
  const conditions = [inArray(projectYarns.yarnId, yarnIds), eq(projects.status, "Active")];
  if (excludingProjectId) conditions.push(ne(projects.id, excludingProjectId));
  const active = await tx
    .select({ yarnId: projectYarns.yarnId })
    .from(projectYarns)
    .innerJoin(projects, eq(projects.id, projectYarns.projectId))
    .where(and(...conditions));
  const reserved = new Set(active.map((r) => r.yarnId));
  const on = yarnIds.filter((id) => reserved.has(id));
  const off = yarnIds.filter((id) => !reserved.has(id));
  if (on.length) await tx.update(yarns).set({ reserved: true }).where(inArray(yarns.id, on));
  if (off.length) await tx.update(yarns).set({ reserved: false }).where(inArray(yarns.id, off));
}

export async function yarnIdsFor(tx: Tx, projectId: string): Promise<string[]> {
  const rows = await tx
    .select({ yarnId: projectYarns.yarnId })
    .from(projectYarns)
    .where(eq(projectYarns.projectId, projectId));
  return rows.map((r) => r.yarnId);
}
