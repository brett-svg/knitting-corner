import { NextResponse } from "next/server";
import { and, eq, inArray } from "drizzle-orm";
import { db, schema } from "@/lib/db";
import { notFound, requireUser, serverError } from "@/lib/api";
import { syncReserved } from "@/lib/reservations";

export const runtime = "nodejs";

const { projects, projectYarns, yarns } = schema;

// Finishing a project: take the skeins it used out of the stash.
// Body: { "yarns": [{ "yarnId": "…", "skeinsUsed": 2 }, …] }. Only yarn on this project counts.
// A yarn with nothing left is deleted (which also takes it off any project); the rest keep
// their remaining skeins. Reserved flags are re-synced. All in one transaction.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  const { id } = await params;
  const body = (await req.json().catch(() => ({}))) as { yarns?: unknown };
  const used = new Map<string, number>();
  if (Array.isArray(body.yarns)) {
    for (const item of body.yarns.slice(0, 200)) {
      const { yarnId, skeinsUsed } = (item ?? {}) as { yarnId?: unknown; skeinsUsed?: unknown };
      if (typeof yarnId === "string" && Number.isInteger(skeinsUsed) && (skeinsUsed as number) > 0)
        used.set(yarnId, skeinsUsed as number);
    }
  }
  if (!used.size) return NextResponse.json({ error: "Nothing to use up" }, { status: 400 });

  try {
    const result = await db().transaction(async (tx) => {
      const [project] = await tx
        .select({ id: projects.id })
        .from(projects)
        .where(and(eq(projects.id, id), eq(projects.userId, user.id)))
        .for("update");
      if (!project) return null;
      const linked = await tx
        .select({ yarnId: projectYarns.yarnId })
        .from(projectYarns)
        .where(and(eq(projectYarns.projectId, id), inArray(projectYarns.yarnId, [...used.keys()])));
      const ids = linked.map((l) => l.yarnId);
      if (!ids.length) return { updated: 0, deleted: 0 };
      const rows = await tx
        .select({ id: yarns.id, skeins: yarns.skeins })
        .from(yarns)
        .where(and(eq(yarns.userId, user.id), inArray(yarns.id, ids)));
      let deleted = 0;
      const remaining: string[] = [];
      for (const row of rows) {
        const left = row.skeins - Math.min(used.get(row.id) ?? 0, row.skeins);
        if (left <= 0) {
          await tx.delete(yarns).where(eq(yarns.id, row.id));
          deleted++;
        } else {
          await tx.update(yarns).set({ skeins: left }).where(eq(yarns.id, row.id));
          remaining.push(row.id);
        }
      }
      await syncReserved(tx, remaining);
      return { updated: remaining.length, deleted };
    });
    return result ? NextResponse.json({ ok: true, ...result }) : notFound();
  } catch (err) {
    return serverError(err);
  }
}
