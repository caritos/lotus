# CLAUDE.md

Guidance for agents working on this template and on projects started from it.

## Carried over from the log (2026-12-27)

- `new-ios-app` copies `ios/Caritos` from committed `HEAD`: commit package changes first.
- This repo's log is `docs/superpowers/claude-md-log-archive.md` (the layout guard allows nothing else in `docs/`).
- Open (2026-12-19): #7 static-only mode decision; `install-backup-agent.sh` never loaded by real launchd; restore drill never run on a real server.

## Purpose

This starter is for a small, self-hosted web product: one Go binary (SQLite, JSON API,
embedded React app and static public pages), a documented systemd-user-service deploy behind an
NGINX reverse proxy, tested backups and restore, and an agent-friendly test setup. The example
feature is notes with an optional photo, behind email + password sign-in.

## Layout and layering

```
Repo root:  README.md  CLAUDE.md  AGENTS.md  .gitignore  .gitattributes
.github/            CI workflow
.claude/            shared settings, post-edit hook, /test and /backup-check commands
.claude/skills/     the new-web-app and new-ios-app skills; excluded from what a new app copies, ignored by rename.sh and layout.test.sh
docs/superpowers/   design history (specs and plans), the only thing at the root docs/
ios/                reserved for the native iOS app; no app yet, only a README (scaffold an app with the new-ios-app skill)
  Caritos/          in the starter repo only: shared Swift package, six products (CaritosDatabase, Logging, Networking, Security, Storage, UI); new-ios-app copies it into a new iOS app; the web wrapper leaves it out
web/                everything for the web platform; run its commands from here or with `make -C web`
  Makefile          test-fast, test, test-skills, test-ios, e2e-install, e2e, api, build, dev
  .nvmrc            Node pin
  deploy/           files installed on a server only: systemd units, nginx example and the server env template
  docs/             deploy.md, https.md, backups.md, testing.md
  scripts/          every script and its *.test.sh: deploy, smoke, restore, pull-backups, install-backup-agent, gen-api, rename, build-id, sync-public, layout
  dist/             compiled binary from `make -C web build` (ignored); the frontend build is NOT here, see below
  src/              React + TypeScript app
  public/           pages/*.html (public pages) and static/ (CSS, fonts, icons; served at /static/<path>); the source of truth
  test/e2e/         Playwright (specs, global-setup, config); Vitest tests sit beside the sources in src/
  api/              Go module (go.mod, module path = see go.mod)
    cmd/app/        CLI: serve (default), user create, backup, verify-backup, schema-version
    internal/
      config/ db/ uid/ version/ apigen/   leaf packages: import no feature package
      auth/ notes/ storage/ backup/ logging/ web/   features and infrastructure
      server/       HTTP wiring and middleware       app/   composition root
      apptest/ testutil/   test-only helpers (never imported by production code)
    embed/          package embed (embed.go) plus the GENERATED UI tree pages/ static/ spa/ (gitignored, .gitkeep tracked); the only go:embed source of the UI
    tests/          integration tests, embed checks, import-direction guard
    openapi.yaml    the API contract (source of truth)
```

`web/dist/` holds only the compiled Go binary. Vite's output (`pnpm build`) goes to
`web/api/embed/spa/` (ignored) instead of Vite's usual `dist/`, because `go:embed` can only embed
files inside the Go module.

Import-direction rules (enforced by `web/api/tests/boundary_test.go`):

- Handlers and stores (`notes`, `auth`, `storage`, `backup`, `logging`, `web`) never import
  `server`, `app` or `apptest`; only `server`, `app` and `cmd` compose features.
- `db`, `config`, `uid`, `version` and `apigen` are leaf packages: they import no feature package.
- `auth` does not import `notes`; `notes` gets its `*sql.DB` injected and does not import `db`.
- `web` (the embedded UI) is wired in by `server` only.

## Commands

