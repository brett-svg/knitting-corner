"use client";

import { useEffect, useRef, useState } from "react";

// A tap-to-count row counter for a project. Saves a moment after the last tap, so quick
// tapping sends one request, not dozens. The app has the same counter.
export function RowCounter({ projectId, initial }: { projectId: string; initial: number }) {
  const [rows, setRows] = useState(initial);
  const [error, setError] = useState<string | null>(null);
  const saved = useRef(initial);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);

  useEffect(() => {
    if (rows === saved.current) return;
    if (timer.current) clearTimeout(timer.current);
    timer.current = setTimeout(async () => {
      const res = await fetch(`/api/projects/${projectId}`, {
        method: "PATCH",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ rowCount: rows }),
      });
      if (res.ok) {
        saved.current = rows;
        setError(null);
      } else {
        setError("Couldn't save the count. It'll try again on your next tap.");
      }
    }, 700);
    return () => {
      if (timer.current) clearTimeout(timer.current);
    };
  }, [rows, projectId]);

  return (
    <section className="card flex flex-wrap items-center justify-between gap-4 p-6">
      <div>
        <p className="text-xs uppercase tracking-wider text-muted">Row counter</p>
        <p className="font-display text-6xl tabular-nums" aria-live="polite">
          {rows}
        </p>
        {error && <p className="text-sm text-accent-rose">{error}</p>}
      </div>
      <div className="flex items-center gap-3">
        <button
          type="button"
          onClick={() => setRows((r) => Math.max(0, r - 1))}
          className="btn-ghost h-14 w-14 text-2xl"
          aria-label="One row back"
        >
          −
        </button>
        <button
          type="button"
          onClick={() => setRows((r) => r + 1)}
          className="btn-grad h-16 px-8 text-lg"
          aria-label="Add a row"
        >
          + Row
        </button>
        <button
          type="button"
          onClick={() => {
            if (rows > 0 && confirm("Reset the row counter to 0?")) setRows(0);
          }}
          className="text-sm text-muted hover:text-ink"
        >
          Reset
        </button>
      </div>
    </section>
  );
}
