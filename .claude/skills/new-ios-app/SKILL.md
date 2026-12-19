---
name: new-ios-app
description: Use when starting a new native iOS (Swift/SwiftUI) app or mobile project, scaffolding an Xcode project, or when an iOS project is missing ship.sh / deploy.sh for TestFlight upload and installing on the iPhone.
---

# New iOS App

## Overview

Every iOS app gets the same skeleton and two scripts from the first commit, so it can be tested on the phone immediately:

- `ios/App/deploy.sh` - build and install on the connected iPhone (fast loop)
- `ios/App/ship.sh` - build, bump build number, upload to TestFlight (no Xcode GUI)

## Scaffold

```bash
bash <lotus-repo>/.claude/skills/new-ios-app/scripts/scaffold.sh <repo-dir> <AppName> <bundle-slug> ["Display Name"]
# also via ~/.claude/skills/new-ios-app once linked; e.g. bash .../scaffold.sh ~/src/fressh Fressh fressh "Fressh"
```

Creates (never overwrites an existing `ios/`): `ios/Package.swift` (`<App>Kit`, Swift Testing, `swift test` on Mac), `ios/App/<App>/project.yml` (XcodeGen, bundle `com.caritos.<slug>`, team `3U8L77G9QV`, iOS 17, encryption key false), a thin SwiftUI app, a placeholder alpha-free icon, `ship.sh`, `deploy.sh`, `ExportOptions.plist`, `app.env`, and a project `CLAUDE.md`.

Then: `cd <repo>/ios && swift test`, `ios/App/ship.sh --check`, `ios/App/deploy.sh`.

## Caritos package

The scaffold copies the shared Swift package `<lotus>/ios/Caritos` from lotus's committed `HEAD` (`git archive`, so uncommitted edits, untracked files and `.build` never reach the app; it refuses, creating nothing, when lotus is not a git repo or `HEAD` has no `ios/Caritos`; scaffolding into lotus itself leaves its `ios/Caritos` alone) into `ios/Caritos` and makes the Kit depend on it (`.package(path: "Caritos")`, product `CaritosLogging`; `CaritosLinkTests` proves the link). It holds six libraries: `CaritosLogging`, `CaritosDatabase` (SQLite), `CaritosNetworking`, `CaritosSecurity` (Keychain), `CaritosStorage` (JSON file store) and `CaritosUI` (shared views, `Color(hex:)`). Add the other products to the Kit target as needed. The copy is a snapshot: do not edit it in the app; fix lotus first (test-first), then re-copy. Tests: `bash .claude/skills/new-ios-app/tests/scaffold.test.sh [--fast]`.

## One-time setup

| Where | What |
|---|---|
| Once per machine | `~/.appstoreconnect/private_keys/AuthKey_<ID>.p8` (download once) and `~/.appstoreconnect/env` with `API_KEY_ID=` and `API_ISSUER_ID=`. Same key for every app. |
| Once per app, **manual** | Create the app record in App Store Connect for the bundle ID (the API cannot). Do this right after choosing the name, before the plan runs, or the first `ship.sh` fails. |
| Once per app | Replace the placeholder icon (opaque 1024px, no alpha; `~/src/generate-ios-icon`). |

Automatic, by `ship.sh` via `asc-verify.mjs`: creates the Internal TestFlight group with automatic distribution, adds `TESTER_EMAIL` if set, waits for the build to reach `VALID`, and exits non-zero otherwise. Processing at Apple takes roughly 10 to 30 minutes.

## Quick reference

| Command | Does |
|---|---|
| `./deploy.sh` | Install on the only connected iPhone; errors and lists names if several |
| `./deploy.sh "16 Plus"` / `DEVICE=...` | Pick by name substring |
| `./deploy.sh --list` | Show devices and the pick |
| `./ship.sh --check` | Regenerate project, unsigned simulator build, verify credentials; uploads nothing |
| `./ship.sh` | Archive, upload, write the new build number to `project.yml`, then wait for `VALID` (exit 0 = installable from TestFlight) |
| `NEXT_MARKETING_VERSION=2.0 ./ship.sh` | Also change the marketing version |
| `tests/ship.test.sh --app <app>/ios/App` | Rehearse an app's `ship.sh` with fake tools and print versions before and after |

After `ship.sh`, commit `project.yml` and the regenerated pbxproj. It never submits for review.

## Simulator taps and share extensions

See `~/.claude/docs/ios-gotchas.md`: the idb workaround for Xcode 27, and what Pix's share extension needed.

## Older apps

`app.env` switches for older or unusual apps: `VERSION_BUMP=patch` (also bump the marketing patch), `ARCHIVE_CHECK=<script>` (run on the archive before upload). Without a `project.yml`, `ship.sh` reads and writes the versions in the pbxproj. To update an older app, copy `ship.sh`, `asc-verify.mjs` and `ExportOptions.plist` verbatim and put differences in `app.env`. Tests: `bash .claude/skills/new-ios-app/tests/ship.test.sh`.

## Common mistakes

- Creating the App Store Connect record without asking for the listing name first: names get taken ("Pix" was). The home screen name can differ.
- Adding or deleting Swift files without `xcodegen generate` (deploy/ship run it, Xcode does not).
- Universal app (`TARGETED_DEVICE_FAMILY "1,2"`) without all four iPad orientations: ASC error 90474.
- `ITSAppUsesNonExemptEncryption: YES`: upload fails ITMS-90592. Keep `NO`.
- Running `ship.sh` over SSH with a locked keychain: `security unlock-keychain ~/Library/Keychains/login.keychain-db`.
- Marketing version string differing from the one created in App Store Connect (`2.0` vs `2.0.0`).
- Copying an older app's `ship.sh` instead of this one: some lack the `/usr/bin` PATH fix or hard-code key IDs.

## Not covered

Backend, website (`<app>.caritos.com`), Settings/legal screen, SQLite and Keychain code: see the project `claude/CLAUDE.md` for where the best existing versions live.