| Command | What |
|---|---|
| `make -C web test-fast` | fast tier: `go test -short ./...`, `pnpm test`, `pnpm typecheck` |
| `make -C web test-skills` | fast tier of the skill tests (`.claude/skills/new-web-app/tests/run.sh --fast`; the full tier is `bash .claude/skills/new-web-app/tests/run.sh`, which scaffolds a real app from the committed `HEAD`, see `web/docs/testing.md`) |
| `make -C web test-ios` | `swift test --package-path ../ios/Caritos` (the shared Swift package); prints "skipped ios/Caritos tests: swift not installed" without `swift` (Linux CI), does nothing where `ios/Caritos` is absent |
| `make -C web test` | full tier: `go test -race ./...`, `go vet ./...`, Vitest, typecheck, generated-code check, shell script tests, `test-skills`, `test-ios` |
| `make -C web e2e-install` then `make -C web e2e` | Playwright against the built binary (not part of the other tiers) |
| `make -C web api` | regenerate `models.gen.go` and `schema.d.ts` from `openapi.yaml` |
| `make -C web build` | `pnpm build` (fills the embed directory) then `go build` into `web/dist/app` |
| `make -C web dev` | Go API on 127.0.0.1:8080 (data under `web/`) plus Vite on :5173; open http://localhost:5173/app/ |

The Makefile lives in `web/`: run `cd web && make test`, or `make -C web test` from the repo root. Examples elsewhere in this file use `make -C web`.
If the full suite is slow, run it in the background and wait for the result.

## Conventions

- Test first (red, green, refactor). Copy and styling changes need no failing test.
- SQLite: UUID text primary keys, Unix-millisecond integer timestamps, soft delete via
  `archived_at`. One owner of the connection (`internal/db`).
- Migrations are numbered `.sql` files embedded in the binary, applied in order inside a
  transaction. Never edit a released migration; add a new one (expand, then contract). The runner
  enforces this: it records each file's sha256 in `schema_migrations.checksum` (over the exact bytes, so
  whitespace and line endings count; `.gitattributes` keeps `*.sql` as `-text`) and refuses to run (naming the
  file, applying nothing further) when an applied file's bytes change. Files must be named
  `NNNN_description.sql` (`^[0-9]{4}_[a-z0-9_]+\.sql$`) with unique `NNNN`; gaps are fine.
- Never persist absolute file paths; store names relative to `DATA_DIR/storage`.
- Configuration is environment variables only. `web/deploy/.env.example` is the server template
  (`APP_ENV=production`, required `SESSION_SECRET` and `PUBLIC_ORIGIN` left empty); `make -C web dev` sets its
  own environment. Production refuses to start without `SESSION_SECRET` and `PUBLIC_ORIGIN`;
  `PUBLIC_ORIGIN` is validated and normalized; development mode warns when it listens beyond loopback;
  `deploy.sh` refuses a server `.env` that is not `APP_ENV=production` (override: `ALLOW_DEV_DEPLOY=1`).
  `deploy.sh` also refuses a port already held by another service, and with `EXPECT_PUBLIC_LISTENER=1`
  a loopback `ADDR` or a missing public listener (`ss`); see `web/docs/deploy.md`.
  `deploy.sh` runs a test gate (`go vet`, `go test -short`, `pnpm test`, `pnpm typecheck`) and a Node-major
  check against `web/.nvmrc` before anything changes (`SKIP_TESTS=1` skips only the tests, not the Node check), and
  warns when `${SERVICE}-backup.timer` is not enabled, or its state cannot be determined, on the server
  (`REQUIRE_BACKUP_TIMER=1` refuses both).
  Secrets never go in the repo.
- Embed everything static with `go:embed` so a release is one binary plus the server `.env`: migrations,
  the React build, public pages, CSS, fonts (they live in `web/public`; subfolders of `static/` are served at `/static/<path>`), icons,
  seed data, default config and email or text templates. Put seed data and templates in a `data/` or
  `templates/` folder inside the package that uses them (`//go:embed data/*`), never read them from disk at
  runtime, and have tests use the embedded `fs.FS`. Never embed anything written at runtime (the database,
  logs and uploads live under `DATA_DIR`), secrets or large media. Every 200 from `internal/web` carries an
  `ETag` and a matching `If-None-Match` is a bodiless 304, because embedded files have no mod time.
- A new endpoint needs three things, enforced by `web/api/tests/guardrails_test.go` (details in
  `web/docs/testing.md`): a literal `"METHOD /path"` route pattern, an `operationId` in `openapi.yaml`, and an
  integration test marked `// covers: <operationId>` (copy `notes_flow_test.go`).
