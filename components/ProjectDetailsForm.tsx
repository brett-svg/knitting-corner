"use client";

import { useRouter } from "next/navigation";
import { useState } from "react";
import type { Pattern, Project } from "@/lib/mock";

const inputClass =
  "mt-1.5 w-full rounded-xl border border-border bg-white px-3.5 py-2.5 text-ink outline-none transition placeholder:text-muted/70 focus:border-accent-lavender focus:shadow-[0_0_0_4px_rgba(192,132,252,0.15)]";

// Name, pattern, who it's for, when it's needed, and notes, plus Delete. The same fields
// as the app's Edit Project sheet. Sends only what changed.
export function ProjectDetailsForm({ project, patterns }: { project: Project; patterns: Pattern[] }) {
  const router = useRouter();
  const start = {
    name: project.name,
    patternId: project.patternId ?? "",
    recipient: project.recipient ?? "",
    giftDate: project.giftDate ?? "",
    notes: project.notes ?? "",
  };
  const [values, setValues] = useState(start);
  const [editing, setEditing] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const set = (key: keyof typeof start) => (v: string) => setValues((prev) => ({ ...prev, [key]: v }));

  async function save(e: React.FormEvent) {
    e.preventDefault();
    if (!values.name.trim()) {
      setError("Give the project a name.");
      return;
    }
    const payload: Record<string, unknown> = {};
    for (const key of Object.keys(start) as (keyof typeof start)[]) {
      if (values[key] !== start[key]) {
        const v = values[key].trim();
        payload[key] = key === "name" ? v : v || null;
      }
    }
    if (Object.keys(payload).length === 0) {
      setEditing(false);
      return;
    }
    setBusy(true);
    setError(null);
    const res = await fetch(`/api/projects/${project.id}`, {
      method: "PATCH",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(payload),
    });
    setBusy(false);
    if (!res.ok) {
      const json = await res.json().catch(() => ({}));
      setError(json.error ?? "Couldn't save");
      return;
    }
    setEditing(false);
    router.refresh();
  }

  async function remove() {
    if (!confirm(`Delete ${project.name}? Its yarn stays in your stash. This can't be undone.`)) return;
    setBusy(true);
    const res = await fetch(`/api/projects/${project.id}`, { method: "DELETE" });
    setBusy(false);
    if (!res.ok) {
      const json = await res.json().catch(() => ({}));
      setError(json.error ?? "Couldn't delete");
      return;
    }
    router.push("/projects");
    router.refresh();
  }

  if (!editing) {
    return (
      <div className="flex flex-wrap gap-3">
        <button type="button" onClick={() => setEditing(true)} className="btn-ghost">
          Edit details
        </button>
        <button type="button" onClick={remove} disabled={busy} className="btn-ghost text-accent-rose">
          Delete project
        </button>
        {error && <p className="text-sm text-accent-rose">{error}</p>}
      </div>
    );
  }

  return (
    <form onSubmit={save} className="card space-y-4 p-6">
      <label className="block text-sm">
        <span className="text-xs font-medium uppercase tracking-wider text-muted">Name</span>
        <input value={values.name} onChange={(e) => set("name")(e.target.value)} className={inputClass} />
      </label>
      <label className="block text-sm">
        <span className="text-xs font-medium uppercase tracking-wider text-muted">Pattern</span>
        <select value={values.patternId} onChange={(e) => set("patternId")(e.target.value)} className={inputClass}>
          <option value="">No pattern</option>
          {patterns.map((p) => (
            <option key={p.id} value={p.id}>
              {p.name}
            </option>
          ))}
        </select>
      </label>
      <div className="grid gap-4 md:grid-cols-2">
        <label className="block text-sm">
          <span className="text-xs font-medium uppercase tracking-wider text-muted">For (optional)</span>
          <input
            value={values.recipient}
            onChange={(e) => set("recipient")(e.target.value)}
            placeholder="e.g. Mom, baby Charlie, myself"
            className={inputClass}
          />
        </label>
        <label className="block text-sm">
          <span className="text-xs font-medium uppercase tracking-wider text-muted">Needed by (optional)</span>
          <input
            type="date"
            value={values.giftDate}
            onChange={(e) => set("giftDate")(e.target.value)}
            className={inputClass}
          />
        </label>
      </div>
      <label className="block text-sm">
        <span className="text-xs font-medium uppercase tracking-wider text-muted">Notes</span>
        <textarea
          rows={4}
          value={values.notes}
          onChange={(e) => set("notes")(e.target.value)}
          className={inputClass}
        />
      </label>
      {error && (
        <p className="rounded-xl border border-accent-rose/50 bg-accent-rose/10 px-3 py-2 text-sm text-accent-rose">
          {error}
        </p>
      )}
      <div className="flex justify-end gap-3">
        <button
          type="button"
          onClick={() => {
            setValues(start);
            setEditing(false);
            setError(null);
          }}
          className="btn-ghost"
        >
          Cancel
        </button>
        <button type="submit" disabled={busy} className="btn-grad disabled:opacity-60">
          {busy ? "Saving…" : "Save"}
        </button>
      </div>
    </form>
  );
}
