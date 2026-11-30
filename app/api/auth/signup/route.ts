import { NextResponse } from "next/server";
import { hasDb } from "@/lib/db";
import { issueToken, setSessionCookie, signUp } from "@/lib/auth";

export const runtime = "nodejs";

// The website gets a session cookie. Native clients send `{ "token": true }`
// and get the session token back in the body instead (no cookie), which they
// then send as `Authorization: Bearer <token>`.

export async function POST(req: Request) {
  if (!hasDb()) return NextResponse.json({ error: "Database not configured" }, { status: 400 });
  const { email, password, invite, token: wantsToken } = await req.json().catch(() => ({}));
  if (!email || !password)
    return NextResponse.json({ error: "Email and password required" }, { status: 400 });
  try {
    const user = await signUp(String(email), String(password), invite);
    if (wantsToken === true) {
      return NextResponse.json({ ok: true, user, token: await issueToken(user) });
    }
    await setSessionCookie(user);
    return NextResponse.json({ ok: true, user });
  } catch (err) {
    return NextResponse.json(
      { error: err instanceof Error ? err.message : "Sign up failed" },
      { status: 400 }
    );
  }
}