- A new endpoint is private by default: `server.New` mounts everything under `/api/` behind `auth.Middleware` +
  `auth.Require`, so mount new routes inside that private mux (not directly on the top-level mux) and a signed-out
  request gets 401 (an unknown `/api/` path is 401 signed out, 404 signed in). A public endpoint must be added to
  the one allowlist, `publicRoutes` in `web/api/tests/guardrails_test.go`, WITH a reason, registered explicitly in
  `server.New`, and marked `security: []` in `openapi.yaml`; `TestAPIIsPrivateByDefault` and
  `TestPublicAllowlistMatchesTheSpec` fail otherwise.
- Money is stored as integer cents (no floats); the example schema has no money column.
- Generated code (`*.gen.go`, `schema.d.ts`) is never edited by hand; change `openapi.yaml` and
  run `make -C web api`. API types in the frontend come only from the generated client.
- Go: standard library first, errors wrapped with `%w`, `context.Context` first, `gofmt` and
  `go vet` clean, API responses are typed structs with explicit `json` tags.
- Web: TypeScript `strict`, no `any`, pnpm only (never npm, yarn, Jest or Bun).
- Middleware chain in `server.New` (outermost first): TrustedProxy, RequestID, RequestLog, Recover,
  SecurityHeaders, SameOrigin, BodyLimit. Every response carries `X-Request-Id` (an inbound one matching
  `^[A-Za-z0-9._-]{1,64}$` is reused, else 16 hex characters); the request log line and the panic log have
  `request_id`. A handler panic is a 500 `{"error":"internal error"}` (no panic value to the client; value and
  stack logged at Error), only logged when the response had already started, and `http.ErrAbortHandler` is
  re-panicked. Tests pin the order (`TestNewAppliesChain`, `TestWrapPanicOrder`).
- HTTPS and HSTS belong to the reverse proxy: the app never sends `Strict-Transport-Security`
  (see `web/docs/https.md` for the staged max-age rollout). Do not add it back in the middleware.
- Public pages (`/`, `/faq`, `/privacy`, `/terms`, `/support`) are plain static HTML; keep them
  true to the behavior, including every third-party network call.
- Build id: every HTML page the app serves (public pages, the 404 and "app not built" pages, the React
  app) has a footer with `Build YYYYMMDD-<short commit>` (UTC build date; `-dirty` when tracked files are
  modified; `unknown` as the commit outside git). `/healthz` reports it as `build_id`. The id is set only by
  `web/scripts/build-id.sh` passed as `-ldflags -X <module>/internal/version.BuildID=...` (`make -C web build`, `make -C web dev`,
  `web/scripts/deploy.sh`, `web/test/e2e/global-setup.ts`); never hard-code it. The web package substitutes it once at
  startup (before ETags and lengths): new HTML pages in `web/public/pages/` must contain the literal
  `@@BUILD_ID@@` exactly once inside a `site-footer` (a test enforces it); the React app reads it from the
  `build-id` meta tag in `web/index.html` (`__BUILD_ID__`). `smoke.sh` checks it after every deploy.
- Every subcommand runs under umask 077 (set in `run`), so the database, WAL/SHM, logs, uploads and
  backups are owner-only whichever command creates them.
- Backups: `app backup` writes daily sets `<stamp>`; `--label NAME` writes `<stamp>-NAME` sets pruned
  only against the same label (deploys use `--label predeploy --keep 5`). `pre-restore-*` copies are never
  pruned automatically. `pull-backups.sh` copies daily sets only.
- Housekeeping: `serve` purges expired sessions at start and hourly (`app.RunMaintenance`); `app.New`
  removes `storage/.upload-*` temp files older than an hour.

## Layout rule: frontend in `web/src` and `web/public`, one binary out

- Rule (decided 2026-10-29, implemented the same day): frontend source lives in `web/src` (React and TypeScript) or `web/public`
  (HTML templates and public pages, CSS, fonts, images, icons and Markdown content that Go renders). Nothing
  frontend goes in `web/api`, which is Go code only.
