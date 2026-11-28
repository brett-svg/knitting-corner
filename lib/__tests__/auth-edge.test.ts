import { beforeAll, describe, expect, it } from "vitest";
import { bearerToken, signSession, verifySession } from "@/lib/auth-edge";

describe("bearerToken", () => {
  it("pulls the token out of an Authorization header", () => {
    expect(bearerToken("Bearer abc.def.ghi")).toBe("abc.def.ghi");
    expect(bearerToken("bearer abc.def.ghi ")).toBe("abc.def.ghi");
  });

  it("ignores missing, empty and non-Bearer headers", () => {
    expect(bearerToken(null)).toBeNull();
    expect(bearerToken(undefined)).toBeNull();
    expect(bearerToken("")).toBeNull();
    expect(bearerToken("Bearer")).toBeNull();
    expect(bearerToken("Bearer ")).toBeNull();
    expect(bearerToken("Basic dXNlcjpwYXNz")).toBeNull();
    expect(bearerToken("Bearer two tokens")).toBeNull();
  });
});

describe("session tokens", () => {
  beforeAll(() => {
    process.env.AUTH_SECRET = "test-secret-that-is-at-least-32-characters-long";
  });

  it("round-trips through sign and verify, as the app's Bearer token does", async () => {
    const token = await signSession({ id: "u1", email: "a@b.co", mustChangePassword: true }, 30);
    expect(await verifySession(bearerToken(`Bearer ${token}`)!)).toEqual({
      id: "u1",
      email: "a@b.co",
      mustChangePassword: true,
    });
  });

  it("rejects a tampered token", async () => {
    const token = await signSession({ id: "u1", email: "a@b.co" }, 30);
    expect(await verifySession(token.slice(0, -2) + "xx")).toBeNull();
  });
});
