import { NextResponse } from "next/server";
import { changePassword, issueToken, setSessionCookie, usingBearer } from "@/lib/auth";
import { requireUser } from "@/lib/api";

export const runtime = "nodejs";

export async function POST(req: Request) {
  const { user, fail } = await requireUser({ allowTemporaryPassword: true });
  if (fail) return fail;
  const { currentPassword, newPassword } = await req.json().catch(() => ({}));
  if (!currentPassword || !newPassword)
    return NextResponse.json({ error: "Current and new password required" }, { status: 400 });
  try {
    const updated = await changePassword(user, String(currentPassword), String(newPassword));
    // Re-issue the token so it no longer carries the change-required flag:
    // in the body for the app, as the cookie for the website.
    if (await usingBearer()) {
      return NextResponse.json({ ok: true, token: await issueToken(updated) });
    }
    await setSessionCookie(updated);
    return NextResponse.json({ ok: true });
  } catch (err) {
    return NextResponse.json(
      { error: err instanceof Error ? err.message : "Password change failed" },
      { status: 400 }
    );
  }
}
