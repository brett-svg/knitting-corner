"use client";

import { useState } from "react";

const inputClass =
  "mt-1.5 w-full rounded-xl border border-border bg-white px-3.5 py-2.5 text-ink outline-none transition placeholder:text-muted/70 focus:border-accent-rose focus:shadow-[0_0_0_4px_rgba(251,113,133,0.15)]";

// Two steps on purpose: reveal, then confirm with the password.
export function DeleteAccountButton() {
  const [open, setOpen] = useState(false);
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const res = await fetch("/api/me", {
        method: "DELETE",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ password }),
      });
      const json = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(json.error ?? "Couldn't delete the account");
      // Full navigation so the server re-renders without the (now cleared) session.
      window.location.href = "/login";
    } catch (err) {
      setError(err instanceof Error ? err.message : "Failed");
      setBusy(false);
    }
  }

  if (!open) {
    return (
      <button
        onClick={() => setOpen(true)}
        className="inline-flex items-center justify-center rounded-full border border-accent-rose/50 bg-white/70 px-5 py-2.5 text-sm font-medium text-accent-rose transition hover:bg-accent-rose/10"
      >
        Delete account…
      </button>
    );
  }

  return (
    <form onSubmit={submit} className="space-y-3">
      <p className="rounded-xl border border-accent-rose/50 bg-accent-rose/10 px-3 py-2 text-sm text-ink">
        This permanently deletes your account and everything in it — yarns, photos, patterns,
        PDFs, projects and tools. It can&apos;t be undone.
      </p>
      <label className="block text-sm">
        <span className="text-xs font-medium uppercase tracking-wider text-muted">
          Enter your password to confirm
        </span>
        <input
          type="password"
          required
          autoComplete="current-password"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          className={inputClass}
        />
      </label>
      <div className="flex flex-wrap items-center gap-3">
        <button
          type="submit"
          disabled={busy || !password}
          className="inline-flex items-center justify-center rounded-full bg-accent-rose px-5 py-2.5 text-sm font-medium text-white transition disabled:opacity-60"
        >
          {busy ? "Deleting…" : "Delete my account"}
        </button>
        <button
          type="button"
          disabled={busy}
          onClick={() => {
            setOpen(false);
            setPassword("");
            setError(null);
          }}
          className="btn-ghost"
        >
          Cancel
        </button>
        {error && <p className="text-xs text-accent-rose">{error}</p>}
      </div>
    </form>
  );
}
