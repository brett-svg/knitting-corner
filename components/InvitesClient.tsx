"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import type { InviteRow } from "@/lib/invite-data";

type Invite = InviteRow & { link: string; qr: string | null };

const STATUS_TEXT: Record<InviteRow["status"], string> = {
  open: "Open",
  full: "Full",
  expired: "Expired",
  revoked: "Turned off",
};

const inputClass =
  "mt-1.5 w-full rounded-xl border border-border bg-white px-3.5 py-2.5 text-ink outline-none transition focus:border-accent-lavender focus:shadow-[0_0_0_4px_rgba(192,132,252,0.15)]";

export function InvitesClient({ invites }: { invites: Invite[] }) {
  return (
    <div className="space-y-6">
      <CreateInvite />
      {invites.length === 0 ? (
        <p className="text-sm text-muted">No invites yet.</p>
      ) : (
        invites.map((invite) => <InviteCard key={invite.id} invite={invite} />)
      )}
    </div>
  );
}

function CreateInvite() {
  const router = useRouter();
  const [label, setLabel] = useState("");
  const [maxUses, setMaxUses] = useState("40");
  const [days, setDays] = useState("14");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  async function create(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const res = await fetch("/api/invites", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ label, maxUses: Number(maxUses), days: Number(days) }),
      });
      const json = (await res.json().catch(() => ({}))) as { error?: string };
      if (!res.ok) throw new Error(json.error ?? "Couldn't create the invite");
      setLabel("");
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Couldn't create the invite");
    } finally {
      setBusy(false);
    }
  }

  return (
    <form onSubmit={create} className="card space-y-4 p-5">
      <p className="text-xs uppercase tracking-wider text-muted">New invite</p>
      <label className="block text-sm">
        <span className="text-xs font-medium uppercase tracking-wider text-muted">Name</span>
        <input
          value={label}
          onChange={(e) => setLabel(e.target.value)}
          placeholder="Fall knitting retreat"
          maxLength={80}
          className={inputClass}
        />
      </label>
      <div className="grid grid-cols-2 gap-4">
        <label className="block text-sm">
          <span className="text-xs font-medium uppercase tracking-wider text-muted">
            Up to how many people
          </span>
          <input
            type="number"
            inputMode="numeric"
            min={1}
            max={500}
            value={maxUses}
            onChange={(e) => setMaxUses(e.target.value)}
            className={inputClass}
          />
        </label>
        <label className="block text-sm">
          <span className="text-xs font-medium uppercase tracking-wider text-muted">
            Works for (days)
          </span>
          <input
            type="number"
            inputMode="numeric"
            min={1}
            max={90}
            value={days}
            onChange={(e) => setDays(e.target.value)}
            className={inputClass}
          />
        </label>
      </div>
      <button type="submit" disabled={busy} className="btn-grad disabled:opacity-60">
        {busy ? "Creating…" : "Create invite"}
      </button>
      {error && (
        <p role="alert" className="rounded-xl border border-accent-rose/50 bg-accent-rose/10 px-3 py-2 text-sm text-accent-rose">
          {error}
        </p>
      )}
    </form>
  );
}

function InviteCard({ invite }: { invite: Invite }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [copied, setCopied] = useState(false);
  const [showBig, setShowBig] = useState(false);
  const isOff = invite.status === "revoked";

  async function setRevoked(revoked: boolean) {
    setBusy(true);
    setError(null);
    try {
      const res = await fetch(`/api/invites/${invite.id}`, {
        method: "PATCH",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ revoked }),
      });
      const json = (await res.json().catch(() => ({}))) as { error?: string };
      if (!res.ok) throw new Error(json.error ?? "Couldn't update the invite");
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Couldn't update the invite");
    } finally {
      setBusy(false);
    }
  }

  async function copy() {
    try {
      await navigator.clipboard.writeText(invite.link);
      setCopied(true);
      setTimeout(() => setCopied(false), 2000);
    } catch {
      setError("Couldn't copy. Press and hold the link to copy it.");
    }
  }

  const expires = invite.expiresAt
    ? new Date(invite.expiresAt).toLocaleDateString(undefined, { month: "short", day: "numeric", year: "numeric" })
    : null;

  return (
    <section className="card space-y-4 p-5">
      <div className="flex flex-col gap-5 sm:flex-row">
        {invite.qr && (
          <button
            type="button"
            onClick={() => setShowBig(true)}
            className="w-40 shrink-0 self-center rounded-xl bg-white p-2 sm:self-start"
            aria-label={`Show the QR code for ${invite.label} full screen`}
          >
            <span className="block [&>svg]:h-auto [&>svg]:w-full" dangerouslySetInnerHTML={{ __html: invite.qr }} />
          </button>
        )}
        <div className="min-w-0 flex-1 space-y-2">
          <div className="flex flex-wrap items-center gap-2">
            <h2 className="font-display text-2xl tracking-tight">{invite.label}</h2>
            <span className="chip">{STATUS_TEXT[invite.status]}</span>
          </div>
          <p className="font-mono text-2xl tracking-widest text-ink">{invite.code}</p>
          <p className="text-sm text-ink">
            {invite.uses} of {invite.maxUses} used
            {expires && <> · {invite.status === "expired" ? "ended" : "until"} {expires}</>}
          </p>
          <p className="break-all font-mono text-xs text-ink/75">{invite.link}</p>
          <div className="flex flex-wrap gap-2 pt-1">
            {invite.status === "open" && (
              <button type="button" onClick={copy} className="btn-ghost">
                {copied ? "Copied" : "Copy link"}
              </button>
            )}
            <button type="button" onClick={() => setRevoked(!isOff)} disabled={busy} className="btn-ghost">
              {isOff ? "Turn back on" : "Turn off"}
            </button>
          </div>
          {error && (
            <p role="alert" className="text-sm text-accent-rose">
              {error}
            </p>
          )}
        </div>
      </div>

      {invite.joined.length > 0 && (
        <details className="border-t border-border pt-3 text-sm">
          <summary className="cursor-pointer text-ink">
            {invite.joined.length} {invite.joined.length === 1 ? "person" : "people"} joined
          </summary>
          <ul className="mt-2 space-y-1">
            {invite.joined.map((j) => (
              <li key={j.email} className="flex justify-between gap-3">
                <span className="break-all">{j.email}</span>
                <span className="shrink-0 text-ink/75">{new Date(j.at).toLocaleDateString()}</span>
              </li>
            ))}
          </ul>
        </details>
      )}

      {showBig && invite.qr && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label={`QR code for ${invite.label}`}
          className="fixed inset-0 z-50 flex flex-col items-center justify-center gap-6 bg-white p-6"
          onClick={() => setShowBig(false)}
        >
          <p className="font-display text-3xl tracking-tight text-ink">{invite.label}</p>
          <span
            className="block w-full max-w-md [&>svg]:h-auto [&>svg]:w-full"
            dangerouslySetInnerHTML={{ __html: invite.qr }}
          />
          <p className="text-center text-lg text-ink">
            Scan to join Knit Corner, or use code{" "}
            <span className="font-mono font-semibold tracking-widest">{invite.code}</span> in the app
          </p>
          <button type="button" className="btn-ghost" onClick={() => setShowBig(false)}>
            Close
          </button>
        </div>
      )}
    </section>
  );
}
