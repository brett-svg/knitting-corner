// Shared by the "replace photo" routes for yarn and projects.

import { NextResponse } from "next/server";
import { hasStorage, objectKey, putObject, SAFE_IMAGE_TYPES } from "@/lib/storage";

const MAX = 10 * 1024 * 1024;

// Reads the multipart "photo" field and stores it. Returns the new key, or a response to send.
export async function storePhoto(
  req: Request,
  kind: "yarn-photos" | "project-photos",
  userId: string
): Promise<{ key: string; fail: null } | { key: null; fail: NextResponse }> {
  if (!hasStorage())
    return { key: null, fail: NextResponse.json({ error: "File storage isn't configured" }, { status: 400 }) };
  // Refuse an over-size upload before reading it into memory (the form adds a little overhead).
  const length = Number(req.headers.get("content-length") ?? 0);
  if (length > MAX + 64 * 1024)
    return { key: null, fail: NextResponse.json({ error: "The photo must be under 10 MB" }, { status: 413 }) };
  let photo: File | null = null;
  try {
    const value = (await req.formData()).get("photo");
    if (value instanceof File) photo = value;
  } catch {
    return { key: null, fail: NextResponse.json({ error: "Send the photo as multipart form data" }, { status: 400 }) };
  }
  if (!photo || !SAFE_IMAGE_TYPES.includes(photo.type) || photo.size === 0 || photo.size > MAX) {
    return { key: null, fail: NextResponse.json({ error: "The photo must be a JPEG, PNG, WebP or HEIC under 10 MB" }, { status: 400 }) };
  }
  const ext = photo.type.split("/")[1].replace("jpeg", "jpg");
  const key = objectKey(kind, userId, ext);
  await putObject(key, Buffer.from(await photo.arrayBuffer()), photo.type);
  return { key, fail: null };
}
