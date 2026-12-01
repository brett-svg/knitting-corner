# Purlfolio: App Store submission

Everything App Store Connect asks for, ready to paste. Bundle ID `com.brettmeadors.KnitCorner`,
version 1.0 (build 1).

## App information

| Field | Value |
|---|---|
| Name | Purlfolio |
| Subtitle (30 max) | Yarn stash, patterns, projects |
| Primary category | Lifestyle |
| Secondary category | Productivity |
| Age rating | 4+ (answer "None" to every question) |
| Privacy policy URL | https://knit.meadors.io/privacy |
| Support URL | https://knit.meadors.io/support |
| Copyright | 2026 Brett Meadors |

## Promotional text (170 max)

Snap a yarn label and Purlfolio fills in the rest. Keep your stash, patterns and projects together, on your iPhone and the web.

## Description

Purlfolio is a home for everything you knit with.

YOUR STASH, AT A GLANCE
• Photograph a yarn label and your iPhone reads it: brand, yarn, colorway, weight, yardage and dye lot. Purlfolio matches it to Ravelry's yarn database to fill in the rest.
• Browse your stash as a photo grid or a color palette. Filter by weight, search by colorway or brand, group by weight or bin.
• Your stash works offline.

PATTERNS THAT KNOW YOUR STASH
• Add a pattern PDF and Purlfolio reads the name, gauge, yarn weight and yardage for you.
• Open your PDFs right in the app.
• See which yarn in your stash could make each pattern, and whether you have enough.

PROJECTS FROM START TO FINISH
• Plan a project, add yarn from your stash, and track progress.
• Yarn on the needles is set aside, so you don't plan it twice.
• Making a gift? Note who it's for and when it's needed.

TOOLS AND STORAGE
• Keep track of your needles, hooks and notions.
• Organize yarn into bins and print labels listing what's inside each one.

Purlfolio is invite-only for now. Ask the person who invited you for a code.

## Keywords (100 max, comma-separated, no spaces)

knitting,yarn,stash,crochet,patterns,ravelry,knit,skein,fiber,project,tracker,organizer,wool

## What's New (version 1.0)

First release.

## App Privacy ("nutrition label")

Tracking: **No.** Data collected, all **linked to the user**, **not used for tracking**,
purpose **App Functionality** only:

| Data type | Why |
|---|---|
| Contact Info → Email Address | Sign-in |
| User Content → Photos or Videos | Yarn label photos (when the server reads a label) |
| User Content → Other User Content | Stash, patterns (PDFs), projects, notes |

Not collected: location, contacts, health, financial info, browsing or search history,
identifiers for tracking, usage data, diagnostics.

## Export compliance

Uses only standard HTTPS encryption. `ITSAppUsesNonExemptEncryption` is set to NO in the app, so
App Store Connect won't ask on each upload.

## Notes for App Review

> Purlfolio is invite-only, so please use this demo account, which has sample yarn, a project
> and a pattern:
>
> Email: (demo account email)
> Password: (demo account password)
>
> - Add Yarn: the app reads yarn labels on the device with Apple's Vision framework and the
>   Foundation Models framework (Apple Intelligence). On devices without Apple Intelligence, the
>   photo is sent to our server, which uses Anthropic's Claude to read it. The app says this on
>   the Add Yarn screen.
> - Account deletion: Account (person icon, top right) → Delete Account.
> - Privacy policy and support are also linked under Account.

## Screenshots

6.9-inch (1320 × 2868), in `ios/screens/appstore/`: home, stash, projects, patterns, tools.
Retake with `SIM="iPhone 18 Pro Max" ios/scripts/screens.sh` after setting the status bar to
9:41 (`xcrun simctl status_bar "iPhone 18 Pro Max" override --time 9:41 --batteryLevel 100`).
