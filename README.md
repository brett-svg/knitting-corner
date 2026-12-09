# Purlfolio

(Formerly Knitting Corner. The repo, package, Railway service and iOS project keep the old internal names.)

A private craft command center — yarn stash, patterns, projects, and AI label scanning.

## Stack

- Next.js 16 (App Router) + React 19 + TypeScript
- Tailwind CSS v3 · Fraunces (display) + Manrope (body)
- Postgres via Drizzle ORM (Railway Postgres in prod)
- Email + password auth, signed httpOnly session cookie (no third-party auth service)
- Railway Buckets (S3-compatible) for yarn photos, pattern PDFs and covers
- Anthropic Claude (`claude-haiku-4-5` by default) for yarn-label extraction
- Ravelry API for canonical yarn data and pattern suggestions

## Setup

```bash
npm install
cp .env.example .env      # then fill in keys
npm run db:migrate        # once DATABASE_URL is set
npm run dev
```

Open http://localhost:3000. With no `DATABASE_URL` the app runs in demo mode with mock data and no auth gate.

### Env vars

| Var | Purpose |
| --- | --- |
| `DATABASE_URL` | Postgres connection string |
| `AUTH_SECRET` | 32+ random chars; signs the session cookie |
| `ALLOWED_EMAILS` | optional comma-separated allowlist for account creation |
| `S3_BUCKET` / `S3_ENDPOINT` / `S3_ACCESS_KEY_ID` / `S3_SECRET_ACCESS_KEY` / `S3_REGION` | object storage; uploads are disabled if unset |
| `ANTHROPIC_API_KEY` | enables real label scanning (mocked if absent) |
| `ANTHROPIC_MODEL` | optional override (default `claude-haiku-4-5`) |
| `RAVELRY_USERNAME` / `RAVELRY_PASSWORD` | optional; read-only Ravelry API key. When set, scanned labels are matched against Ravelry's yarn database (fiber/yardage/weight come from the canonical listing), and "What can I make?" on the yarn page and `/stash/make` suggests Ravelry patterns. Without it the "From Ravelry" rows are hidden. Responses are cached for 24 h in the `ravelry_cache` table |

### Railway

One project, three services:

1. **Postgres** — add from the "Database" menu. Nothing to configure.
2. **Bucket** — Create → Bucket. Private by default; the app serves files through `/api/files/…` after checking ownership.
3. **The app** — deploy from this GitHub repo. In its Variables tab add:
   ```
   DATABASE_URL          = ${{Postgres.DATABASE_URL}}
   AUTH_SECRET           = <openssl rand -base64 48>
   ALLOWED_EMAILS        = you@example.com,partner@example.com
   S3_BUCKET             = ${{Bucket.BUCKET}}
   S3_ENDPOINT           = ${{Bucket.ENDPOINT}}
   S3_ACCESS_KEY_ID      = ${{Bucket.ACCESS_KEY_ID}}
   S3_SECRET_ACCESS_KEY  = ${{Bucket.SECRET_ACCESS_KEY}}
   S3_REGION             = ${{Bucket.REGION}}
   ANTHROPIC_API_KEY, RAVELRY_USERNAME, RAVELRY_PASSWORD
   ```
   `npm start` runs pending migrations (`drizzle/*.sql`) before booting Next, so schema changes ship with the deploy.

Once it's up, open `/login`, create your account, and check `/whoami` to confirm every service shows as connected.

### Tests

```bash
npm test                  # vitest: weight mapping, suggestion building, Ravelry parsing
```

Tests and demo mode run on saved Ravelry responses in `lib/__fixtures__/`. Refresh them with
`RAVELRY_USERNAME=… RAVELRY_PASSWORD=… npm run ravelry:fixtures`.

### Schema changes

Edit `lib/db/schema.ts`, run `npm run db:generate` to write a migration into `drizzle/`, commit it. It applies on the next deploy (or `npm run db:migrate` locally).

## API for the iOS app

The website keeps working off its session cookie. Native clients use the same
signed token as a header instead:

1. `POST /api/auth/signin` (or `/signup`) with `{ "email", "password", "token": true }`
   → `{ user, token }`. No cookie is set.
2. Send `Authorization: Bearer <token>` on every request, including `/api/files/…`
   image and PDF URLs. A Bearer header that's present always wins over a cookie.
