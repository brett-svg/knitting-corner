// Invite codes: the rules, kept free of the database so they can be unit tested.
// The database side lives in lib/auth.ts (signUp) and app/api/invites.

import { randomInt } from "node:crypto";

// No 0/O, 1/I/L: codes get read off a screen or a printed QR caption.
const ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

// Eight random characters (about 39 bits), shown as "ABCD-EFGH".
export function generateCode(): string {
  let s = "";
  for (let i = 0; i < 8; i++) s += ALPHABET[randomInt(ALPHABET.length)];
  return s;
}

// What gets stored and compared: uppercase letters and digits only, so
// "abcd-efgh", "ABCD EFGH" and "ABCDEFGH" are the same code.
export function normalizeCode(input: unknown): string {
  return String(input ?? "")
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, "");
}

export function displayCode(code: string): string {
  return code.length === 8 ? `${code.slice(0, 4)}-${code.slice(4)}` : code;
}

export type InviteState = {
  maxUses: number;
  uses: number;
  expiresAt: Date | null;
  revokedAt: Date | null;
};

export type InviteStatus = "open" | "revoked" | "expired" | "full";

export function inviteStatus(invite: InviteState, now = new Date()): InviteStatus {
  if (invite.revokedAt) return "revoked";
  if (invite.expiresAt && invite.expiresAt <= now) return "expired";
  if (invite.uses >= invite.maxUses) return "full";
  return "open";
}

// What someone trying to sign up with the code is told. Deliberately the same
// for a code that never existed and one that was turned off.
export function inviteProblem(status: InviteStatus | "missing"): string | null {
  switch (status) {
    case "open":
      return null;
    case "expired":
      return "That invite code has expired. Ask whoever invited you for a new one.";
    case "full":
      return "That invite code has been used as many times as it allows. Ask whoever invited you for a new one.";
    case "revoked":
    case "missing":
      return "That invite code isn't valid. Check it and try again.";
  }
}

// People who can create invites: comma-separated ADMIN_EMAILS.
export function isAdminEmail(email: string, list = process.env.ADMIN_EMAILS): boolean {
  if (!list) return false;
  return list
    .split(",")
    .map((e) => e.trim().toLowerCase())
    .filter(Boolean)
    .includes(email.trim().toLowerCase());
}

// Limits for the create form, enforced on the server too.
export const MAX_USES_LIMIT = 500;
export const MAX_DAYS_LIMIT = 90;

export function parseInviteInput(body: unknown):
  | { ok: true; label: string; maxUses: number; days: number }
  | { ok: false; error: string } {
  const b = (body ?? {}) as Record<string, unknown>;
  const label = String(b.label ?? "").trim().slice(0, 80);
  const maxUses = Number(b.maxUses);
  const days = Number(b.days);
  if (!label) return { ok: false, error: "Give the invite a name, like “Fall retreat”." };
  if (!Number.isInteger(maxUses) || maxUses < 1 || maxUses > MAX_USES_LIMIT)
    return { ok: false, error: `Number of people must be between 1 and ${MAX_USES_LIMIT}.` };
  if (!Number.isInteger(days) || days < 1 || days > MAX_DAYS_LIMIT)
    return { ok: false, error: `Days must be between 1 and ${MAX_DAYS_LIMIT}.` };
  return { ok: true, label, maxUses, days };
}