- `pnpm build` compiles `web/src` into `web/api/embed/spa/`; `bash web/scripts/sync-public.sh` copies
  `web/public/{pages,static}` into `web/api/embed/pages/` and `static/`. Everything in `web/api/embed/` except
  `embed.go` and `.gitkeep` is generated and gitignored; never edit it. Every `make` target, `pnpm build`
  (`prebuild`), `deploy.sh`, the e2e harness, CI and the post-edit hook (on an edit under `web/public`) run the sync.
- `go build` embeds only that folder: `package embed` has one `//go:embed all:*` (it always matches `.gitkeep`, so
  a missing build compiles), and `internal/web` takes `pages/`, `static/` and `spa/` from it. `go:embed` cannot reach
  outside the Go module, so the frontend is built and synced first and Go embeds the result. `/app/` is only the URL
  mount of `spa/`; templates and pages sit beside it and are not reachable through it.
- Fail fast: `requireUI` in `internal/web` (and `TestMain` in `web/api/tests`) report an empty embed tree with
  "run `pnpm build` in web/ first", instead of a "file does not exist" panic.
- The output is one static Go binary with no files beside it except the server `.env`. A fresh clone needs
  `bash web/scripts/sync-public.sh` (any `make` target does it) before a bare `go test` or `go build`.
- Guard: `web/scripts/layout.test.sh` fails when a tracked file with a frontend extension (`.html .css .woff
  .woff2 .svg .png .ico .js .ts .tsx`) sits under `web/api`, or when anything but `embed.go` and `.gitkeep` is tracked
  in `web/api/embed`.

## Known properties

- Sign-in lockout is a denial-of-service lever, by design of a simple in-memory throttle: 20 failed
  sign-ins for one email lock that account for 15 minutes, from anywhere; and with `TRUSTED_PROXY`
  empty behind a proxy, 50 failures from anyone lock every user behind the proxy's address for
  15 minutes. Set `TRUSTED_PROXY` correctly; a restart clears the counters. See `web/docs/deploy.md`.
- The deploy health check probes `127.0.0.1:<ADDR port>`, so `ADDR` must be loopback, `0.0.0.0` or
  `:<port>`, never a single non-loopback address.

## Run, verify, deploy

- Run locally: `make -C web dev`, create a user with
  `cd web/api && printf 'a-long-password\n' | DATA_DIR=.. go run ./cmd/app user create you@example.com`.
- Verify: `make -C web test-fast` while working (`cd ios/Caritos && swift test`, or `make -C web test-ios`, for the Swift package), `make -C web test` before merging (it includes `test-ios`), `make -C web e2e` for UI changes.
- Deploy, HTTPS and backups: [web/docs/deploy.md](web/docs/deploy.md), [web/docs/https.md](web/docs/https.md),
  [web/docs/backups.md](web/docs/backups.md). Tests: [web/docs/testing.md](web/docs/testing.md).
- Rename the starter for a real project with `web/scripts/rename.sh <module-path> <name>`. The shipped name `app`
  is also a Go package (`internal/app`), the embed directory (`web/api/embed`), the `/app/` URL mount and
  the `APP_` env prefix, so the script never replaces the bare word: it reads the current module path and name
  from `web/api/go.mod` and `web/api/cmd/`, and replaces the name only in project-name contexts (module path,
  `cmd/<name>`, `web/dist/<name>`, `<name>_session`, `<name>.db`, unit names, `~/<name>`, `<NAME>_BIN`, page title
  and `<h1>`; the full list is in the header of the script). Prose is not rewritten; `web/scripts/rename.test.sh`
  renames to several names and back (byte-identical) and shows the generic uses are untouched.
- A fresh checkout is called `app`, which is generic: the server and Mac names built from it (`~/<name>`,
  `<name>.service`, `<name>.db`, `com.<name>.backup-pull`) can clash with another app. Run `web/scripts/rename.sh` before a real deployment. That is the only supported route;
  overriding `REMOTE_BASE`/`SERVICE` alone leaves `restore.sh`, the unit files and the Mac agent generic.
  `rename.sh` rejects a name that is reserved (directory and variable words such as `web`, `data`; the `RESERVED`
  list is only a fast pre-filter) or that already occurs in the tree in a context it rewrites (checked at run
  time: renaming back would not be exact); `rename.sh --check <module-path> <name>` runs these checks only.

## Node and pnpm

