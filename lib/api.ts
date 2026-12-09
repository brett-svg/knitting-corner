// Shared bits for route handlers.

import { NextResponse } from "next/server";
import { UserFacingError } from "@/lib/errors";
export { UserFacingError };
import { getUser, isAdmin, type SessionUser } from "@/lib/auth";
import { and, eq } from "drizzle-orm";
import { db, hasDb, schema } from "@/lib/db";
import { alertServerError, routeFromStack } from "@/lib/alerts";

export const notConfigured = () =>
  NextResponse.json({ error: "Database not configured" }, { status: 400 });

export const unauthorized = () =>
  NextResponse.json({ error: "Not signed in" }, { status: 401 });

export const notFound = () => NextResponse.json({ error: "Not found" }, { status: 404 });

// Logs the details; the client gets a generic message, so SQL, constraint names and
// library internals never leave the server. Errors meant for people use UserFacingError.
export function serverError(err: unknown) {
  if (err instanceof UserFacingError) {
    return NextResponse.json({ error: err.message }, { status: err.status });
  }
  console.error("[api]", err);
  // Not awaited: the person gets their reply now; the alert goes out on its own.
  void alertServerError(routeFromStack(err) ?? "an API route", err);
  return NextResponse.json({ error: "Something went wrong. Try again." }, { status: 500 });
}


// Returns the user, or the response to send instead.
// Middleware also enforces the temporary-password rule, but its matcher skips some paths
// (anything with a dot), so routes check it too. Only the change-password route opts out.
export async function requireUser(options: { allowTemporaryPassword?: boolean } = {}): Promise<
  { user: SessionUser; fail: null } | { user: null; fail: NextResponse }
> {
  if (!hasDb()) return { user: null, fail: notConfigured() };
  const user = await getUser();
  if (!user) return { user: null, fail: unauthorized() };
  if (user.mustChangePassword && !options.allowTemporaryPassword) {
    return {
      user: null,
      fail: NextResponse.json({ error: "Password change required" }, { status: 403 }),
    };
  }
  return { user, fail: null };
}

// A storage location id from a request: null for "none", the id if this user owns it.
// Throws a 404-style UserFacingError for someone else's (or a made-up) bin.
export async function ownedLocationId(userId: string, value: unknown): Promise<string | null> {
  if (value === null || value === undefined || value === "") return null;
  if (typeof value !== "string") throw new UserFacingError("Unknown bin", 404);
  const [row] = await db()
    .select({ id: schema.storageLocations.id })
    .from(schema.storageLocations)
    .where(and(eq(schema.storageLocations.id, value), eq(schema.storageLocations.userId, userId)));
  if (!row) throw new UserFacingError("Unknown bin", 404);
  return row.id;
}

// Limits for image uploads sent as data URLs (label photos, yarn photos).
export const MAX_IMAGES = 4;
export const MAX_IMAGE_BYTES = 10 * 1024 * 1024;

// Rejects too many images or any that's too big (base64 is ~4/3 of the bytes).
export function imagesProblem(images: unknown[]): string | null {
  if (images.length > MAX_IMAGES) return `At most ${MAX_IMAGES} photos at a time.`;
  for (const img of images) {
    if (typeof img !== "string") return "Photos must be data URLs.";
    if (img.length > (MAX_IMAGE_BYTES * 4) / 3 + 100) return "A photo is too large (10 MB max).";
  }
  return null;
}

// Like requireUser, but only for people in ADMIN_EMAILS. Others get a 404 so
// the admin routes don't advertise themselves.
export async function requireAdmin(): Promise<
  { user: SessionUser; fail: null } | { user: null; fail: NextResponse }
> {
  const result = await requireUser();
  if (result.fail) return result;
  if (!isAdmin(result.user)) return { user: null, fail: notFound() };
  return result;
}

export function str(v: unknown): string | null {
  const s = String(v ?? "").trim();
  return s ? s : null;
}
export function num(v: unknown): number | null {
  if (v === null || v === undefined || v === "") return null;
  const n = Number(v);
  return Number.isFinite(n) ? n : null;
}
