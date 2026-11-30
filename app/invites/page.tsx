import { headers } from "next/headers";
import { notFound } from "next/navigation";
import QRCode from "qrcode";
import { getUser, isAdmin } from "@/lib/auth";
import { hasDb } from "@/lib/db";
import { listInvites } from "@/lib/invite-data";
import { InvitesClient } from "@/components/InvitesClient";

export const dynamic = "force-dynamic";

// Admin-only: make invite codes and show them as QR codes. Anyone else gets a 404.
export default async function InvitesPage() {
  const user = await getUser();
  if (!hasDb() || !isAdmin(user)) notFound();

  const h = await headers();
  const host = h.get("x-forwarded-host") ?? h.get("host") ?? "knit.meadors.io";
  const proto = h.get("x-forwarded-proto") ?? (host.startsWith("localhost") ? "http" : "https");
  const origin = `${proto}://${host}`;

  const invites = await listInvites();
  const withQR = await Promise.all(
    invites.map(async (invite) => {
      const link = `${origin}/login?invite=${invite.code}`;
      // Generated here from our own URL, so it's safe to inline as SVG.
      const qr =
        invite.status === "open"
          ? await QRCode.toString(link, { type: "svg", margin: 1, errorCorrectionLevel: "M" })
          : null;
      return { ...invite, link, qr };
    })
  );

  return (
    <div className="space-y-6">
      <header>
        <p className="text-xs uppercase tracking-[0.18em] text-muted">Sign-up</p>
        <h1 className="mt-1 font-display text-4xl tracking-tight md:text-5xl">Invites</h1>
        <p className="mt-2 max-w-prose text-sm text-muted">
          Knit Corner is invite-only. Make a code, then show its QR code or share the link. Each
          person who signs up with it is added to the allowlist. On the iPhone app, people can type
          the code instead.
        </p>
      </header>
      <InvitesClient invites={withQR} />
    </div>
  );
}
