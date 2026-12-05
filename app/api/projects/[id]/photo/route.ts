import { NextResponse } from "next/server";
import { and, eq } from "drizzle-orm";
import { db, schema } from "@/lib/db";
import { notFound, requireUser, serverError } from "@/lib/api";
import { deleteObject, fileUrl } from "@/lib/storage";
import { storePhoto } from "@/lib/photo-upload";

export const runtime = "nodejs";
export const maxDuration = 30;

const table = schema.projects;

// Replaces the photo (multipart "photo"). The old file is deleted once the new one is saved.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  const { id } = await params;
  const existing = await db().query.projects.findFirst({
    columns: { imageKey: true },
    where: and(eq(table.id, id), eq(table.userId, user.id)),
  });
  if (!existing) return notFound();
  const stored = await storePhoto(req, "project-photos", user.id);
  if (stored.fail) return stored.fail;
  try {
    await db()
      .update(table)
      .set({ imageKey: stored.key })
      .where(and(eq(table.id, id), eq(table.userId, user.id)));
    await deleteObject(existing.imageKey);
    return NextResponse.json({ ok: true, imageUrl: fileUrl(stored.key) });
  } catch (err) {
    await deleteObject(stored.key);
    return serverError(err);
  }
}