3. Tokens last 30 days. `POST /api/auth/refresh` swaps a valid one for a fresh one.
4. `403 "Password change required"` means the account has a temporary password:
   `POST /api/auth/change-password` returns a new token to use from then on.

Read endpoints (the write endpoints already existed):

| Endpoint | Returns |
| --- | --- |
| `GET /api/me` | `{ user, stats }` |
| `GET /api/yarns` | `{ yarns, locations }` |
| `GET /api/yarns/:id` | `{ yarn, projects }` (projects using it) |
| `GET /api/projects` · `/:id` | `{ projects }` · `{ project, yarns }` |
| `GET /api/patterns` · `/:id` | `{ patterns }` · `{ pattern }` |
| `GET /api/tools` | `{ needles, hooks, notions, locations }` |
| `GET /api/locations` | `{ locations }`, each with its `yarns` |

File URLs in responses (`imageUrl`, etc.) are relative paths; prefix them with the server's origin.

Editing yarn uses the existing `PATCH /api/yarns/:id` with snake_case keys (`brand`, `product_line`,
`colorway`, `dye_lot`, `fiber`, `weight_category`, `yardage`, `meters`, `skein_weight_grams`,
`needle_size`, `skeins`, `storage_location_id`, `notes`). The app sends only the fields that changed,
and `null` clears one. `DELETE /api/yarns/:id` removes the yarn, its photo, and its place in any
projects. Yarn objects include `needleSize` (added for the app's edit screen).

`POST /api/ravelry/resolve` with `{ "label": { brand, product_line, … } }` runs only the
Ravelry-matching step of a scan and returns `{ label, ravelry }` in the same shape as
`/api/scan-yarn-label`. The app uses it after reading a label on-device, so no photo is
sent. It needs a brand or product line (400 otherwise); without Ravelry credentials it
returns the label unchanged with `matchedBy: "none"`.

### Additions for the app's Projects, Patterns and Tools tabs

- Projects include `patternId`, `patternName`, `notes` and `imageUrl`. `PATCH /api/projects/:id` also
  takes `patternId` (or `null`). Changing `status` re-syncs `reserved` on the project's yarn (reserved
  while any Active project uses it). `DELETE /api/projects/:id` removes the project; its yarn stays and
  is freed unless another Active project uses it.
- Patterns include `pdfUrl`, the owner-gated file URL for the PDF (`pdfPath` is the storage key).
- `PATCH /api/tools` with `{ kind, id, quantity }` changes a needle's, hook's or notion's quantity.

### Row counter, using up yarn, photos (December 2026)

- Projects include `rowCount` (integer, default 0; migration `0005_row_counter`). `PATCH /api/projects/:id`
  takes `rowCount` (0–100000).
- `POST /api/projects/:id/use-yarn` with `{ "yarns": [{ "yarnId", "skeinsUsed" }] }` takes used skeins out
  of the stash in one transaction. Only yarn linked to that project counts; yarn with none left is deleted.
  Returns `{ ok, updated, deleted }`. The app offers it when a project is marked Completed.
- `POST /api/yarns/:id/photo` and `POST /api/projects/:id/photo`: multipart with one `photo` field
  (JPEG/PNG/WebP/HEIC, up to 10 MB). Replaces the photo, deletes the old file, returns `{ ok, imageUrl }`.
- The app also uses these existing website endpoints: `POST /api/yarns/move` (`{ ids, locationId }`,
  multi-select Move to Bin), `GET /api/suggestions` (What Can I Make?), and `/api/sessions/…`
  (Count a Batch: list, create, items, commit).

### Security notes

- Sign-in is limited to 30 tries per IP and 10 per email every 10 minutes, sign-up to 10 per IP
  per hour, and invite checks to 30 per IP every 10 minutes (429 after that). The limiter is
  in memory (`lib/rate-limit.ts`), which works because the service runs as one replica.
- Mutating `/api` requests that use the cookie must come from this site (`Origin` check in
  middleware). The app's Bearer requests aren't affected.
- Unexpected errors return a generic message; details go to the server log. Messages meant
  for people use `UserFacingError` (`lib/errors.ts`).
