"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import clsx from "clsx";
import type { Hook, Needle, Notion, StorageLocation } from "@/lib/mock";
import { HOOK_SIZES, NEEDLE_SIZES, NEEDLE_TYPE_LABEL, plural, toolSize } from "@/lib/wording";

type Tab = "needles" | "hooks" | "notions" | "locations";

export function ToolsClient({
  needles,
  hooks,
  notions,
  locations,
}: {
  needles: Needle[];
  hooks: Hook[];
  notions: Notion[];
  locations: StorageLocation[];
}) {
  const [tab, setTab] = useState<Tab>("needles");
  const [adding, setAdding] = useState(false);

  return (
    <div className="space-y-8">
      <header className="flex flex-wrap items-end justify-between gap-4">
        <div>
          <p className="text-xs uppercase tracking-[0.18em] text-muted">
            Toolkit
          </p>
          <h1 className="mt-1 font-display text-4xl tracking-tight md:text-5xl">
            Your <span className="italic text-grad">tools</span>
          </h1>
          <p className="mt-2 text-muted">
            {plural(needles.reduce((n, x) => n + x.quantity, 0), "needle")} ·{" "}
            {plural(hooks.reduce((n, x) => n + x.quantity, 0), "hook")} ·{" "}
            {plural(notions.length, "notion")} · {plural(locations.length, "bin")}
          </p>
        </div>
        <button
          onClick={() => setAdding((v) => !v)}
          className={adding ? "btn-ghost" : "btn-grad"}
        >
          {adding ? "Cancel" : "+ Add"}
        </button>
      </header>

      <div className="flex flex-wrap gap-2">
        {(["needles", "hooks", "notions", "locations"] as Tab[]).map((t) => (
          <button
            key={t}
            onClick={() => {
              setTab(t);
              setAdding(false);
            }}
            className={clsx(
              "rounded-full px-4 py-1.5 text-sm font-medium transition",
              tab === t
                ? "bg-grad-signature text-white shadow-glow"
                : "border border-border bg-white/70 text-muted hover:text-ink"
            )}
          >
            {TAB_LABEL[t]}
          </button>
        ))}
      </div>

      {adding && <AddForm kind={tab} onDone={() => setAdding(false)} />}

      {tab === "needles" && <NeedlesTable rows={needles} />}
      {tab === "hooks" && <HooksTable rows={hooks} />}
      {tab === "notions" && <NotionsTable rows={notions} />}
      {tab === "locations" && <LocationsTable rows={locations} />}
    </div>
  );
}

const TAB_LABEL: Record<Tab, string> = {
  needles: "Needles",
  hooks: "Hooks",
  notions: "Notions",
  locations: "Bins",
};

