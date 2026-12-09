import { NextResponse } from "next/server";
import { and, eq, inArray, ne } from "drizzle-orm";
import { db, schema } from "@/lib/db";
import { notFound, requireUser, serverError } from "@/lib/api";
import { UserFacingError } from "@/lib/errors";
import { isId } from "@/lib/ids";
import { syncReserved } from "@/lib/reservations";
import { deleteObject } from "@/lib/storage";

export const runtime = "nodejs";

const { projects, projectYarns, yarns } = schema;

// Finishing a project: take the skeins it used out of the stash. Once per project.
// Body: { "yarns": [{ "yarnId": "…", "skeinsUsed": 2 }, …] }. Only yarn on this project counts.
// A yarn with nothing left is deleted, unless another project still uses it (then the request is
// refused, so that project doesn't silently lose its yarn). Reserved flags are re-synced.
// All in one transaction, with the project and the yarn rows locked, so a retry or a second
// device can't take the same skeins twice.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  const { id } = await params;
  if (!isId(id)) return notFound();
  const body = (await req.json().catch(() => ({}))) as { yarns?: unknown };
  const used = new Map<string, number>();
  if (Array.isArray(body.yarns)) {
    for (const item of body.yarns.slice(0, 200)) {
      const { yarnId, skeinsUsed } = (item ?? {}) as { yarnId?: unknown; skeinsUsed?: unknown };
      if (isId(yarnId) && Number.isInteger(skeinsUsed) && (skeinsUsed as number) > 0)
        used.set(yarnId, skeinsUsed as number);
    }
  }
  if (!used.size) return NextResponse.json({ error: "Set how many skeins you used" }, { status: 400 });

  try {
    const result = await db().transaction(async (tx) => {
      const [project] = await tx
        .select({ id: projects.id, yarnUsedAt: projects.yarnUsedAt })
        .from(projects)
        .where(and(eq(projects.id, id), eq(projects.userId, user.id)))
        .for("update");
      if (!project) return null;
      if (project.yarnUsedAt)
        throw new UserFacingError("This project's yarn was already taken out of your stash.", 409);
      const linked = await tx
        .select({ yarnId: projectYarns.yarnId })
        .from(projectYarns)
        .where(and(eq(projectYarns.projectId, id), inArray(projectYarns.yarnId, [...used.keys()])));
      const ids = linked.map((l) => l.yarnId);
      const rows = ids.length
        ? await tx
            .select({ id: yarns.id, skeins: yarns.skeins, imageKey: yarns.imageKey })
            .from(yarns)
            .where(and(eq(yarns.userId, user.id), inArray(yarns.id, ids)))
            .for("update")
        : [];
      // Yarn that would run out but is also on another project: refuse, and say which.
      const runningOut = rows.filter((r) => r.skeins - Math.min(used.get(r.id) ?? 0, r.skeins) <= 0).map((r) => r.id);
      if (runningOut.length) {
        const elsewhere = await tx
          .select({ name: projects.name })
          .from(projectYarns)
          .innerJoin(projects, eq(projects.id, projectYarns.projectId))
          .where(and(inArray(projectYarns.yarnId, runningOut), ne(projectYarns.projectId, id)));
        if (elsewhere.length)
          throw new UserFacingError(
            `Some of this yarn is also on ${[...new Set(elsewhere.map((e) => e.name))].join(", ")}. ` +
              "Use fewer skeins, or take it off that project first.",
            409
          );
      }
      let deleted = 0;
      const remaining: string[] = [];
      const deletedImages: string[] = [];
      for (const row of rows) {
        const left = row.skeins - Math.min(used.get(row.id) ?? 0, row.skeins);
        if (left <= 0) {
          await tx.delete(yarns).where(eq(yarns.id, row.id));
          if (row.imageKey) deletedImages.push(row.imageKey);
          deleted++;
        } else {
          await tx.update(yarns).set({ skeins: left }).where(eq(yarns.id, row.id));
          remaining.push(row.id);
        }
      }
      await syncReserved(tx, remaining);
      await tx.update(projects).set({ yarnUsedAt: new Date() }).where(eq(projects.id, id));
      return { updated: remaining.length, deleted, deletedImages };
    });
    if (!result) return notFound();
    // Photos of yarn that's gone, once the change is committed.
    for (const key of result.deletedImages) await deleteObject(key);
    return NextResponse.json({ ok: true, updated: result.updated, deleted: result.deleted });
  } catch (err) {
    return serverError(err);
  }
}
