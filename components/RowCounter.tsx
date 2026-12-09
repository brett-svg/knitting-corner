"use client";

import { useCallback, useEffect, useRef, useState } from "react";

// A tap-to-count row counter for a project. Saves a moment after the last tap, so quick
// tapping sends one request, not dozens. The app has the same counter.
export function RowCounter({ projectId, initial }: { projectId: string; initial: number }) {
  const [rows, setRows] = useState(initial);
  const [error, setError] = useState<string | null>(null);
  const saved = useRef(initial);
  const latest = useRef(initial);
  latest.current = rows;
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);

  // Sends the count if it changed. keepalive lets it finish even as the page goes away.
  const flush = useCallback(
    async (keepalive = false) => {
      if (timer.current) clearTimeout(timer.current);
      timer.current = null;
      const value = latest.current;
      if (value === saved.current) return;
      try {
        const res = await fetch(`/api/projects/${projectId}`, {
          method: "PATCH",
          headers: { "content-type": "application/json" },
          body: JSON.stringify({ rowCount: value }),
          keepalive,
        });
        if (!res.ok) throw new Error(String(res.status));
        saved.current = value;
        setError(null);
      } catch {
        setError("Couldn't save the count. It'll try again on your next tap.");
      }
    },
    [projectId]
  );

  // Save a moment after the last tap.
  useEffect(() => {
    if (rows === saved.current) return;
    if (timer.current) clearTimeout(timer.current);
    timer.current = setTimeout(() => void flush(), 700);
  }, [rows, flush]);

  // Leaving the page (a link, closing the tab) sends taps that haven't gone yet.
  useEffect(() => {
    const onHide = () => void flush(true);
    window.addEventListener("pagehide", onHide);
    return () => {
      window.removeEventListener("pagehide", onHide);
      void flush(true);
    };
  }, [flush]);

  // Coming back to the tab: pick up counts made in the app meanwhile, unless this page has
  // taps of its own still to send.
  useEffect(() => {
    async function refresh() {
      if (document.visibilityState !== "visible" || latest.current !== saved.current) return;
      try {
        const res = await fetch(`/api/projects/${projectId}`, { cache: "no-store" });
        if (!res.ok) return;
        const server = (await res.json())?.project?.rowCount;
        if (typeof server === "number" && latest.current === saved.current) {
          saved.current = server;
          setRows(server);
        }
      } catch {
        // Offline: keep what's shown.
      }
    }
    document.addEventListener("visibilitychange", refresh);
    return () => document.removeEventListener("visibilitychange", refresh);
  }, [projectId]);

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