Node 24 (`web/.nvmrc`, `engines`). pnpm comes from corepack: `corepack enable`; `package.json`
pins `packageManager`. Commit `pnpm-lock.yaml`. `typescript` is pinned to 5.9.x because
`openapi-typescript` 7 needs the TypeScript 5 compiler API.

### Done

Moved to [docs/superpowers/claude-md-log-archive.md](docs/superpowers/claude-md-log-archive.md).

### Not yet verified

- A real SSH deploy to a server and a real systemd user service.
- The real `rrsync` gate for the pull key and `mv -T` on Linux (only a fake `mv` is tested).
- Browsers other than Chromium.
- The OpenAPI contract against a second client.
- Windows.
- The new-ios-app skip on the real ubuntu CI runner is simulated with a restricted PATH, not seen in CI.
- Caritos `KeychainStore` on a simulator and a device (access groups, entitlements); only the Mac Keychain path is tested, and only with `CARITOS_REAL_KEYCHAIN=1`.
- Caritos `HTTPTransport`, `Database` and `JSONFileStore` are used by no app yet. `FileLogger` and the `CaritosUI` pieces Peony uses (`SettingsRow`; `Haptics.impact` once it is wired in) are covered by unit tests only; not yet seen in a simulator or on a device.
- An Xcode build of a scaffolded app that resolves the nested Caritos package (xcodebuild / `deploy.sh`) has not been run;
  only `swift test` on macOS has (plus an iOS Simulator `xcodebuild` of the `CaritosUI` scheme in the starter itself).
- `ErrorBanner` with VoiceOver on a device.

### Deferred

Caritos package
- `sync-caritos.sh` to re-copy a newer snapshot of `ios/Caritos` into an app that already has one (the scaffold copies once).
- Per-app adoption, Stark first (it would take Logging, Security and UI); no app is migrated.
- An `HTTPTransport` stub for apps' tests (only the package's own tests have a `URLProtocol` stub).
- fressh versions its schema with a `schema_version` table, not `PRAGMA user_version`, so adopting `CaritosDatabase` there
  needs a bridge migration.
- caritos-com's transport has `upload(for:fromFile:)`, which `HTTPTransport` lacks.
- `FileLogger` keeps session files forever (no retention).
- OPEN DECISION for the author before the first app adopts `JSONFileStore`: `load()` returns nil after moving a corrupt or
  newer-version file aside, which a caller cannot tell from "no file" (the global rule says storage errors must surface,
  not look like empty data). Options: a `loadReportingAside()` variant, or a thrown `.movedAside(URL)` on the first load.
- `FileLogger` log files are created with default permissions (0600 would matter on macOS); `JSONFileStore` does not
  validate `name` for path separators or `..`.
- Minors from the build, by product:
  - Package: the layout guard greps a product name anywhere in `Package.swift` (anchor on `.library(name: "X"`) and does not check tools version, platforms or the sqlite3 link.
  - Security: no unicode or empty-value Keychain test, no concurrency test for `InMemorySecretStore`, `KeychainError` sits in `InMemorySecretStore.swift`.
  - Logging: same-second sessions sort arbitrarily, a `DateFormatter` is built per call, no concurrent-log test.
  - Networking: long server messages are not truncated.
  - Database: `Int32` lengths trap on 2 GB text or blobs, the WAL mode result is unchecked, a `Transaction` handle can escape its body, `DatabaseLocation` accepts `../` in the file name, no commit-failure rollback test; `Migrator` wraps `CancellationError` as `.failed` and has no two-process concurrency test.
  - UI: `HexColor` masking of values over 24 bits is untested, no `#Preview`s, `Haptics` creates a generator per call without `prepare()`.
  - Scaffold tests: no test for a symlinked script loop, a failure of the two scaffolds of the real checkout (direct, linked) is not counted in `fail`.

Frontend layout
- `make -C web dev` syncs `web/public` once at start; an edit under `web/public` (or a rebuilt `web/src` bundle) needs a restart because
  `go run` embeds at build time. A watcher (fswatch on `web/public`, `web/src` and `web/api`, then sync and restart) is not built.

iOS (no app in `ios/` yet)
- Scaffold the app with the `new-ios-app` skill and wire its `ship.sh` / `deploy.sh`.
- Generate the Swift models from `web/api/openapi.yaml` and commit them; no hand-written API types.
- Decide native auth: the API uses a cookie session and checks `Origin` on mutating requests, so a native client
  needs matching cookie handling or a token login endpoint.
