"use client";

import { useRouter } from "next/navigation";
import { useState } from "react";
import type { Yarn } from "@/lib/mock";
import { plural } from "@/lib/wording";

// Shown on a finished project with yarn still on it: take the skeins it used out of the stash.
export function UseUpYarn({ projectId, yarns }: { projectId: string; yarns: Yarn[] }) {
  const router = useRouter();
  const [used, setUsed] = useState<Record<string, number>>(
    // Start at 0: the stash may hold more than this project used.
    Object.fromEntries(yarns.map((y) => [y.id, 0]))
  );
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [done, setDone] = useState<string | null>(null);

  async function apply() {
    if (!Object.values(used).some((n) => n > 0)) {
      setError("Set how many skeins you used first.");
      return;
    }
    setBusy(true);
    setError(null);
    const res = await fetch(`/api/projects/${projectId}/use-yarn`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        yarns: Object.entries(used)
          .filter(([, n]) => n > 0)
          .map(([yarnId, skeinsUsed]) => ({ yarnId, skeinsUsed })),
      }),
    });
    const json = await res.json().catch(() => ({}));
    setBusy(false);
    if (!res.ok) {
      setError(json.error ?? "Couldn't update the stash");
      return;
    }
    setDone(
      `Stash updated${json.deleted ? `: ${plural(json.deleted, "yarn")} used up completely` : ""}.`
    );
    router.refresh();
  }

  if (done) return <p className="card p-5 text-sm text-ink">{done}</p>;

  return (
    <section className="card space-y-4 p-6">
      <div>
        <p className="text-xs uppercase tracking-wider text-muted">Finished</p>
        <h2 className="font-display text-2xl">Take the yarn you used out of your stash?</h2>
        <p className="mt-1 text-sm text-muted">Yarn you use up completely is removed; leftovers stay.</p>
      </div>
      <ul className="space-y-2">
        {yarns.map((y) => (
          <li key={y.id} className="flex items-center justify-between gap-3">
            <span>
              {y.colorway} <span className="text-muted">· {y.brand} · has {plural(y.skeins, "skein")}</span>
            </span>
            <label className="flex items-center gap-2 text-sm">
              Used
              <input
                type="number"
                min={0}
                max={y.skeins}
                value={used[y.id] ?? 0}
                onChange={(e) =>
                  setUsed((u) => ({ ...u, [y.id]: Math.max(0, Math.min(y.skeins, Number(e.target.value) || 0)) }))
                }
                className="w-20 rounded-xl border border-border bg-white px-3 py-1.5 text-right"
              />
            </label>
          </li>
        ))}
      </ul>
      {error && <p className="text-sm text-accent-rose">{error}</p>}
      <button type="button" onClick={apply} disabled={busy} className="btn-grad disabled:opacity-60">
        {busy ? "Updating…" : "Update stash"}
      </button>
    </section>
  );
}
