// Email + password auth. The website keeps the signed session token in an
// httpOnly cookie; native clients send the same token as a Bearer header.
// Passwords: Node's built-in scrypt. Sessions: HS256 JWT via jose.
// Server-only — middleware uses lib/auth-edge.ts instead.

import { cookies, headers } from "next/headers";
import { randomBytes, scrypt as scryptCb, timingSafeEqual } from "node:crypto";
import { promisify } from "node:util";
import { and, eq, gt, isNull, lt, or, sql } from "drizzle-orm";
import { inviteProblem, inviteStatus, isAdminEmail, normalizeCode } from "@/lib/invites";
import { UserFacingError } from "@/lib/errors";
import { db, hasDb, schema } from "@/lib/db";
import {
  bearerToken,
  COOKIE_NAME,
  signSession,
  verifySession,
  type SessionUser,
} from "@/lib/auth-edge";

const scrypt = promisify(scryptCb);
export const SESSION_DAYS = 30;

export type { SessionUser };

export async function hashPassword(password: string): Promise<string> {
  const salt = randomBytes(16).toString("hex");
  const key = (await scrypt(password, salt, 64)) as Buffer;
  return `scrypt$${salt}$${key.toString("hex")}`;
}

// A real hash of nothing in particular, for timing-equal checks against unknown emails.
let dummy: Promise<string> | null = null;
function dummyHash(): Promise<string> {
  dummy ??= hashPassword(randomBytes(16).toString("hex"));
  return dummy;
}

export async function verifyPassword(password: string, stored: string): Promise<boolean> {
  const [algo, salt, hex] = stored.split("$");
  if (algo !== "scrypt" || !salt || !hex) return false;
  const key = (await scrypt(password, salt, 64)) as Buffer;
  const expected = Buffer.from(hex, "hex");
  return key.length === expected.length && timingSafeEqual(key, expected);
}

// Comma-separated allowlist. Unset or empty means nobody is listed: sign-up then needs an
// invite code (or an allowed_emails row). Invite-only is the default, never open sign-up.
export function emailAllowed(email: string): boolean {
  const list = process.env.ALLOWED_EMAILS;
  if (!list) return false;
  const allowed = list.split(",").map((e) => e.trim().toLowerCase()).filter(Boolean);
  return allowed.includes(email.toLowerCase());
}

export function isAdmin(user: SessionUser | null): boolean {
  return Boolean(user && isAdminEmail(user.email));
}

// Token for native clients — same format and lifetime as the cookie.
export async function issueToken(user: SessionUser): Promise<string> {
  return signSession(user, SESSION_DAYS);
}

export async function setSessionCookie(user: SessionUser) {
  const token = await signSession(user, SESSION_DAYS);
  const store = await cookies();
  store.set(COOKIE_NAME, token, {
    httpOnly: true,
    sameSite: "lax",
    secure: process.env.NODE_ENV === "production",
    path: "/",
    maxAge: SESSION_DAYS * 24 * 60 * 60,
  });
}

export async function clearSessionCookie() {
  const store = await cookies();
  store.set(COOKIE_NAME, "", { path: "/", maxAge: 0 });
}

// True when the current request authenticated with a Bearer header (the app)
// rather than the cookie (the website).
export async function usingBearer(): Promise<boolean> {
  return bearerToken((await headers()).get("authorization")) !== null;
}

// Who is signed in, per the Bearer header or else the cookie. A Bearer header
// that's present wins outright — a bad one doesn't fall back to the cookie.
// Null in demo mode (no DATABASE_URL).
export async function getUser(): Promise<SessionUser | null> {
  if (!hasDb()) return null;
  const bearer = bearerToken((await headers()).get("authorization"));
  const token = bearer ?? (await cookies()).get(COOKIE_NAME)?.value;
  if (!token) return null;
  return verifySession(token);
}

