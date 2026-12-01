import Link from "next/link";
import { SUPPORT_EMAIL } from "@/lib/site";

export const metadata = { title: "Support · Purlfolio" };

// Public (see PUBLIC_PATHS in middleware). Linked from the App Store listing.
export default function SupportPage() {
  return (
    <article className="mx-auto max-w-2xl space-y-6 text-ink [&_h2]:mt-8 [&_h2]:font-display [&_h2]:text-2xl [&_p]:leading-relaxed">
      <header>
        <p className="text-xs uppercase tracking-[0.18em] text-muted">Help</p>
        <h1 className="mt-1 font-display text-4xl tracking-tight md:text-5xl">Purlfolio support</h1>
      </header>

      <p>
        Purlfolio keeps your yarn stash, patterns and projects in one place, on your iPhone and on the web.
        Need a hand? Email <a className="underline" href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a> and
        we&apos;ll get back to you.
      </p>

      <h2>Joining</h2>
      <p>
        Purlfolio is invite-only for now. If someone gave you an invite code or QR code, create your account
        with it on the iPhone app (Create Account → Invite code) or by scanning the QR code.
      </p>

      <h2>Adding yarn</h2>
      <p>
        Tap Add Yarn and photograph the label. Your iPhone reads it and matches it on Ravelry; check the
        details, then save. You can also enter everything by hand.
      </p>

      <h2>Deleting your account</h2>
      <p>
        In the iPhone app: Account → Delete Account. This permanently removes your account and everything in
        it. See the <Link className="underline" href="/privacy">privacy page</Link> for details.
      </p>
    </article>
  );
}