function AddForm({ kind, onDone }: { kind: Tab; onDone: () => void }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function submit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    const fd = new FormData(e.currentTarget);

    let url = "/api/tools";
    let payload: Record<string, unknown>;
    if (kind === "locations") {
      url = "/api/locations";
      payload = { name: fd.get("name") };
    } else {
      payload = {
        kind:
          kind === "needles" ? "needle" : kind === "hooks" ? "hook" : "notion",
        quantity: fd.get("quantity") || 1,
      };
      if (kind === "needles" || kind === "hooks") {
        const list = kind === "needles" ? NEEDLE_SIZES : HOOK_SIZES;
        const size = list.find((s) => String(s.mm) === fd.get("size"));
        if (!size) {
          setError("Choose a size.");
          setBusy(false);
          return;
        }
        payload.sizeUs = size.us;
        payload.sizeMm = size.mm;
      }
      if (kind === "needles") {
        payload.type = fd.get("type");
        payload.lengthCm = fd.get("lengthCm");
        payload.material = fd.get("material");
      } else if (kind === "hooks") {
        payload.material = fd.get("material");
      } else {
        payload.name = fd.get("name");
      }
    }

    try {
      const res = await fetch(url, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(payload),
      });
      const json = await res.json();
      if (!res.ok) throw new Error(json.error ?? "Save failed");
      onDone();
      router.refresh();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Save failed");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form onSubmit={submit} className="card grad-border space-y-4 p-5">
      {kind === "needles" && (
        <>
          <Row>
            <SizeSelect sizes={NEEDLE_SIZES} />
            <Select
              name="type"
              label="Type"
              options={["circular", "interchangeable", "dpn", "straight"]}
              labels={NEEDLE_TYPE_LABEL}
            />
          </Row>
          <Row>
            <Field name="lengthCm" label="Length (cm)" placeholder="80" />
            <Field name="material" label="Material" placeholder="Wood" />
          </Row>
          <Row>
            <Field name="quantity" label="Quantity" placeholder="1" />
          </Row>
        </>
      )}
      {kind === "hooks" && (
        <>
          <Row>
            <SizeSelect sizes={HOOK_SIZES} />
            <Field name="material" label="Material" placeholder="Aluminum" />
          </Row>
          <Row>
            <Field name="quantity" label="Quantity" placeholder="1" />
          </Row>
        </>
      )}
      {kind === "notions" && (
        <Row>
          <Field name="name" label="Name" required placeholder="Stitch markers" />
          <Field name="quantity" label="Quantity" placeholder="1" />
        </Row>
      )}
      {kind === "locations" && (
        <Field name="name" label="Name" required placeholder="Bin A · Top shelf" />
      )}

      {error && (
        <p className="rounded-xl border border-accent-rose/50 bg-accent-rose/10 px-3 py-2 text-sm text-accent-rose">
          {error}
        </p>
      )}

      <div className="flex justify-end gap-3">
        <button type="button" onClick={onDone} className="btn-ghost">
          Cancel
        </button>
        <button type="submit" disabled={busy} className="btn-grad disabled:opacity-60">
          {busy ? "Saving…" : "Save"}
        </button>
      </div>
    </form>
  );
}

function NeedlesTable({ rows }: { rows: Needle[] }) {
  if (rows.length === 0) return <Empty msg="No needles yet." />;
  return (
    <div className="card overflow-hidden">
      <Header cols={["Size", "Type", "Length", "Material", "Qty"]} />
      <ul className="divide-y divide-border">
        {rows.map((n) => (
          <li
            key={n.id}
            className="grid grid-cols-[1.4fr_1fr_0.8fr_1fr_1.3fr] items-center gap-3 px-5 py-3"
          >
            <span className="font-display">{toolSize(n.sizeUs, n.sizeMm) || "—"}</span>
            <span className="text-sm text-muted">
              {n.type ? (NEEDLE_TYPE_LABEL[n.type] ?? n.type) : "—"}
            </span>
            <span className="text-sm text-muted">
              {n.lengthCm ? `${n.lengthCm} cm` : "—"}
            </span>
            <span className="text-sm text-muted">{n.material ?? "—"}</span>
            <QuantityCell kind="needle" id={n.id} quantity={n.quantity} />
          </li>
        ))}
      </ul>
    </div>
  );
}

function HooksTable({ rows }: { rows: Hook[] }) {
  if (rows.length === 0) return <Empty msg="No hooks yet." />;
  return (
    <div className="card overflow-hidden">
      <Header cols={["Size", "Material", "Qty"]} />
      <ul className="divide-y divide-border">
        {rows.map((h) => (
          <li
            key={h.id}
            className="grid grid-cols-[1.4fr_1.4fr_1.3fr] items-center gap-3 px-5 py-3"
          >
            <span className="font-display">{toolSize(h.sizeUs, h.sizeMm) || "—"}</span>
            <span className="text-sm text-muted">{h.material ?? "—"}</span>
            <QuantityCell kind="hook" id={h.id} quantity={h.quantity} />
          </li>
        ))}
      </ul>
    </div>
  );
}

