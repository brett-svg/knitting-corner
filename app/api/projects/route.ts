import { NextResponse } from "next/server";
import { and, eq, inArray } from "drizzle-orm";
import { db, schema } from "@/lib/db";
import { requireUser, serverError } from "@/lib/api";
import { getProjects } from "@/lib/data";

export const runtime = "nodejs";

// The client's own calendar day ("2026-12-05") when it sends one, else today in UTC.
function localDay(value: unknown): string {
  return typeof value === "string" && /^\d{4}-\d{2}-\d{2}$/.test(value)
    ? value
    : new Date().toISOString().slice(0, 10);
}

const HEROES = [
  "linear-gradient(135deg,#FFE4E6 0%,#FDBA74 55%,#C084FC 100%)",
  "linear-gradient(135deg,#FDBA74 0%,#FB7185 60%,#9F1239 100%)",
  "linear-gradient(135deg,#E9D5FF 0%,#A78BFA 55%,#60A5FA 100%)",
  "linear-gradient(135deg,#A7F3D0 0%,#5EEAD4 50%,#60A5FA 100%)",
  "linear-gradient(135deg,#FFE4E6 0%,#FBCFE8 50%,#C084FC 100%)",
];

export async function POST(req: Request) {
  const { user, fail } = await requireUser();
  if (fail) return fail;

  const body = await req.json().catch(() => ({}));
  const name = String(body.name ?? "").trim();
  if (!name) return NextResponse.json({ error: "Name is required" }, { status: 400 });

  const patternId: string | null = typeof body.patternId === "string" && body.patternId ? body.patternId : null;
  const yarnIds: string[] = Array.isArray(body.yarnIds)
    ? body.yarnIds.filter((v: unknown): v is string => typeof v === "string").slice(0, 200)
    : [];
  const status: string = body.status ?? "Planned";
  if (!["Planned", "Active", "Paused", "Completed"].includes(status))
    return NextResponse.json({ error: "Unknown status" }, { status: 400 });
  if (patternId) {
    const owned = await db().query.patterns.findFirst({
      columns: { id: true },
      where: and(eq(schema.patterns.id, patternId), eq(schema.patterns.userId, user.id)),
    });
    if (!owned) return NextResponse.json({ error: "Not found" }, { status: 404 });
  }

  try {
    const id = await db().transaction(async (tx) => {
      const [proj] = await tx
        .insert(schema.projects)
        .values({
          userId: user.id,
          name,
          patternId,
          status,
          progress: "0",
          notes: body.notes || null,
          hero: HEROES[Math.floor(Math.random() * HEROES.length)],
          recipient: body.recipient?.trim() || null,
          giftDate: body.giftDate || null,
          finishedAt: status === "Completed" ? localDay(body.finishedOn) : null,
        })
        .returning({ id: schema.projects.id });

      if (yarnIds.length) {
        // Only link yarns the user actually owns.
        const owned = await tx
          .select({ id: schema.yarns.id })
          .from(schema.yarns)
          .where(and(eq(schema.yarns.userId, user.id), inArray(schema.yarns.id, yarnIds)));
        const ids = owned.map((y) => y.id);
        if (ids.length) {
          await tx
            .insert(schema.projectYarns)
            .values(ids.map((yarnId) => ({ projectId: proj.id, yarnId })));
          if (status === "Active") {
            await tx
              .update(schema.yarns)
              .set({ reserved: true })
              .where(inArray(schema.yarns.id, ids));
          }
        }
      }
      return proj.id;
    });
    return NextResponse.json({ ok: true, id });
  } catch (err) {
    return serverError(err);
  }
}

export async function GET() {
  const { fail } = await requireUser();
  if (fail) return fail;
  try {
    return NextResponse.json({ projects: await getProjects() });
  } catch (err) {
    return serverError(err);
  }
}
