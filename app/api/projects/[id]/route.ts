import { NextResponse } from "next/server";
import { and, eq } from "drizzle-orm";
import { db, schema } from "@/lib/db";
import { notFound, requireUser, serverError } from "@/lib/api";
import { getProject, getYarns } from "@/lib/data";
import { syncReserved, yarnIdsFor } from "@/lib/reservations";
import { isId } from "@/lib/ids";
import { deleteObject } from "@/lib/storage";

export const runtime = "nodejs";

const { projects } = schema;
const STATUSES = new Set(["Planned", "Active", "Paused", "Completed"]);

export async function PATCH(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  const { id } = await params;
  if (!isId(id)) return notFound();
  const body = await req.json().catch(() => ({}));
  const update: Partial<typeof projects.$inferInsert> = { updatedAt: new Date() };
  if (typeof body.name === "string") {
    const name = body.name.trim();
    if (!name) return NextResponse.json({ error: "Name is required" }, { status: 400 });
    update.name = name;
  }
  if (typeof body.notes === "string" || body.notes === null) update.notes = body.notes || null;
  if (typeof body.status === "string") {
    if (!STATUSES.has(body.status))
      return NextResponse.json({ error: "Unknown status" }, { status: 400 });
    update.status = body.status;
    // The phone sends its own calendar day, so finishing at 6 pm Pacific isn't recorded as tomorrow.
    const day =
      typeof body.finishedOn === "string" && /^\d{4}-\d{2}-\d{2}$/.test(body.finishedOn)
        ? body.finishedOn
        : new Date().toISOString().slice(0, 10);
    update.finishedAt = body.status === "Completed" ? day : null;
  }
  if (typeof body.progress === "number")
    update.progress = String(Math.max(0, Math.min(1, body.progress)));
  if (body.rowCount !== undefined) {
    if (!Number.isInteger(body.rowCount) || body.rowCount < 0 || body.rowCount > 100000)
      return NextResponse.json({ error: "Row count must be a whole number" }, { status: 400 });
    update.rowCount = body.rowCount;
  }
  if (typeof body.recipient === "string" || body.recipient === null)
    update.recipient = body.recipient?.trim() || null;
  if (typeof body.giftDate === "string" || body.giftDate === null)
    update.giftDate = body.giftDate || null;

  try {
    if (typeof body.patternId === "string" || body.patternId === null) {
      if (body.patternId) {
        const owned = await db().query.patterns.findFirst({
          columns: { id: true },
          where: and(eq(schema.patterns.id, body.patternId), eq(schema.patterns.userId, user.id)),
        });
        if (!owned) return notFound();
      }
      update.patternId = body.patternId || null;
    }
    const found = await db().transaction(async (tx) => {
      // UPDATE takes the row lock that yarn add/remove also take, so they run one at a time.
      const [row] = await tx
        .update(projects)
        .set(update)
        .where(and(eq(projects.id, id), eq(projects.userId, user.id)))
        .returning({ id: projects.id });
      if (!row) return false;
      // Starting or stopping a project reserves or frees its yarn.
      if (update.status) await syncReserved(tx, await yarnIdsFor(tx, id));
      return true;
    });
    return found ? NextResponse.json({ ok: true }) : notFound();
  } catch (err) {
    return serverError(err);
  }
}

// Deletes the project. Its yarn stays in the stash and is freed unless another
// Active project uses it.
export async function DELETE(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  const { id } = await params;
  if (!isId(id)) return notFound();
  try {
    const found = await db().transaction(async (tx) => {
      const owned = await tx.query.projects.findFirst({
        columns: { id: true, imageKey: true },
        where: and(eq(projects.id, id), eq(projects.userId, user.id)),
      });
      if (!owned) return null;
      const yarnIds = await yarnIdsFor(tx, id);
      await syncReserved(tx, yarnIds, id);
      await tx.delete(projects).where(eq(projects.id, id));
      return { imageKey: owned.imageKey };
    });
    if (!found) return notFound();
    // Its photo goes too, once the delete is committed.
    if (found.imageKey) await deleteObject(found.imageKey);
    return NextResponse.json({ ok: true });
  } catch (err) {
    return serverError(err);
  }
}

// One project, plus the stash yarns allocated to it.
export async function GET(_req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { fail } = await requireUser();
  if (fail) return fail;
  const { id } = await params;
  if (!isId(id)) return notFound();
  try {
    const [project, yarns] = await Promise.all([getProject(id), getYarns()]);
    if (!project) return notFound();
    return NextResponse.json({
      project,
      yarns: yarns.filter((y) => project.yarnIds.includes(y.id)),
    });
  } catch (err) {
    return serverError(err);
  }
}