function NotionsTable({ rows }: { rows: Notion[] }) {
  if (rows.length === 0) return <Empty msg="No notions yet." />;
  return (
    <div className="card overflow-hidden">
      <Header cols={["Name", "Qty"]} />
      <ul className="divide-y divide-border">
        {rows.map((n) => (
          <li
            key={n.id}
            className="grid grid-cols-[1fr_1.3fr] items-center gap-3 px-5 py-3"
          >
            <span className="font-display">{n.name}</span>
            <QuantityCell kind="notion" id={n.id} quantity={n.quantity} />
          </li>
        ))}
      </ul>
    </div>
  );
}

function LocationsTable({ rows }: { rows: StorageLocation[] }) {
  const router = useRouter();
  const [editing, setEditing] = useState<string | null>(null);
  const [draft, setDraft] = useState("");
  const [busy, setBusy] = useState(false);

  if (rows.length === 0)
    return (
      <Empty msg="No bins yet. Make one for each box, drawer or shelf, then file yarn in it." />
    );

  async function rename(id: string) {
    if (!draft.trim()) return;
    setBusy(true);
    const res = await fetch(`/api/locations/${id}`, {
      method: "PATCH",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ name: draft }),
    });
    setBusy(false);
    if (res.ok) {
      setEditing(null);
      router.refresh();
    }
  }

  async function remove(id: string) {
    if (!confirm("Delete this bin? Yarn in it stays in your stash, without a bin.")) return;
    setBusy(true);
    const res = await fetch(`/api/locations/${id}`, { method: "DELETE" });
    setBusy(false);
    if (res.ok) router.refresh();
  }

  return (
    <div className="card overflow-hidden">
      <Header cols={["Name", "Actions"]} />
      <ul className="divide-y divide-border">
        {rows.map((l) => (
          <li
            key={l.id}
            className="grid grid-cols-[1fr_auto] items-center gap-3 px-5 py-3"
          >
            {editing === l.id ? (
              <input
                autoFocus
                value={draft}
                onChange={(e) => setDraft(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === "Enter") rename(l.id);
                  if (e.key === "Escape") setEditing(null);
                }}
                onBlur={() => rename(l.id)}
                className="rounded-lg border border-border bg-white px-2 py-1 text-sm focus:border-accent-lavender outline-none"
              />
            ) : (
              <span className="font-display">{l.name}</span>
            )}
            <span className="flex justify-end gap-2 text-xs">
              <button
                disabled={busy}
                onClick={() => {
                  setEditing(l.id);
                  setDraft(l.name);
                }}
                className="rounded-full border border-border px-3 py-1 text-muted hover:text-ink"
              >
                Rename
              </button>
              <button
                disabled={busy}
                onClick={() => remove(l.id)}
                className="rounded-full border border-accent-rose/40 px-3 py-1 text-accent-rose hover:bg-accent-rose/10"
              >
                Delete
              </button>
            </span>
          </li>
        ))}
      </ul>
    </div>
  );
}

function Header({ cols }: { cols: string[] }) {
  const grid =
    cols.length === 5
      ? "grid-cols-[1.4fr_1fr_1fr_1fr_0.6fr]"
      : cols.length === 3
        ? "grid-cols-[1.4fr_1.4fr_0.6fr]"
        : cols[1] === "Actions"
          ? "grid-cols-[1fr_auto]"
          : "grid-cols-[1fr_0.4fr]";
  return (
    <div
      className={`grid ${grid} border-b border-border bg-tint/40 px-5 py-2.5 text-[11px] uppercase tracking-wider text-muted`}
    >
      {cols.map((c, i) => (
        <span key={c} className={clsx(i === cols.length - 1 && "text-right")}>
          {c}
        </span>
      ))}
    </div>
  );
}

function Empty({ msg }: { msg: string }) {
  return (
    <div className="card flex flex-col items-center gap-2 py-12 text-center">
      <div className="h-10 w-10 rounded-full bg-grad-cool opacity-70" />
      <p className="text-sm text-muted">{msg}</p>
    </div>
  );
}

function Row({ children }: { children: React.ReactNode }) {
  return <div className="grid gap-4 md:grid-cols-2">{children}</div>;
}

