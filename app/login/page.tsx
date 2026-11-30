"use client";

import { useEffect, useState } from "react";
import { useRouter } from "next/navigation";
type Mode = "signin" | "signup";

export default function LoginPage() {
  const router = useRouter();
  const [mode, setMode] = useState<Mode>("signin");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [info, setInfo] = useState<string | null>(null);
  const [invite, setInvite] = useState("");
  // What the server says about the code from the invite link, shown above the form.
  const [inviteNote, setInviteNote] = useState<{ ok: boolean; text: string } | null>(null);

  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    const code = params.get("invite");
    if (code) {
      setMode("signup");
      setInvite(code);
      fetch(`/api/auth/invite?code=${encodeURIComponent(code)}`)
        .then((r) => r.json())
        .then((j: { valid?: boolean; label?: string; error?: string }) =>
          setInviteNote(
            j.valid
              ? { ok: true, text: `Your invite${j.label ? ` for “${j.label}”` : ""} is good. Create your account below.` }
              : { ok: false, text: j.error ?? "That invite code isn't valid." }
          )
        )
        .catch(() => {});
    }
    const e = params.get("error");
    if (e) {
      setError(e);
      const url = new URL(window.location.href);
      url.searchParams.delete("error");
      window.history.replaceState({}, "", url.toString());
    }
  }, []);

  // Only a path on this site: "/stash" yes; "https://…", "//evil.com" or "/\\evil.com" no.
  function next() {
    const target = new URLSearchParams(window.location.search).get("next") ?? "/";
    return target.startsWith("/") && !target.startsWith("//") && !target.startsWith("/\\") ? target : "/";
  }

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    setInfo(null);
    try {
      const res = await fetch(`/api/auth/${mode}`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(mode === "signup" ? { email, password, invite } : { email, password }),
      });
      const json = (await res.json()) as { error?: string };
      if (!res.ok) throw new Error(json.error ?? "Something went wrong");
      router.replace(next());
      router.refresh();
    } catch (err) {
      setError(err instanceof Error ? err.message : "Something went wrong");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="mx-auto flex min-h-[70vh] max-w-md flex-col justify-center">
      <div className="card grad-border space-y-6 p-8">
        <div className="space-y-2">
          <span
            aria-hidden
            className="block h-9 w-9 rounded-full bg-grad-signature shadow-glow"
          />
          <h1 className="font-display text-4xl tracking-tight">
            Welcome to your <span className="italic text-grad">corner</span>
          </h1>
          <p className="text-sm text-muted">
            {mode === "signin"
              ? "Sign in with your email and password."
              : "Create a new account."}
          </p>
        </div>

        {inviteNote && mode === "signup" && (
          <p
            className={
              inviteNote.ok
                ? "rounded-xl border border-accent-teal/50 bg-accent-teal/10 px-3 py-2 text-sm text-ink"
                : "rounded-xl border border-accent-rose/50 bg-accent-rose/10 px-3 py-2 text-sm text-accent-rose"
            }
          >
            {inviteNote.text}
          </p>
        )}

        <form onSubmit={submit} className="space-y-4">
          <label className="block text-sm">
            <span className="text-xs font-medium uppercase tracking-wider text-muted">
              Email
            </span>
            <input
              type="email"
              required
              autoComplete="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="you@example.com"
              className="mt-1.5 w-full rounded-xl border border-border bg-white px-3.5 py-2.5 text-ink outline-none transition placeholder:text-muted/70 focus:border-accent-lavender focus:shadow-[0_0_0_4px_rgba(192,132,252,0.15)]"
            />
          </label>

          {(
            <label className="block text-sm">
              <span className="text-xs font-medium uppercase tracking-wider text-muted">
                Password
              </span>
              <input
                type="password"
                required
                minLength={8}
                autoComplete={
                  mode === "signin" ? "current-password" : "new-password"
                }
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder={mode === "signup" ? "At least 8 characters" : "•••••••"}
                className="mt-1.5 w-full rounded-xl border border-border bg-white px-3.5 py-2.5 text-ink outline-none transition placeholder:text-muted/70 focus:border-accent-lavender focus:shadow-[0_0_0_4px_rgba(192,132,252,0.15)]"
              />
            </label>
          )}

          {mode === "signup" && (
            <label className="block text-sm">
              <span className="text-xs font-medium uppercase tracking-wider text-muted">
                Invite code
              </span>
              <input
                value={invite}
                onChange={(e) => setInvite(e.target.value)}
                autoCapitalize="characters"
                autoComplete="off"
                spellCheck={false}
                placeholder="ABCD-EFGH"
                className="mt-1.5 w-full rounded-xl border border-border bg-white px-3.5 py-2.5 font-mono uppercase tracking-widest text-ink outline-none transition placeholder:text-muted/70 focus:border-accent-lavender focus:shadow-[0_0_0_4px_rgba(192,132,252,0.15)]"
              />
            </label>
          )}

          <button
            type="submit"
            disabled={busy}
            className="btn-grad w-full disabled:opacity-60"
          >
            {busy ? "Working…" : mode === "signin" ? "Sign in →" : "Create account →"}
          </button>

          {error && (
            <p className="rounded-xl border border-accent-rose/50 bg-accent-rose/10 px-3 py-2 text-sm text-accent-rose">
              {error}
            </p>
          )}
          {info && (
            <p className="rounded-xl border border-accent-teal/50 bg-accent-teal/10 px-3 py-2 text-sm text-ink">
              {info}
            </p>
          )}
        </form>

        <div className="space-y-1 border-t border-border pt-4 text-center text-sm text-muted">
          {mode === "signin" && (
            <button
              onClick={() => switchMode("signup")}
              className="block w-full hover:text-ink"
            >
              New here? Create an account
            </button>
          )}
          {mode === "signup" && (
            <button
              onClick={() => switchMode("signin")}
              className="block w-full hover:text-ink"
            >
              Already have an account? Sign in
            </button>
          )}
        </div>
      </div>
    </div>
  );

  function switchMode(m: Mode) {
    setMode(m);
    setError(null);
    setInfo(null);
  }
}
