import Anthropic from "@anthropic-ai/sdk";
import { NextResponse } from "next/server";
import { requireUser, serverError } from "@/lib/api";
import { resolveWithRavelry } from "@/lib/resolve-yarn";
import { parseClientLabel } from "@/lib/yarn-label";

export const runtime = "nodejs";
export const maxDuration = 30;

// Ravelry canonicalization on its own, for labels the iOS app read on-device.
// Body: { "label": YarnLabel }. Returns { label, ravelry } exactly as the
// matching step of /api/scan-yarn-label does, with the same AI tiebreak, but
// without sending any photo to the server.
export async function POST(req: Request) {
  const { fail } = await requireUser();
  if (fail) return fail;

  const body = await req.json().catch(() => null);
  const label = parseClientLabel(body?.label);
  if (!label) {
    return NextResponse.json({ error: "A label with a brand or product line is required" }, { status: 400 });
  }

  const anthropic = process.env.ANTHROPIC_API_KEY
    ? new Anthropic({ apiKey: process.env.ANTHROPIC_API_KEY })
    : undefined;
  const model = process.env.ANTHROPIC_MODEL || "claude-haiku-4-5";

  try {
    return NextResponse.json(await resolveWithRavelry(label, { anthropic, model }));
  } catch (err) {
    return serverError(err);
  }
}
