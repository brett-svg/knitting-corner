// A small in-memory rate limiter for the auth endpoints. The service runs as one replica,
// so memory is enough; with more replicas this would move to Postgres or Redis.

import { NextResponse } from "next/server";

const hits = new Map<string, number[]>();

// True when `key` is still under `max` hits in the last `windowMs`; records the hit either way.
export function allow(key: string, max: number, windowMs: number, now = Date.now()): boolean {
  const recent = (hits.get(key) ?? []).filter((t) => now - t < windowMs);
  recent.push(now);
  hits.set(key, recent);
  // Keep the map from growing without bound.
  if (hits.size > 10_000) {
    for (const [k, times] of hits) {
      if (times.every((t) => now - t >= windowMs)) hits.delete(k);
    }
  }
  return recent.length <= max;
}

// The caller's IP. Railway's proxy puts the client first in x-forwarded-for.
export function clientIp(req: Request): string {
  return req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() || "unknown";
}

export const tooManyRequests = () =>
  NextResponse.json(
    { error: "Too many attempts. Wait a few minutes and try again." },
    { status: 429, headers: { "retry-after": "300" } }
  );

const MINUTE = 60_000;

// Sign-in: per IP and per email, so neither spraying many accounts nor hammering one works.
export function allowSignIn(req: Request, email: string): boolean {
  return (
    allow(`signin:ip:${clientIp(req)}`, 30, 10 * MINUTE) &&
    allow(`signin:email:${email.trim().toLowerCase()}`, 10, 10 * MINUTE)
  );
}

export function allowSignUp(req: Request): boolean {
  return allow(`signup:ip:${clientIp(req)}`, 10, 60 * MINUTE);
}

export function allowInviteCheck(req: Request): boolean {
  return allow(`invite:ip:${clientIp(req)}`, 30, 10 * MINUTE);
}

// For tests.
export function resetRateLimits() {
  hits.clear();
}
