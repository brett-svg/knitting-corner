// Object storage on Railway Buckets (S3-compatible). Buckets are private;
// files are served through /api/files/[...key], which checks ownership.

import {
  DeleteObjectCommand,
  GetObjectCommand,
  ListObjectsV2Command,
  PutObjectCommand,
  S3Client,
} from "@aws-sdk/client-s3";

export function hasStorage(): boolean {
  return Boolean(
    process.env.S3_BUCKET &&
      process.env.S3_ENDPOINT &&
      process.env.S3_ACCESS_KEY_ID &&
      process.env.S3_SECRET_ACCESS_KEY
  );
}

const g = globalThis as unknown as { __kcS3?: S3Client };

function client(): S3Client {
  if (!g.__kcS3) {
    if (!hasStorage()) throw new Error("S3_* storage env vars are not set");
    g.__kcS3 = new S3Client({
      endpoint: process.env.S3_ENDPOINT,
      region: process.env.S3_REGION || "auto",
      credentials: {
        accessKeyId: process.env.S3_ACCESS_KEY_ID!,
        secretAccessKey: process.env.S3_SECRET_ACCESS_KEY!,
      },
      forcePathStyle: process.env.S3_FORCE_PATH_STYLE === "true",
    });
  }
  return g.__kcS3;
}

const bucket = () => process.env.S3_BUCKET!;

export const OBJECT_KINDS = ["yarn-photos", "pattern-pdfs", "pattern-covers", "project-photos"] as const;
type ObjectKind = (typeof OBJECT_KINDS)[number];

// Keys are namespaced by owner: <kind>/<userId>/<uuid>.<ext>
export function objectKey(kind: ObjectKind, userId: string, ext: string) {
  return `${kind}/${userId}/${crypto.randomUUID()}.${ext.replace(/^\./, "")}`;
}

// The whole key must be one this app made for this user: <kind>/<userId>/<uuid>.<ext>.
// Checking only the user segment would let "yarn-photos/<me>/../../…" through.
export function ownsKey(key: string, userId: string): boolean {
  const parts = key.split("/");
  return (
    parts.length === 3 &&
    (OBJECT_KINDS as readonly string[]).includes(parts[0]) &&
    parts[1] === userId &&
    /^[0-9a-f-]{36}\.[a-z0-9]{1,5}$/.test(parts[2])
  );
}

// Types this app stores and serves. Anything else (HTML, SVG…) could run script on our origin.
export const SAFE_IMAGE_TYPES = ["image/jpeg", "image/png", "image/webp", "image/heic"];

export async function putObject(key: string, body: Buffer, contentType: string) {
  await client().send(
    new PutObjectCommand({ Bucket: bucket(), Key: key, Body: body, ContentType: contentType })
  );
}

export async function getObject(key: string): Promise<{ body: Buffer; contentType: string } | null> {
  try {
    const res = await client().send(new GetObjectCommand({ Bucket: bucket(), Key: key }));
    if (!res.Body) return null;
    const body = Buffer.from(await res.Body.transformToByteArray());
    return { body, contentType: res.ContentType ?? "application/octet-stream" };
  } catch (err) {
    if ((err as { name?: string }).name === "NoSuchKey") return null;
    throw err;
  }
}

export async function getObjectStream(key: string) {
  const res = await client().send(new GetObjectCommand({ Bucket: bucket(), Key: key }));
  return res;
}

// Best-effort; callers don't want a missing file to fail a delete.
export async function deleteObject(key: string | null | undefined) {
  if (!key) return;
  try {
    await client().send(new DeleteObjectCommand({ Bucket: bucket(), Key: key }));
  } catch (err) {
    console.warn("[storage] delete failed:", key, err instanceof Error ? err.message : err);
  }
}

// Removes every file a user owns, by listing their folder under each kind —
// that also catches files no row points at any more. Returns how many were
// deleted. Throws if the bucket can't be listed or a delete fails.
export async function deleteUserObjects(userId: string): Promise<number> {
  if (!hasStorage()) return 0;
  let deleted = 0;
  for (const kind of OBJECT_KINDS) {
    let token: string | undefined;
    do {
      const page = await client().send(
        new ListObjectsV2Command({
          Bucket: bucket(),
          Prefix: `${kind}/${userId}/`,
          ContinuationToken: token,
        })
      );
      // One at a time: batch DeleteObjects trips checksum-header quirks on
      // some S3-compatible stores, and this only runs on account deletion.
      for (const o of page.Contents ?? []) {
        if (!o.Key) continue;
        await client().send(new DeleteObjectCommand({ Bucket: bucket(), Key: o.Key }));
        deleted++;
      }
      token = page.IsTruncated ? page.NextContinuationToken : undefined;
    } while (token);
  }
  return deleted;
}

// URL the browser uses for a stored file.
export function fileUrl(key: string | null | undefined): string | null {
  return key ? `/api/files/${key}` : null;
}
