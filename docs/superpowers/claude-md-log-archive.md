# CLAUDE.md log archive

Dated history moved out of CLAUDE.md, word for word.

## Log

### Done (2026-10-27)

- Issues #1, #6 and part of #7 (2026-12-19): `web/docs/deploy.md` step 6 says how to get past the pre-deploy
  backup on a release without `backup --label` (checked against a real old binary, not on a real server);
  `rename.test.sh` runs the layout guard's self-tests under one new name instead of four (1547 s to 439 s under load,
  82 checks either way; `RENAME_TEST_FULL=1` runs them all); a public page with a trailing slash is a relative 301.
  #7 still open: the static-only mode decision and the wrapper notes.
- Caritos package (2026-10-29): `ios/Caritos/` is a shared Swift package (swift-tools 5.9, iOS 17 and macOS 14) with six
  products: `CaritosDatabase` (SQLite wrapper, `Migrator`, `DatabaseLocation`), `CaritosLogging` (`FileLogger`),
  `CaritosNetworking` (`HTTPTransport`, `APIError`), `CaritosSecurity` (Keychain secret store, in-memory fake),
  `CaritosStorage` (`JSONFileStore`) and `CaritosUI` (`ErrorBanner`, `EmptyStateView`, `SettingsRow`, `Haptics`,
  `Color(hex:)`). Tests: `cd ios/Caritos && swift test`; the real-Keychain tests run only with `CARITOS_REAL_KEYCHAIN=1`
  (`CARITOS_REAL_KEYCHAIN=1 swift test --filter CaritosSecurityTests`). `new-ios-app` copies the package into a new app and
  depends on it (`.claude/skills/new-ios-app/tests/scaffold.test.sh`, `--fast` skips the app's `swift test`); the
  `new-web-app` wrapper leaves `ios/Caritos` out; `web/scripts/layout.test.sh` checks it. `make -C web test-skills` skips
  the new-ios-app tier with "skipped new-ios-app tests: xcodegen or swift not installed" when either tool is missing (CI
  is Linux; see Not yet verified); `.claude/skills/new-ios-app/tests/makefile-skip.test.sh` tests the skip (simulated by hiding the tools from PATH) and that the tier runs when both exist.
  First adopter (2026-10-31): Peony (the book reader) copied the package as a snapshot of `81f0265` and uses `CaritosLogging` and
  `CaritosUI` only. It needed a light-impact haptic, so `Haptics.impact(_ style:)` with `Haptics.ImpactStyle` (`light`, `medium`,
  `heavy`) was added here first, test first, for Peony to re-copy.
  Final-review fixes (2026-10-29): `make -C web test-ios` runs `swift test --package-path ../ios/Caritos` and is part of
  `make -C web test` (not `test-fast`); it prints "skipped ios/Caritos tests: swift not installed" without `swift` and does
  nothing where `ios/Caritos` is absent (a new web app); `makefile-skip.test.sh` covers it. `new-ios-app` copies the package
  from the starter's committed `HEAD` (`git archive`), so uncommitted edits, untracked files and `.build`/`.swiftpm` never reach
  an app; it refuses, creating nothing, when the starter is not a git repo or `HEAD` has no `ios/Caritos`, and leaves
  `ios/Caritos` alone when the target is the starter itself (all tested against throwaway git copies). The generated app's
  `CLAUDE.md` calls `ios/Caritos` a read-only snapshot (fix the starter first, then re-copy) and its `ios/.gitignore` ignores
  `.swiftpm/`. `Migrator` turns foreign keys off around a whole run (outside any transaction, restored also on failure) and
  runs `PRAGMA foreign_key_check` inside each migration's transaction before the version bump, so SQLite's table rebuild of
  a parent keeps its cascading child rows and a migration that leaves a dangling reference fails with `.failed` and rolls
  back. `URLSessionTransport` throws `APIError.network` for a failed request and lets cancellation through; `isTransient`
  for 408, 429 and `.invalidResponse` is pinned; `FileLogger`'s subsystem defaults to the main bundle id; `ErrorBanner`
  reads its message once in VoiceOver and gives Retry a 44pt target (iOS build only; VoiceOver not tried on a device).

- Frontend in `web/public` (2026-10-29): the public pages and CSS moved from `web/api/internal/web/{pages,static}`
  to `web/public/{pages,static}`; `web/scripts/sync-public.sh` (+ test) copies them into the gitignored
  `web/api/embed/` that `go:embed` reads (one `all:*` in `package embed`, with the React bundle in `embed/spa/`);
  `requireUI` and `TestMain` fail loudly when it is empty, and `web.go` never serves dotfiles from `static/`. The sync runs in `make test-fast|test|build|dev`, `pnpm build`
  (`prebuild`), `deploy.sh` (not in `--check`), the e2e harness, CI and the post-edit hook; `layout.test.sh` forbids tracked
  frontend files under `web/api`; `smoke.sh`, `rename.sh` and the `new-web-app` wrapper use the new paths. Spec and plan in
  `docs/superpowers/`.

- Web layout (2026-10-28): everything that belongs to the web platform moved under `web/`: `Makefile`, `.nvmrc`, `deploy/` (now with
  `.env.example`), `docs/` (deploy, https, backups, testing), `scripts/` (every script and its test, including `rename.sh`,
  `build-id.sh` and `layout.test.sh`) and the binary output `web/dist/`. The repo root keeps README, CLAUDE, AGENTS,
  `.github/`, `.claude/`, `ios/` and `docs/superpowers/`; `web/scripts/layout.test.sh` asserts that exact root and the
  tracked-file sets of `web/scripts`, `web/deploy` and `web/docs`. Playwright stays in `web/test/e2e/`. Server-side paths
  (`~/<name>/...`, `~/.config/systemd/user`) are unchanged. The `new-web-app` wrapper generates `web/scripts/deploy-app.sh`.

- Skills in the repo (2026-10-28): `new-web-app` and `new-ios-app` live in `.claude/skills/` and the wrapper's default starter is the repo it lives in (an environment variable still overrides it). The wrapper leaves `.claude/skills/` out of a new app, validates the slug with `scripts/rename.sh --check`, protects generic prose "app" in the pages while the display name replaces the title, brand link, first h1 and "What is" heading, and its L3 warning (host targets with ios/ or a root CLAUDE.md) is gone (the layout guard has a host mode). `scripts/rename.sh`, `scripts/layout.test.sh` and `scripts/rename.test.sh` ignore `.claude/skills/` like `docs/superpowers/`. `make test-skills` is part of `make test`. 2026-10-29: the wrapper also leaves `web/scripts/rename.test.sh` out of a new app (it checks `rename.sh` against the starter itself and cannot pass in a renamed app) and drops its lines from the app's `web/Makefile` and `layout.test.sh`.
- Follow-ups batch (2026-10-27): `deploy.sh` separates timer enabled / not enabled / could not determine, runs
  its test gate without the caller's `GOOS`/`GOARCH`, skips the Node check for a non-numeric `.nvmrc` and
  compares majors only, and reports a missing `ss` or an ssh failure after the restart as such; the deploy
  fakes now record unit names, working directories and can inject ssh failures. `install-backup-agent.sh`
  waits for `bootout`, retries `bootstrap`, says "nothing installed" and has `--dry-run`; `deploy.test.sh`
  prints `SKIPPED: n`. Migrations: file-name and duplicate-version validation, byte-exact checksum documented,
  `.gitattributes` `*.sql -text`, concurrent legacy upgrade test. Panic log record pinned (stack names the
  function, fields on the right records); `Wrap` documented. Layout guard self-tests prove the `deploy/` check
  fired. Real launchd load is still not verified on a Mac.
- Follow-ups part 2 (2026-10-27): `/api/` is default-deny (public login, logout and me registered explicitly,
  everything else behind `auth.Require`; guard tests and the single `publicRoutes` allowlist); `deploy.sh` runs
  `pnpm install --frozen-lockfile` before the gate and the build (gate's `go test -short` stays without `-race`);
  `scripts/layout.test.sh` has a host mode keyed on the wrapper's marker file (its name is the wrapper's contract, not the project name; starter-only checks skipped, log found in
  `CLAUDE.md` or `web/CLAUDE.md`); money-in-cents convention.
- Panic recovery and request id: `RequestID` and `Recover` middleware (order above); a panicking request
  is now a JSON 500, request-logged with its id, and the server keeps serving. `server.Wrap` exposes the chain
  so tests can put a panicking handler inside it.
- Migration checksums: `schema_migrations.checksum` (sha256 of the file); an edited applied migration stops
  `Migrate` with "add a new migration instead". Databases from before this change get the column added and
  backfilled from the files embedded in the binary at first run, so their earlier history cannot be verified.
- `deploy.sh`: port-owner check (always) and optional `EXPECT_PUBLIC_LISTENER=1` public-listener checks,
  with shell tests using a fake `ss`.
- `deploy.sh`: test gate before the lock, build and upload (`go vet`, `go test -short` in `web/api`, `pnpm test`,
  `pnpm typecheck` in `web/`; `SKIP_TESTS=1` skips the tests only; not run by `--check`), Node major checked against `.nvmrc`
  unless `SKIP_WEB_BUILD=1`, and a preflight on `${SERVICE}-backup.timer` (warning, or refusal with
  `REQUIRE_BACKUP_TIMER=1`; also in `--check`). Shell tests use fake `go`, `pnpm`, `node` and `systemctl`.
- `scripts/install-backup-agent.sh`: launchd agent for the Mac backup pull (daily 03:30, settings in
  `~/.config/app/backup-pull.env` from `scripts/backup-pull.env.example`, `--uninstall`); shell tests use a fake
  `launchctl`. Real launchd load: not yet verified on a Mac.

- Go server: config, SQLite open and embedded migrations, `/healthz`, security middleware,
  trusted-proxy handling, request log with a rotating file logger.
- Auth: sessions, login throttle, `user create` command.
- Notes API with photo upload and storage; OpenAPI contract with generated Go and TypeScript models.
- React + TypeScript frontend (sign-in, notes, photo upload), embedded with `go:embed` under `/app/`,
  plus embedded public pages.
- Backups (`backup`, `verify-backup`), `restore.sh` with a drill mode, `pull-backups.sh`.
- Deploy: `deploy.sh`, `smoke.sh`, systemd user units and timer, NGINX and HTTPS docs.
- Tests: unit, integration (with an import-direction guard and embed checks), Vitest, Playwright e2e,
  shell tests for deploy, generator, hook and rename scripts.
- Agent tooling: this file, `AGENTS.md`, `.claude/` settings, hook and commands, CI workflow,
  `scripts/rename.sh`.
- Backups verified (restore tested): drill passes in the automated tests on 2026-10-27; real server drill: not yet
- Final-review fix pass (2026-10-27): the app no longer sends HSTS (the proxy owns it); `.env.example` is
  the production server template and `deploy.sh` refuses a non-production server `.env`
  (`ALLOW_DEV_DEPLOY=1` overrides); `serve` warns when development mode listens beyond loopback;
  `PUBLIC_ORIGIN` is validated and normalized; umask 077 for every subcommand; labeled backups
  (`--label`, pre-deploy sets kept separately, 5 newest); expired sessions purged at start and hourly;
  stale upload temp files swept at start; 403/413 documented in `openapi.yaml` and 413 is JSON;
  unreadable photo files are logged 500s; middleware order and the proxy-to-throttle seam are pinned by
  tests; CI catches untracked generated files and fails (not skips) the embed check without a build.
- Retro from the skills audit (2026-10-27): `/static/` now serves nested files (fonts) from the embedded
  tree with explicit `font/woff2` and `font/woff` types; added the deferred `etagMatches` list, weak and `*`
  cases, HEAD with `If-None-Match`, and Content-Length without ETag on 404 and 503; `make test` fails on
  files that are not gofmt-clean; the embed rule above. The same rule and fixes went into the
  `new-backend-server` and `new-web-app` skills.
- Endpoint guard rails (2026-10-27): the spec and the registered routes must match, and every
  `operationId` must be claimed by a `// covers:` comment on an integration test. Adding them found two
  untested operations (`getNote` and `updateNote` had no successful-path integration test); added
  `TestNoteGetAndUpdate`.
- Build id in every page footer (2026-10-27): `scripts/build-id.sh` (+ `build-id.test.sh`), `version.BuildID`
  via `-ldflags` in the Makefile, `deploy.sh` and the e2e harness, `build_id` in `/healthz` and `openapi.yaml`,
  footer placeholder substitution in `internal/web` (static pages, 404, 503, the app's `index.html`), React
  `Footer`, Playwright spec, and `smoke.sh`/`deploy.sh` checks (`EXPECTED_BUILD_ID`).
- Layout cleanup (2026-10-27): one `scripts/` for every repo-level script and its `*.test.sh` (`deploy.sh`,
  `smoke.sh`, `restore.sh`, `pull-backups.sh`, `deploy.test.sh` moved from `deploy/`, which now holds only files
  installed on a server); Playwright moved from `web/e2e/` to `web/test/e2e/` (+ `web/test/README.md`);
  `scripts/layout.test.sh` guards both and is part of `make test-scripts` and the CI full job. Pure moves, no
  behavior change; `deploy.sh` still uploads `restore.sh` to `~/app/restore.sh`.
- `ios/` reserved (2026-10-27): the kit is for the author's own apps, so a native iOS app belongs in it. Only
  `ios/README.md` exists for now (git keeps no empty directories); it does not block the `new-ios-app` scaffold,
  which refuses only when `ios/Package.swift` or an Xcode project exists. `scripts/layout.test.sh` keeps `ios/` tracked.
- Binary output and rename (2026-10-27): `make build` writes `dist/<name>` (ignored; the frontend still builds
  into `web/api/embed/spa/` because `go:embed` needs it inside the module); the project was renamed
  from its original working name to `app` with `scripts/rename.sh`, which was then rewritten to read the current names from the
  repository and to replace the name only in project-name contexts (renaming away from the generic word `app`
  must not touch `internal/app`, `web/api/embed`, `/app/` or `APP_ENV`). `smoke.sh` now requires the name as
  a whole word in the home page's `<title>` or first `<h1>`. `docs/superpowers/` is historical and keeps the
  original working name; the author's checkout directory (still named after it) is not renamed.
- Layout guard in a renamed app (2026-10-27): `scripts/layout.test.sh` compared the `deploy/` file list in
  pre-rename `ls` order, so every renamed app failed it. It now compares sorted sets (self-tests prove an extra
  and a missing file still fail), and `scripts/rename.test.sh` runs the guard in its renamed copy.
