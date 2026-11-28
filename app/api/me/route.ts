import { NextResponse } from "next/server";
import { clearSessionCookie, deleteAccount } from "@/lib/auth";
import { requireUser, serverError } from "@/lib/api";
import { getStats } from "@/lib/data";
import { deleteUserObjects } from "@/lib/storage";

export const runtime = "nodejs";
export const maxDuration = 60;

// The signed-in user and a few stash totals (for the app's home screen).
export async function GET() {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  try {
    return NextResponse.json({ user, stats: await getStats() });
  } catch (err) {
    return serverError(err);
  }
}

// Deletes the account and everything in it. Body: { "password": "..." }.
// Required by App Store guideline 5.1.1(v) for any app that offers sign-up.
export async function DELETE(req: Request) {
  const { user, fail } = await requireUser();
  if (fail) return fail;
  const { password } = await req.json().catch(() => ({}));
  if (!password) return NextResponse.json({ error: "Password required" }, { status: 400 });

  try {
    await deleteAccount(user, String(password));
  } catch (err) {
    if (err instanceof Error && err.message === "Password is incorrect.")
      return NextResponse.json({ error: err.message }, { status: 403 });
    return serverError(err);
  }

  // The account is gone either way; a storage hiccup leaves orphaned files
  // (logged) rather than failing a deletion the user can't retry.
  try {
    await deleteUserObjects(user.id);
  } catch (err) {
    console.error("[account] file cleanup failed for", user.id, err);
  }
  await clearSessionCookie();
  return NextResponse.json({ ok: true });
}
