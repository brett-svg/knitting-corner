import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { alertServerError, errorKind, resetAlertThrottle, routeFromStack } from "@/lib/alerts";

describe("server error alerts", () => {
  const fetchMock = vi.fn(async () => new Response("ok"));

  beforeEach(() => {
    resetAlertThrottle();
    fetchMock.mockClear();
    vi.stubGlobal("fetch", fetchMock);
    vi.stubEnv("NTFY_TOPIC", "purlfolio-test-0123456789abcdef");
  });
  afterEach(() => {
    vi.unstubAllGlobals();
    vi.unstubAllEnvs();
  });

  it("sends the place and kind, never the message", async () => {
    const err = Object.assign(new Error("duplicate key: lynn@example.com"), { code: "23505" });
    expect(await alertServerError("/api/yarns", err)).toBe(true);
    const [url, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe("https://ntfy.sh/purlfolio-test-0123456789abcdef");
    expect(String(init.body)).toBe("Error 23505 in /api/yarns. Details are in the Railway logs.");
    expect(String(init.body)).not.toContain("@");
  });

  it("sends one alert per place and kind every 15 minutes", async () => {
    const t = 1_000_000;
    expect(await alertServerError("/api/a", new TypeError("x"), t)).toBe(true);
    expect(await alertServerError("/api/a", new TypeError("y"), t + 60_000)).toBe(false);
    expect(await alertServerError("/api/b", new TypeError("x"), t + 60_000)).toBe(true);
    expect(await alertServerError("/api/a", new TypeError("x"), t + 16 * 60_000)).toBe(true);
    expect(fetchMock).toHaveBeenCalledTimes(3);
  });

  it("does nothing without a sensible topic", async () => {
    vi.stubEnv("NTFY_TOPIC", "");
    expect(await alertServerError("/api/a", new Error("x"))).toBe(false);
    vi.stubEnv("NTFY_TOPIC", "short");
    expect(await alertServerError("/api/a", new Error("x"))).toBe(false);
    vi.stubEnv("NTFY_TOPIC", "../../evil/path/that/is/long-enough");
    expect(await alertServerError("/api/a", new Error("x"))).toBe(false);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("reads the route from a stack trace and keeps error kinds short", () => {
    const err = new Error("boom");
    err.stack = "Error: boom\n    at POST (/app/.next/server/app/api/projects/[id]/use-yarn/route.js:1:2)";
    expect(routeFromStack(err)).toBe("/api/projects/[id]/use-yarn");
    expect(routeFromStack("nope")).toBeNull();
    expect(errorKind(Object.assign(new Error("x"), { code: "some long message code" }))).toBe("Error");
    expect(errorKind("text")).toBe("string");
  });
});
