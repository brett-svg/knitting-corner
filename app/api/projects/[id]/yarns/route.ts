import { NextResponse } from "next/server";
import { and, eq } from "drizzle-orm";
import { db, schema } from "@/lib/db";
import { notFound, requireUser, serverError } from "@/lib/api";
import { syncReserved } from "@/lib/reservations";

export const runtime = "nodejs";

const { projects, projectYarns, yarns } = schema;

// Adds a stash yarn to a project. The link and the yarn's `reserved` flag change in one
// transaction, and the project row is locked, so a status change running at the same time
// can't leave the flag out of step.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  const { id } = await params;
  const { yarnId } = await req.json().catch(() => ({}));
  if (typeof yarnId !== "string" || !yarnId)
    return NextResponse.json({ error: "yarnId required" }, { status: 400 });
  try {
    const found = await db().transaction(async (tx) => {
      const [proj] = await tx
        .select({ id: projects.id })
        .from(projects)
        .where(and(eq(projects.id, id), eq(projects.userId, user.id)))
        .for("update");
      if (!proj) return false;
      const yarn = await tx.query.yarns.findFirst({
        columns: { id: true },
        where: and(eq(yarns.id, yarnId), eq(yarns.userId, user.id)),
      });
      if (!yarn) return false;
      await tx.insert(projectYarns).values({ projectId: id, yarnId }).onConflictDoNothing();
      await syncReserved(tx, [yarnId]);
      return true;
    });
    return found ? NextResponse.json({ ok: true }) : notFound();
  } catch (err) {
    return serverError(err);
  }
}

// Takes a yarn off a project; it stays reserved only if another Active project uses it.
export async function DELETE(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  const { id } = await params;
  const yarnId = new URL(req.url).searchParams.get("yarnId");
  if (!yarnId) return NextResponse.json({ error: "yarnId required" }, { status: 400 });
  try {
    const found = await db().transaction(async (tx) => {
      const [proj] = await tx
        .select({ id: projects.id })
        .from(projects)
        .where(and(eq(projects.id, id), eq(projects.userId, user.id)))
        .for("update");
      if (!proj) return false;
      const removed = await tx
        .delete(projectYarns)
        .where(and(eq(projectYarns.projectId, id), eq(projectYarns.yarnId, yarnId)))
        .returning({ yarnId: projectYarns.yarnId });
      // Only this user's yarn can be linked to their project, so this stays in their stash.
      if (removed.length) await syncReserved(tx, [yarnId]);
      return true;
    });
    return found ? NextResponse.json({ ok: true }) : notFound();
  } catch (err) {
    return serverError(err);
  }
}
