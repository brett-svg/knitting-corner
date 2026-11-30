import { NextResponse } from "next/server";
import { UserFacingError } from "@/lib/errors";
import { allowSignIn, allowSignUp, tooManyRequests } from "@/lib/rate-limit";
import { hasDb } from "@/lib/db";
import { issueToken, setSessionCookie, signIn } from "@/lib/auth";

export const runtime = "nodejs";

// The website gets a session cookie. Native clients send `{ "token": true }`
// and get the session token back in the body instead (no cookie), which they
// then send as `Authorization: Bearer <token>`.

export async function POST(req: Request) {
  if (!hasDb()) return NextResponse.json({ error: "Database not configured" }, { status: 400 });
  const { email, password, token: wantsToken } = await req.json().catch(() => ({}));
  if (!email || !password)
    return NextResponse.json({ error: "Email and password required" }, { status: 400 });
  if (!allowSignIn(req, String(email))) return tooManyRequests();
  try {
    const user = await signIn(String(email), String(password));
    if (wantsToken === true) {
      return NextResponse.json({ ok: true, user, token: await issueToken(user) });
    }
    await setSessionCookie(user);
    return NextResponse.json({ ok: true, user });
  } catch (err) {
    if (err instanceof UserFacingError)
      return NextResponse.json({ error: err.message }, { status: err.status });
    console.error("[signin]", err);
    return NextResponse.json({ error: "Sign in failed. Try again." }, { status: 500 });
  }
}
