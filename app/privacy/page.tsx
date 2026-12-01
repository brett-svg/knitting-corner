import Link from "next/link";
import { PRIVACY_UPDATED, SUPPORT_EMAIL } from "@/lib/site";

export const metadata = { title: "Privacy · Purlfolio" };

// Public (see PUBLIC_PATHS in middleware). Linked from the App Store listing.
export default function PrivacyPage() {
  return (
    <article className="mx-auto max-w-2xl space-y-6 text-ink [&_h2]:mt-8 [&_h2]:font-display [&_h2]:text-2xl [&_li]:ml-5 [&_li]:list-disc [&_p]:leading-relaxed">
      <header>
        <p className="text-xs uppercase tracking-[0.18em] text-muted">Updated {PRIVACY_UPDATED}</p>
        <h1 className="mt-1 font-display text-4xl tracking-tight md:text-5xl">Privacy</h1>
      </header>

      <p>
        Purlfolio keeps track of your yarn, patterns, projects and tools, on the iPhone app and on this
        website. This page says what that involves. In short: your information is used only to run
        Purlfolio for you. There are no ads, no tracking, and nothing is sold or shared for marketing.
      </p>

      <h2>What we store</h2>
      <ul>
        <li>Your account: your email address and a securely hashed password (we never see the password itself).</li>
        <li>What you add: yarn details, photos of yarn labels, pattern PDFs and covers, projects, notes, tools and storage bins.</li>
      </ul>
      <p>
        This is stored with our hosting provider (Railway) in a database and in private file storage.
        Only your account can see it. The iPhone app also keeps a copy of your stash and your opened
        pattern PDFs on your phone so they work offline; signing out removes them.
      </p>

      <h2>Services that help</h2>
      <ul>
        <li>
          <strong>Reading labels and patterns (Anthropic&apos;s Claude AI).</strong> The iPhone app reads
          yarn labels on the phone itself when it can. If it can&apos;t, or when you add a label on the
          website, the photo is sent to Anthropic to read. When you add a pattern PDF, it&apos;s sent to
          Anthropic to read its details. Anthropic processes these to answer the request and doesn&apos;t
          use them to train its models.
        </li>
        <li>
          <strong>Ravelry.</strong> To match a yarn to Ravelry&apos;s yarn database, the brand and yarn name
          (not your photos or account) are looked up there.
        </li>
      </ul>

      <h2>What we don&apos;t do</h2>
      <ul>
        <li>No advertising, analytics trackers or tracking across other apps and websites.</li>
        <li>No selling or sharing of your information.</li>
      </ul>

      <h2>Deleting your account</h2>
      <p>
        You can delete your account at any time: in the iPhone app under Account → Delete Account, or on
        the website at the bottom of the account page. Deleting it permanently removes your account and
        everything in it, including photos and PDFs.
      </p>

      <h2>Contact</h2>
      <p>
        Questions about your data: <a className="underline" href={`mailto:${SUPPORT_EMAIL}`}>{SUPPORT_EMAIL}</a>.
        See also <Link className="underline" href="/support">Support</Link>.
      </p>
    </article>
  );
}