function Field({
  name,
  label,
  placeholder,
  required,
}: {
  name: string;
  label: string;
  placeholder?: string;
  required?: boolean;
}) {
  return (
    <label className="block text-sm">
      <span className="text-xs font-medium uppercase tracking-wider text-muted">
        {label}
      </span>
      <input
        name={name}
        placeholder={placeholder}
        required={required}
        className="mt-1.5 w-full rounded-xl border border-border bg-white px-3.5 py-2.5 text-ink outline-none transition placeholder:text-muted/70 focus:border-accent-lavender focus:shadow-[0_0_0_4px_rgba(192,132,252,0.15)]"
      />
    </label>
  );
}

function Select({
  name,
  label,
  options,
  labels = {},
}: {
  name: string;
  label: string;
  options: string[];
  labels?: Record<string, string>;
}) {
  return (
    <label className="block text-sm">
      <span className="text-xs font-medium uppercase tracking-wider text-muted">
        {label}
      </span>
      <select
        name={name}
        defaultValue={options[0] ?? ""}
        className="mt-1.5 w-full appearance-none rounded-xl border border-border bg-white px-3.5 py-2.5 text-ink outline-none transition focus:border-accent-lavender focus:shadow-[0_0_0_4px_rgba(192,132,252,0.15)]"
      >
        {options.map((o) => (
          <option key={o} value={o}>
            {labels[o] ?? (o || "—")}
          </option>
        ))}
      </select>
    </label>
  );
}

// A standard needle or hook size, as the app offers them.
function SizeSelect({ sizes }: { sizes: { mm: number; us: string }[] }) {
  return (
    <label className="block flex-1 text-sm">
      <span className="text-xs font-medium uppercase tracking-wider text-muted">Size</span>
      <select
        name="size"
        required
        defaultValue=""
        className="mt-1.5 w-full appearance-none rounded-xl border border-border bg-white px-3.5 py-2.5 text-ink outline-none transition focus:border-accent-lavender"
      >
        <option value="" disabled>
          Choose…
        </option>
        {sizes.map((s) => (
          <option key={s.mm} value={String(s.mm)}>
            {toolSize(s.us, s.mm)}
          </option>
        ))}
      </select>
    </label>
  );
}

// How many you have, with − / + and delete. Saves each change, like the app.
function QuantityCell({ kind, id, quantity }: { kind: "needle" | "hook" | "notion"; id: string; quantity: number }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function send(method: "PATCH" | "DELETE", value?: number) {
    setBusy(true);
    setError(null);
    const res =
      method === "PATCH"
        ? await fetch("/api/tools", {
            method,
            headers: { "content-type": "application/json" },
            body: JSON.stringify({ kind, id, quantity: value }),
          })
        : await fetch(`/api/tools?kind=${kind}&id=${encodeURIComponent(id)}`, { method });
    setBusy(false);
    if (!res.ok) {
      const json = await res.json().catch(() => ({}));
      setError(json.error ?? "Couldn't save");
      return;
    }
    router.refresh();
  }

  return (
    <span className="flex items-center justify-end gap-1.5">
      {error && <span className="text-xs text-accent-rose">{error}</span>}
      <button
        type="button"
        disabled={busy || quantity <= 1}
        onClick={() => send("PATCH", quantity - 1)}
        aria-label="One fewer"
        className="h-8 w-8 rounded-full border border-border text-ink disabled:opacity-40"
      >
        −
      </button>
      <span className="w-8 text-center text-sm tabular-nums">{quantity}</span>
      <button
        type="button"
        disabled={busy}
        onClick={() => send("PATCH", quantity + 1)}
        aria-label="One more"
        className="h-8 w-8 rounded-full border border-border text-ink disabled:opacity-40"
      >
        +
      </button>
      <button
        type="button"
        disabled={busy}
        onClick={() => {
          if (confirm("Delete this? This can't be undone.")) send("DELETE");
        }}
        aria-label="Delete"
        className="ml-1 h-8 rounded-full px-2 text-xs text-muted hover:text-accent-rose"
      >
        Delete
      </button>
    </span>
  );
}
