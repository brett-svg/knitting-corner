# knitting-corner

Monorepo for Purlfolio (formerly Knitting Corner; internal names like the repo, `KnitCorner` targets and bundle ID are unchanged):
- Repo root: the Next.js web app and backend API (deployed to Railway). See README.md.
- `ios/`: the native iPhone app "Purlfolio" (Swift + SwiftUI). This is the main focus of work in this folder.

The iOS app talks to the same backend. The API contract (Bearer-token auth, endpoints, file URLs)
is documented in README.md under "API for the iOS app". When the iOS app needs a backend change,
make it in the web code here and keep that README section current.

First app for its developer: explain non-obvious Apple concepts briefly when introducing them.

@~/.claude/standards/apple-dev.md

## iOS project specifics
- Project: `ios/KnitCorner/KnitCorner.xcodeproj` (Xcode 27 text-format `project.xcproj`).
  Folders are synchronized groups: new files under `ios/KnitCorner/KnitCorner/` join the app target automatically.
- Scheme `KnitCorner`. Targets: `KnitCorner` (app), `KnitCornerTests` (Swift Testing), `KnitCornerUITests` (XCTest UI).
- Bundle ID `com.brettmeadors.KnitCorner`; display name "Purlfolio". User-facing text uses `Brand.appName`; change it and `INFOPLIST_KEY_CFBundleDisplayName` together.
- Deployment target: iOS 27.0, iPhone only (raised from 26 on 2026-11-28 for on-device image AI, AsyncImage auth+caching, SwiftData sectioned queries). All users have Apple Intelligence-capable iPhones. Swift 6, strict concurrency `complete`, default actor isolation MainActor.
- Simulator for verification: iPhone 18 Pro on iOS 27.2 (newest installed runtime as of 2026-11-28).
- Backend: production `https://knit.meadors.io` (Railway project "gallant-enthusiasm", service
  "knitting-corner"). Set in `APIClient.productionBaseURL`.
- Auth: `AuthModel` (environment object) owns sign-in state; the token lives in the Keychain via
  `KeychainTokenStore`. Screens call `auth.api` and pass errors to `auth.handle(_:)` so a 401 signs out.
- Navigation: `MainTabView` has five tabs (Home, Stash, Projects, Patterns, Tools). The web app's
  Labels page belongs under Tools. Each tab root owns its `NavigationStack` and adds
  `.toolbar { AccountToolbarItem() }` for the account sheet.
- Launch arguments (DEBUG only): `-resetSession` starts signed out; `-uiTestSignedIn` starts signed in
  against canned data in `App/UITestSupport.swift`. Use it for UI tests and screenshots of signed-in
  screens, and extend its replies as new endpoints are used.
- Contrast: iOS's default gray for list section headers and `LabeledContent` values falls just under
  4.5:1 and fails the audit. Use `SectionHeader("…")` and `ValueRow` instead. Error messages use `ErrorRow`.
  Don't use a disabled button as validation; keep it tappable and say what's missing.
- Don't hang `.task`/`.onAppear` on a `Group` that switches content. It re-runs for every child.
- Offline cache: SwiftData. `StashYarn` (`@Model`) mirrors the server; `StashSync.apply` upserts and deletes
  on each refresh; `RootView` wipes it plus the image cache on sign-out. Screens read through `Query`.
  For runtime-changeable grouping, store a plain `Query<…, SectionedResults<…>>` (the `@Query` macro
  needs a fixed `sectionBy:`). See `StashResults`.
- Private images: `AsyncImage(request: auth.api.fileRequest(path:))`; `MainTabView` installs the
  disk-cached `ImageSession.shared` via `.asyncImageURLSession`.
- UI tests: use `app.auditAccessibility()` (AuditHelpers.swift), not `performAccessibilityAudit()`. It logs
  "AUDIT-ISSUE" lines with the element's label and frame. Audit screens at rest, before scrolling.
  Attach screenshots with `XCTAttachment` and review them exported from the .xcresult.
- Adding yarn (`Scan/`): `LabelScanner` runs read → Ravelry → review → save. Reading prefers
  `OnDeviceLabelReader` (Vision text recognition + Foundation Models, iOS 27). It falls back to
  `POST /api/scan-yarn-label` (Claude). Matching uses `POST /api/ravelry/resolve`, which is treated as
  optional: a 404 means "no match". On-device reading needs a real iPhone; the simulator gets
  `UITestSupport.FakeLabelReader` in `-uiTestSignedIn` mode.
