import { NextResponse } from "next/server";
import { and, eq, sql } from "drizzle-orm";
import { db, schema } from "@/lib/db";
import { notFound, requireUser, serverError } from "@/lib/api";
import { deleteObject, fileUrl } from "@/lib/storage";
import { storePhoto } from "@/lib/photo-upload";
import { isId } from "@/lib/ids";

export const runtime = "nodejs";
export const maxDuration = 30;

const table = schema.projects;

// Replaces the photo (multipart "photo"). The old file is deleted once the new one is saved.
export async function POST(req: Request, { params }: { params: Promise<{ id: string }> }) {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  const { id } = await params;
  if (!isId(id)) return notFound();
  const existing = await db().query.projects.findFirst({
    columns: { id: true },
    where: and(eq(table.id, id), eq(table.userId, user.id)),
  });
  if (!existing) return notFound();
  let newKey: string | null = null;
  try {
    const stored = await storePhoto(req, "project-photos", user.id);
    if (stored.fail) return stored.fail;
    newKey = stored.key;
    // Swap in one statement and read back the key it replaced, so two uploads at once each
    // delete only the file they actually replaced.
    const [row] = await db()
      .update(table)
      .set({ imageKey: newKey })
      .where(and(eq(table.id, id), eq(table.userId, user.id)))
      // A subquery in RETURNING sees the row as it was before this UPDATE: the replaced key.
      .returning({ old: sql<string | null>`(SELECT image_key FROM projects WHERE id = ${id})` });
    if (!row) {
      await deleteObject(newKey);
      return notFound();
    }
    if (row.old && row.old !== newKey) await deleteObject(row.old);
    return NextResponse.json({ ok: true, imageUrl: fileUrl(newKey) });
  } catch (err) {
    if (newKey) await deleteObject(newKey);
    return serverError(err);
  }
}