// Who may create an account: anyone when ALLOWED_EMAILS is unset; otherwise an
// email in that list or in the allowed_emails table, or anyone with an open
// invite code. Joining with a code puts the email on the table. Everything runs
// in one transaction, so a failed sign-up doesn't use up a spot on the invite.
export async function signUp(
  email: string,
  password: string,
  inviteCode?: unknown
): Promise<SessionUser> {
  const normalized = email.trim().toLowerCase();
  if (!normalized.includes("@") || normalized.length > 254)
    throw new UserFacingError("Enter a valid email address.");
  if (password.length < 8) throw new UserFacingError("Password must be at least 8 characters.");
  if (password.length > 200) throw new UserFacingError("That password is too long.");
  const code = normalizeCode(inviteCode);
  const { invites, allowedEmails, users } = schema;

  return db().transaction(async (tx) => {
    let inviteId: string | null = null;
    const listed =
      emailAllowed(normalized) ||
      Boolean(
        await tx.query.allowedEmails.findFirst({ where: eq(allowedEmails.email, normalized) })
      );
    if (!listed) {
      if (!code) {
        throw new UserFacingError("Knit Corner is invite-only for now. Enter the invite code you were given.");
      }
      // Claim a spot atomically: two people can't both take the last one.
      const [claimed] = await tx
        .update(invites)
        .set({ uses: sql`${invites.uses} + 1` })
        .where(
          and(
            eq(invites.code, code),
            isNull(invites.revokedAt),
            or(isNull(invites.expiresAt), gt(invites.expiresAt, sql`now()`)),
            lt(invites.uses, invites.maxUses)
          )
        )
        .returning({ id: invites.id });
      if (!claimed) {
        const invite = await tx.query.invites.findFirst({ where: eq(invites.code, code) });
        throw new UserFacingError(inviteProblem(invite ? inviteStatus(invite) : "missing") ?? "Sign up failed");
      }
      inviteId = claimed.id;
    }

    // Checked only after the allowlist/invite step, so strangers can't use sign-up to learn
    // which emails have accounts. The unique index still catches a simultaneous double submit.
    const existing = await tx.query.users.findFirst({ where: eq(users.email, normalized) });
    if (existing) throw new UserFacingError("An account with that email already exists.");
    let row: { id: string; email: string };
    try {
      [row] = await tx
        .insert(users)
        .values({ email: normalized, passwordHash: await hashPassword(password) })
        .returning({ id: users.id, email: users.email });
    } catch (err) {
      const code = (err as { code?: string; cause?: { code?: string } }).cause?.code ?? (err as { code?: string }).code;
      if (code === "23505") throw new UserFacingError("An account with that email already exists.");
      throw err;
    }
    if (inviteId) {
      await tx.insert(allowedEmails).values({ email: normalized, inviteId }).onConflictDoNothing();
    }
    return row;
  });
}

export async function signIn(email: string, password: string): Promise<SessionUser> {
  const normalized = email.trim().toLowerCase();
  const row = await db().query.users.findFirst({ where: eq(schema.users.email, normalized) });
  // Same error, and the same scrypt work, either way, so neither the message nor the timing
  // reveals which emails have accounts.
  const ok = await verifyPassword(password, row?.passwordHash ?? (await dummyHash()));
  if (!row || !ok) throw new UserFacingError("Email or password is incorrect.", 401);
  return { id: row.id, email: row.email, mustChangePassword: row.mustChangePassword };
}

export async function changePassword(
  user: SessionUser,
  currentPassword: string,
  newPassword: string
): Promise<SessionUser> {
  if (newPassword.length < 8) throw new Error("New password must be at least 8 characters.");
  if (newPassword === currentPassword)
    throw new Error("New password must be different from the current one.");
  const row = await db().query.users.findFirst({ where: eq(schema.users.id, user.id) });
  if (!row || !(await verifyPassword(currentPassword, row.passwordHash)))
    throw new Error("Current password is incorrect.");
  await db()
    .update(schema.users)
    .set({ passwordHash: await hashPassword(newPassword), mustChangePassword: false })
    .where(eq(schema.users.id, user.id));
  return { id: row.id, email: row.email, mustChangePassword: false };
}

// Permanently deletes the account after re-checking the password. Every
// user-owned table cascades from `users`, so one delete clears the database;
// stored files (photos, PDFs, covers) are removed by the caller afterwards.
export async function deleteAccount(user: SessionUser, password: string): Promise<void> {
  const row = await db().query.users.findFirst({ where: eq(schema.users.id, user.id) });
  if (!row || !(await verifyPassword(password, row.passwordHash)))
    throw new Error("Password is incorrect.");
  await db().transaction(async (tx) => {
    await tx.delete(schema.users).where(eq(schema.users.id, user.id));
    // Their email shouldn't linger on the allowlist either.
    await tx.delete(schema.allowedEmails).where(eq(schema.allowedEmails.email, row.email));
  });
}
