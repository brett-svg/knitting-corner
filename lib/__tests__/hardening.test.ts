import { afterEach, describe, expect, it } from "vitest";
import { allow, resetRateLimits } from "@/lib/rate-limit";
import { ownsKey } from "@/lib/storage";
import { emailAllowed } from "@/lib/auth";

describe("rate limiting", () => {
  afterEach(resetRateLimits);

  it("allows up to the limit, then refuses until the window passes", () => {
    const t = 1_000_000;
    for (let i = 0; i < 3; i++) expect(allow("k", 3, 60_000, t + i)).toBe(true);
    expect(allow("k", 3, 60_000, t + 10)).toBe(false);
    expect(allow("k", 3, 60_000, t + 61_000)).toBe(true);
    expect(allow("other", 3, 60_000, t + 10)).toBe(true);
  });
});

describe("ownsKey", () => {
  const me = "11111111-1111-1111-1111-111111111111";
  const file = "0f8fad5b-d9cb-469f-a165-70867728950e.pdf";

  it("accepts this user's keys only", () => {
    expect(ownsKey(`pattern-pdfs/${me}/${file}`, me)).toBe(true);
    expect(ownsKey(`pattern-pdfs/someone-else/${file}`, me)).toBe(false);
  });

  it("rejects traversal and made-up kinds", () => {
    expect(ownsKey(`yarn-photos/${me}/../../pattern-pdfs/victim/${file}`, me)).toBe(false);
    expect(ownsKey(`secrets/${me}/${file}`, me)).toBe(false);
    expect(ownsKey(`yarn-photos/${me}/..`, me)).toBe(false);
  });
});

describe("emailAllowed", () => {
  it("is invite-only when the allowlist is unset", () => {
    const saved = process.env.ALLOWED_EMAILS;
    delete process.env.ALLOWED_EMAILS;
    expect(emailAllowed("anyone@example.com")).toBe(false);
    process.env.ALLOWED_EMAILS = "a@b.c, Me@Example.com";
    expect(emailAllowed("me@example.com")).toBe(true);
    process.env.ALLOWED_EMAILS = saved;
    if (saved === undefined) delete process.env.ALLOWED_EMAILS;
  });
});