- Uploads: at most 4 photos of 10 MB each per request, covers must be JPEG/PNG/WebP/HEIC, PDFs
  up to 25 MB (middleware passes bodies up to 30 MB, see `next.config.mjs`). `/api/files` serves
  only image and PDF types inline, with `nosniff` and a sandboxing CSP.
- Bins (`storage_location_id`, `locationId`) and patterns (`patternId`) in requests must be the
  caller's own.
- Projects: `PATCH` with `status: "Completed"` accepts `finishedOn` ("YYYY-MM-DD", the phone's own
  day); leaving Completed clears the finish date.

### Error alerts

Unexpected server errors send a phone notification through [ntfy](https://ntfy.sh) when `NTFY_TOPIC` is
set (`lib/alerts.ts`). Both `serverError` in `lib/api.ts` and Next's `onRequestError` (`instrumentation.ts`)
send them. Each alert says only where it happened (the route's file pattern) and what kind of error it was,
never the message or request details, because anyone who knows the topic name can read it. Use a long
random topic name and subscribe to it in the ntfy app. There's at most one alert per route and error kind
every 15 minutes. Details are in the Railway logs. iPhone app crashes come from Apple instead: Xcode's
Organizer → Crashes, or App Store Connect.

### Invite-only sign-up

Sign-up always needs one of: an email in `ALLOWED_EMAILS`, an email in the `allowed_emails`
table, or an open invite code. (An unset `ALLOWED_EMAILS` no longer means open sign-up.) `POST /api/auth/signup` takes an optional
`"invite"` (any case, dashes ignored). Joining with a code adds the email to `allowed_emails`. The
code's use is claimed in the same transaction as the account, so a failed sign-up doesn't use a spot.

- `GET /api/auth/invite?code=…` (public) → `{ valid, label }` or `{ valid: false, error }`.
- Admins (`ADMIN_EMAILS`, comma-separated) manage codes at `/invites`: a name, a person limit, and
  how many days it lasts, plus a QR code linking to `/login?invite=CODE`. Behind it:
  `GET`/`POST /api/invites` and `PATCH /api/invites/:id` with `{ "revoked": bool }`. These return a
  404 for anyone else.

`DELETE /api/me` with `{ "password" }` permanently deletes the account: every
table row (via `ON DELETE CASCADE`) and every file under the user's folders in
the bucket. The App Store requires this for apps with sign-up; the website
exposes it at the bottom of `/whoami`. It also removes the email from `allowed_emails`.

## Status

- ✅ App shell + design system (soft neutrals + rainbow gradient accents)
- ✅ Email + password auth, middleware route gating, every query scoped to the signed-in user
- ✅ Stash: search/filter/palette view · scan flow · manual entry · detail page with edit/delete
- ✅ Patterns: PDF upload (private bucket, owner-gated file route) · auto-rendered first-page covers · "match with stash"
- ✅ Projects: create + edit allocation (add/remove yarn with auto-reserve), status pills, progress slider, resume from home
- ✅ Tools: needles, hooks, notions tabs with add/delete
- ✅ AI label scanning endpoint (real or mocked) + camera flow
- ✅ Ravelry canonicalization: scanned brand/line is matched to Ravelry's yarn DB; fiber, yardage, grams and weight come from the listing (AI tiebreak when several candidates fit; manual pick otherwise)
- ✅ Storage locations CRUD (Tools → Locations) wired into the yarn editor and detail page
- ✅ "What can I make?" — yarn detail page surfaces compatible patterns from your library, plus Ravelry patterns made with that exact yarn and popular same-weight patterns that fit the yardage on hand (Free only toggle, "Save to my patterns")
- ✅ Whole-stash "What can I make?" (`/stash/make`, from the Stash header): stash grouped by weight with total yards; tick yarns to combine their yardage; knitting/crochet and item-type filters
- ✅ Mobile pass: tighter 5-tab bottom nav, iOS safe-area, focus rings, scrollable filter rows
- ✅ Counting sessions (Stash → "Count a batch"): snap every skein on the phone with no typing — photos upload and are read in the background; "Same as last +1" for repeats; "+ back of band" re-reads with both photos. Review the batch on any screen as a live-updating table (inline edits, Enter to accept, Ravelry tags, merge-into-existing suggestions), then commit everything to the stash in one transaction.