- Don't render SwiftUI (`ImageRenderer`) before the first window exists. It resets the app's accent color.
  Presented sheets also get an explicit `.tint(Brand.accent)`.
- Editing yarn: `YarnEditSheet` + `YarnEditor`. The form sections (`YarnFieldSections`) are shared with
  Add Yarn's review step. `LabelDraft.patch(from:)` sends only changed fields (`null` clears). After saving,
  the yarn is re-fetched and upserted with `StashSync.upsert`. Delete goes through `StashStore.delete`.
  The `-uiTestSignedIn` fake server keeps edits and deletes for the run.
- App icons: `AppIcon` (Rainbow) plus alternates `AppIcon-<Name>` listed in
  `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`. Each has an `IconPreview-<Name>` image for the
  picker (Account → App Icon, `AppIconPicker.swift`). Adding one means updating all three.
- Sign-up is invite-only (see README "Invite-only sign-up"); the Create Account form has an invite code field.
- Tabs: Projects (`ProjectStore`, `ProjectDetailView`, `StashYarnPicker`), Patterns (`PatternStore`, PDF via
  `PatternPDFView` + `PatternPDFCache`, add-from-PDF in `PatternEditSheet`), Tools (`ToolStore`; needles,
  hooks, notions, bins, bin labels), Home (dashboard). Each feature keeps its endpoints in an
  `extension APIClient` file (`ProjectsAPI.swift` etc.) using `send`/`sendExpectingOK`/`sendMultipart`.
  The `-uiTestSignedIn` fakes for them are in `App/UITestSupport+Library.swift`.
- Testing (fast first; every command has a hard time cap so a hang ends quickly):
  - `ios/scripts/test-unit.sh`: unit tests, ~10 s. The default check after logic changes.
  - `ios/scripts/screens.sh [light|dark] [xxxl]`: screenshots of each tab in sample-data mode
    (`-startTab <tab>`), ~5 s a screen, into `ios/screens/`. The default visual check.
  - `ios/scripts/test-ui.sh <Suite>`: one UI test suite, 60 s per test. Run `all` only before an App Store submission.
  - Vision text recognition never answers in the simulator: Vision tests are skipped there, and app code
    wraps Vision and on-device model calls in `Deadline.run` so a stall can't hang a screen.
  - When hosting unit tests the app shows a blank window (no network, no Keychain), which keeps runs fast.
- Post-launch features: row counter (`RowCounterView`), Use Up Yarn after finishing (`UseUpYarnSheet`),
  photo replace (`PhotoChangeSection`), Select → Move to Bin (Stash menu), What Can I Make? (`Patterns/`),
  Count a Batch (`Batch/`, server scan sessions). Projects and patterns work offline through
  `OfflineResponses` (last good GET replies on disk, wiped on sign-out); the lists show `OfflineNote`.
  UI tests: `PostLaunchUITests`. On iOS 27.2 the Dynamic Type audit flags random standard List rows,
  so list-heavy screens skip it and `testLargestTextSize` screenshots them at AX-XXXL instead.
- Row counting: everything goes through `RowCounting` (saved on the phone first, queued offline, retried on
  foreground). It's registered with `AppDependencyManager` in `KnitCornerApp.init` for the intents in
  `Shared/CountingIntents.swift` (Siri phrases in `CountingShortcuts`). Those are `LiveActivityIntent`s, so they
  run in the app even from the `PurlfolioWidgetsExtension` target (Live Activity + Control Center button);
  `Shared/` compiles into both, and `WIDGET_EXTENSION` compiles out the app-only parts. No App Group: the
  extension only draws what `LiveCounter` sends it.
- Knit from Pattern (`KnitFromPatternView`): PDF + PencilKit notes per page (`AnnotatedPDFView`, PDFKit page
  overlays) + row marker; stored locally by `KnittingNotes`, wiped on sign-out.
- `.borderedProminent` keeps its label to one line, which the audit reports as "Text clipped" at large sizes.
  For big primary buttons, draw a capsule (`.buttonStyle(.plain)` + background) with wrapping text.
- Errors: server errors become ntfy phone alerts (`lib/alerts.ts`, README "Error alerts"). App crashes: no SDK,
  Apple's reports only. After each App Store release, and again a few days later, check Xcode Organizer →
  Crashes (or App Store Connect) for the new version.
- Text in grids or custom list rows: add `.fixedSize(horizontal: false, vertical: true)` if the audit reports "Text clipped".
  Prefer an `HStack` icon+text over `Label` in tight rows.