- Example screens: sign in, notes list, a note with a photo.
- `web/scripts/rename.sh` does not know about the bundle id, `project.yml` or Kit names; extend it when the app exists.

Server and HTTP
- Login decoder accepts unknown fields and trailing data; require `Content-Type: application/json`.
- Zoned IPv6 and ported entries in `X-Forwarded-For` are not stripped; short mapped trusted-proxy prefixes widen to everything.
- `server.New` silently trusts no proxy on a bad config; its parameters for deps are partly unused.
- `app.New` migrates under `context.Background()` instead of the signal context.
- "listening" is logged before the bind is confirmed; log files created earlier keep their old modes.
- Photo handling: an orphan photo file left after a failed old-file delete is never swept.
- Photo handling: a client disconnect during save logs as 500.
- `PATCH` with a `null` body is a silent no-op; `multipart/mixed` is accepted.
- `openapi.yaml` declares no 500 responses.
- `PUBLIC_ORIGIN` with a non-ASCII (IDN) host is lowercased but not converted to punycode, which is what browsers send; write it in punycode.

Auth
- The dummy bcrypt hash is built on the first unknown-user login, not at startup.
- The old session is not revoked on re-login.
- `user create` echoes the password on a TTY (piping is the documented way); duplicate email is detected by error text.

Frontend
- Rejected fetches leave "Loading..." with an unhandled rejection in the session, list and edit views.
- `NoteEdit` shows a stale note when the id changes; `RequireAuth` drops the requested path on redirect.
- `make -C web dev` only works from exactly http://localhost:5173 (127.0.0.1 fails the same-origin check).
- The test setup swaps FormData/File/Request for a jsdom quirk; remove it when jsdom allows.
- `openapi-typescript --binary` would type the photo as a Blob and remove the upload serializer workaround.
- `clean-app.mjs` could guard that the directory is named `app`.

Backups, restore and deploy
- Pull script: `mv` results are unchecked, `DEST` of `/` or `$HOME` is not rejected, stale partials with a newer stamp stay forever.
- Pull script: `KEEP` below server retention causes re-pull churn; `pre-restore-*` and `DEST/failed` are never pruned.
- Pull script: a FIFO swapped in before open can block; ssh path, `osascript` and a real systemd are untested.
- The `LOAD_ENV` parser in `deploy.sh` differs from systemd's (quotes and CRLF are rejected for the keys it reads: `APP_ENV`, `DATA_DIR`, `ADDR`).
- The pre-deploy backup runs the active release's `backup --label`; a fork deploying over a binary built before `--label` existed must take that first backup by hand AND install a current binary by hand (`web/docs/deploy.md`, step 6).
- `After=network.target` does nothing in a user unit; `SSH_E` is built twice in `deploy.sh`.
- `rrsync` with `REMOTE_DIR=/` is unverified against the real tool; `shellcheck` was not available.

Tests
- Several assertions are weak or probabilistic: the migration concurrency test, transaction-after-expiry, the traversal test, spec path substring check, the unmounted-routes check, and some e2e heading and URL checks.
- Missing cases: a positive control for the cross-origin and cookie tests, PUT photo cross-user, oversize upload in e2e, file bytes in the upload unit test.
- The boundary guard uses a denylist, exact-match imports and scans `internal/` only; its own unit test is thin.
- e2e: the port is chosen at config load (small race), a signal-killed server is noticed only after the 20 s timeout, `E2E_SKIP_BUILD=1` without a prior build fails confusingly, missing `pnpm` or `go` errors are unfriendly.
- `TestRunDefaultsToServe` mutates the package-level `commands`; a few test names and variables are misleading.
- The maintenance goroutine's wiring in `serve` (start, cancel, wait before close) has no serve-level test; `app.RunMaintenance` itself is tested.

## Dated logs

Done and deploy history is in [docs/superpowers/claude-md-log-archive.md](docs/superpowers/claude-md-log-archive.md). It is not loaded automatically: read or grep the matching entry before changing that feature. Add new dated entries to the end of that file; keep open items (not yet verified, deferred) here.
