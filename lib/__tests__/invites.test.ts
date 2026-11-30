import { describe, expect, it } from "vitest";
import {
  displayCode,
  generateCode,
  inviteProblem,
  inviteStatus,
  isAdminEmail,
  normalizeCode,
  parseInviteInput,
} from "@/lib/invites";

describe("codes", () => {
  it("generates 8 unambiguous characters", () => {
    for (let i = 0; i < 200; i++) {
      const code = generateCode();
      expect(code).toMatch(/^[A-HJKMNP-Z2-9]{8}$/);
    }
  });

  it("normalizes however people type it", () => {
    expect(normalizeCode("abcd-efgh")).toBe("ABCDEFGH");
    expect(normalizeCode(" ABCD EFGH ")).toBe("ABCDEFGH");
    expect(normalizeCode(null)).toBe("");
    expect(displayCode("ABCDEFGH")).toBe("ABCD-EFGH");
  });
});

describe("inviteStatus", () => {
  const now = new Date("2026-12-05T12:00:00Z");
  const base = { maxUses: 40, uses: 3, expiresAt: new Date("2026-12-10T00:00:00Z"), revokedAt: null };

  it("is open with spots left before it expires", () => {
    expect(inviteStatus(base, now)).toBe("open");
    expect(inviteStatus({ ...base, expiresAt: null }, now)).toBe("open");
  });

  it("reports revoked, expired and full, revoked first", () => {
    expect(inviteStatus({ ...base, revokedAt: now, uses: 40 }, now)).toBe("revoked");
    expect(inviteStatus({ ...base, expiresAt: now }, now)).toBe("expired");
    expect(inviteStatus({ ...base, uses: 40 }, now)).toBe("full");
  });

  it("doesn't tell strangers whether a code ever existed", () => {
    expect(inviteProblem("revoked")).toBe(inviteProblem("missing"));
    expect(inviteProblem("open")).toBeNull();
  });
});

describe("admins and input", () => {
  it("matches ADMIN_EMAILS case-insensitively", () => {
    expect(isAdminEmail("Knitter@Example.com", " knitter@example.com, other@x.y")).toBe(true);
    expect(isAdminEmail("knitter@example.com", "")).toBe(false);
    expect(isAdminEmail("knitter@example.com", undefined)).toBe(false);
  });

  it("validates the create form", () => {
    expect(parseInviteInput({ label: " Retreat ", maxUses: 40, days: 14 })).toEqual({
      ok: true,
      label: "Retreat",
      maxUses: 40,
      days: 14,
    });
    expect(parseInviteInput({ label: "", maxUses: 40, days: 14 }).ok).toBe(false);
    expect(parseInviteInput({ label: "R", maxUses: 0, days: 14 }).ok).toBe(false);
    expect(parseInviteInput({ label: "R", maxUses: 40, days: 1.5 }).ok).toBe(false);
  });
});
