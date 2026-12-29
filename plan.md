# plan.md — DealerConnect build plan

Standing rules, stack and architecture are in `CLAUDE.md`. This file is the ordered task list.
Tick `[x]` when a task is done (analyze clean + tests green). Don't skip ahead.

**Timeline:** 21 Dec → 27 Dec 2026 build. 28 Dec: application sent (deadline 31 Dec).
**Priority labels:** `MUST` = needed for the demo. `NICE` = only if the MUSTs in that phase are done and on schedule.

---

## Definition of done (whole project)

A reviewer can, in under 3 minutes, using the hosted web demo:
1. Log in with demo credentials shown on the login screen.
2. Open a dealer, "teleport" to it via the debug panel, and check in (and see a check-in rejected when too far away).
3. Build an order by scanning or typing SKUs.
4. Turn the network **off** in the debug panel, place an order, see it queued as *Pending*.
5. Turn the network **on**, see it sync and get an ERP order number (VBELN).
6. Trigger a credit-limit rejection and see the reason plus "Edit & resubmit".
7. Turn on "timeout after commit", place an order, and see that retries **don't** create a duplicate.

Plus: Android APK in GitHub Releases, a README that explains the sync design, and a 2-minute demo video.

---

## Phase 0 — Project setup (Day 1, 21 Dec) — MUST

- [x] 0.1 `flutter create --org com.example --platforms android,web dealerconnect`; confirm it runs on Chrome and Android. (Project created in repo root as `dealerconnect`; not run-verified this session per task constraints.)
- [x] 0.2 Add the packages listed in CLAUDE.md §2 via `flutter pub add`. Add `build_runner`, `drift_dev`, `mocktail` as dev deps.
- [x] 0.3 `analysis_options.yaml`: `flutter_lints` plus `prefer_const_constructors`, `prefer_final_locals`, `always_declare_return_types`, `avoid_print`, `require_trailing_commas`.
- [x] 0.4 Create the folder structure from CLAUDE.md §3 (empty files only where needed).
- [x] 0.5 `app/`: `App` widget with `ProviderScope`, Material 3 theme (one neutral seed color), go_router with placeholder routes: `/login`, `/dealers`, `/dealers/:id`, `/orders`, `/orders/new`, `/orders/:id`, `/reports`, `/debug`.
- [x] 0.6 `core/utils/logger.dart`, `core/utils/money.dart` (paisa ↔ `৳` formatting) with tests.
- [x] 0.7 `.gitignore` covers keystores, `google-services.json`, `.env`, coverage. Initial commit.
- [ ] 0.8 **[HUMAN]** Create a public GitHub repo `dealerconnect` and push.

## Phase 1 — Data foundation (Day 1–2, 21–22 Dec) — MUST

- [x] 1.1 drift tables: `dealers`, `products`, `orders`, `order_lines`, `visits`, `payments`, `outbox_entries`, `sync_meta` (last pulled at). Money columns are `int` paisa.
- [x] 1.2 DAOs with **stream** queries for lists/details used by the UI.
- [x] 1.3 Web setup for drift (`sqlite3.wasm`, `drift_worker.js` in `web/`). **Verify persistence on Chrome now** — reload the page and confirm data is still there. (Verified 20 Dec: headless Chrome, 3 launches on one profile, row count 1 → 2 → 3.)
- [x] 1.4 Seed data in `core/erp/seed/`: ~15 dealers across Dhaka areas (Uttara, Mirpur, Dhanmondi, Gulshan, Mohammadpur, Badda, Jatrabari, Savar, Gazipur…) with plausible lat/lng, credit limits and outstanding balances. Make at least 2 dealers close to their credit limit for the rejection demo. ~20 invented paint products with SKU, description, unit (L / KG / PC), price, and a QR payload equal to the SKU.
- [x] 1.5 `core/erp/odata.dart`: helpers to wrap/unwrap `{"d": {"results": [...]}}` and `{"d": {...}}`.
- [x] 1.6 `ErpApi` interface: `fetchDealers()`, `fetchProducts()`, `submitOrder(dto, idempotencyKey)`, `submitVisit(...)`, `submitPayment(...)`, `login(...)`, `refreshToken(...)`. Doc comments describe how each would map to a real SAP Gateway service.
- [x] 1.7 `DebugSettings` (Riverpod `Notifier`): `networkOnline`, `failureRate`, `latencyRange`, `timeoutAfterCommit`, `mockLocation`. Persist to shared prefs or the DB.
- [x] 1.8 `FakeErpApi` implementing everything in CLAUDE.md §4 (latency, offline, random failures, timeout-after-commit, idempotency map, credit-limit rejection).
- [x] 1.9 DTOs + mappers (SAP field names → domain). Unit tests for each mapper, including missing/odd fields.
- [x] 1.10 Tests for `FakeErpApi`: idempotent resubmit returns same VBELN; credit-limit rejection; offline throws network error.

## Phase 2 — Auth, dealers, products (Day 2–3, 22–23 Dec) — MUST

- [x] 2.1 Auth: login screen (demo credentials printed on screen), `AuthRepository`, token stored via secure storage (in-memory on web). go_router redirect when logged out.
- [x] 2.2 dio client + `AuthInterceptor` with refresh-on-401 flow (exercised against the fake; document that it's for the real API). Unit test the interceptor's single refresh for concurrent 401s.
- [x] 2.3 Dealer list: search by name/area, shows outstanding vs credit limit bar, pull-to-refresh triggers sync.
- [x] 2.4 Dealer detail: info, credit usage, recent orders from local DB, buttons "Check in" and "New order".
- [x] 2.5 Product catalogue (picker used by the order screen), searchable.
- [x] 2.6 Loading / empty / error / offline states on all three screens. Widget test for dealer list (renders seeded data, search filters).

## Phase 3 — Orders + offline sync engine (Day 3–4, 23–24 Dec) — MUST (core of the project)

- [x] 3.1 New order screen: dealer pre-selected, add lines via product picker or scan (Phase 4) or manual SKU, edit quantities, live total, credit-limit **warning** (client-side, soft) before submit.
- [x] 3.2 Submitting an order: one drift transaction writes `orders`, `order_lines` and an `outbox_entries` row; `clientOrderId` = uuid v4.
- [x] 3.3 `SyncEngine` per CLAUDE.md §5: single-flight, oldest-first, error classification, backoff with jitter via injected `Clock`, reset stuck `syncing` on startup, push-then-pull.
- [x] 3.4 Sync triggers: app start, resume (`AppLifecycleListener`), connectivity regained, manual, 60 s foreground timer.
- [x] 3.5 Order list with status chips: Pending / Syncing / Synced (VBELN) / Retrying (next attempt time) / Rejected (reason).
- [x] 3.6 Rejected order → "Edit & resubmit" creates a new outbox entry for the edited order (new `clientOrderId`, old one stays rejected for audit).
- [x] 3.7 Global sync badge in the app bar (pending count, tap → "Sync now"), last-synced timestamp.
- [x] 3.8 **SyncEngine tests (all required):**
  - [x] order created offline stays `pending`; syncs to `synced` with VBELN once online
  - [x] timeout-after-commit → retry → **exactly one** order exists in the fake ERP, same VBELN
  - [x] credit-limit rejection → `rejected`, not retried on next sync
  - [x] network failure → `retryableFailure`, `attempts` incremented, `nextAttemptAt` follows backoff (fake clock)
  - [x] two concurrent `syncNow()` calls → one actual run
  - [x] entry stuck in `syncing` at startup → reset to `pending`
  - [x] entries pushed in creation order
  - [x] order + outbox write is atomic (simulate failure mid-transaction → neither row exists)

## Phase 4 — Field features (Day 5, 25 Dec) — MUST

- [x] 4.1 `LocationService` interface; `GeolocatorLocationService` (permission handling incl. denied-forever → open settings); `MockLocationService` driven by `DebugSettings.mockLocation`.
- [x] 4.2 Check-in: haversine distance to dealer; allowed within 200 m (configurable constant); stores a `visit` with coords, accuracy, timestamp; goes through the outbox like orders. Clear message when too far ("You are 3.4 km from this dealer").
- [x] 4.3 Unit tests: haversine against known distances; check-in accept/reject at boundary.
- [x] 4.4 QR scan screen with `mobile_scanner`: scan → look up SKU → add line (or "Unknown product" message). Manual SKU entry fallback always visible. Handle camera permission denied.
- [x] 4.5 Debug panel (`/debug`, reachable from a drawer item labelled "Demo controls"): network toggle, failure rate slider, timeout-after-commit switch, "Teleport to dealer…" picker, "Reset demo data" button.
- [x] 4.6 Printable QR sheet: a screen (or generated asset in `docs/`) showing QR codes for 5 SKUs so reviewers can test scanning on a phone. (Done as `docs/qr-sheet.png`, generated by `tool/gen_qr_sheet.py` — no app dependency.)

## Phase 5 — Payments, notifications, reports (Day 5–6, 25–26 Dec) — NICE

- [x] 5.1 `PaymentGateway` interface (`startPayment`, `confirm`, result as sealed class: success / cancelled / failed). `MockPaymentGateway` with a fake "mobile wallet" confirm sheet. Payment record goes through the outbox and reduces dealer outstanding on sync.
- [x] 5.2 README note on how a real bKash/Nagad tokenized checkout would plug in (create → redirect/webview → callback → execute → server-side verify). **No real gateway calls, no credentials.**
- [x] 5.3 `NotificationService`: local notification on Android when queued orders sync or get rejected; no-op on web (in-app snackbar instead).
- [x] 5.4 Reports screen: this week's order value by day (bar chart, `fl_chart`), top 5 dealers by value, pending vs synced counts — all from the local DB.
- [x] 5.6 Stock levels (added 29 Dec 2026 at the developer's request): `LABST` in the ERP seed and pull, `products.stock` column with a v1→v2 migration, shown in the product picker and on order lines with a soft backorder warning.
- [ ] 5.5 **[HUMAN, optional]** Firebase Cloud Messaging: only if time remains. Requires the developer to create a Firebase project and run `flutterfire configure`. Skip without guilt.

## Phase 6 — Polish & quality (Day 6, 26 Dec) — MUST

- [x] 6.1 Walk through the Definition of Done script above on Chrome and Android; fix anything that breaks.
- [x] 6.2 Responsive layout: on web/tablet width ≥ 900 px, dealer list + detail side by side.
- [x] 6.3 `flutter test --coverage`; aim for high coverage on `core/sync`, `core/erp`, mappers and utils (don't chase UI coverage).
- [x] 6.4 Remove dead code, TODOs that won't be done → move to README "Future work".
- [x] 6.5 App icon + name "DealerConnect" (generic icon, no real brands).

## Phase 7 — Release & docs (Day 7, 27 Dec) — MUST

- [x] 7.1 GitHub Actions workflow: on push to `main` → `flutter analyze`, `flutter test`, build web, deploy to GitHub Pages. Separate job builds a release APK as an artifact.
- [ ] 7.2 **[HUMAN]** Enable GitHub Pages (source: GitHub Actions). Confirm the demo URL loads and refresh on a deep link works.
- [ ] 7.3 Android release signing: config reads keystore from env/`key.properties` (gitignored). **[HUMAN]** generate the keystore locally; attach the signed APK to a GitHub Release `v1.0.0`.
- [x] 7.4 README.md:
  - one-paragraph pitch + demo link + APK link + video link at the top
  - screenshots / GIF (sync flow)
  - "3-minute reviewer tour" (the Definition of Done script)
  - architecture diagram (Mermaid) and folder overview
  - **Offline sync design** section: outbox, idempotency keys, error classification, backoff, why reads come from the local DB
  - **Going to production with SAP** section: Gateway OData services, CSRF token handling, auth, pagination, what would change in `ErpApi`
  - payments note (5.2), testing approach, known limitations (no iOS build, fake ERP, etc.), future work
- [ ] 7.5 **[HUMAN]** Record a 2-minute screen video of the reviewer tour; link it in the README.
- [ ] 7.6 Final pass: fresh clone → `flutter pub get` → `build_runner` → `flutter test` passes; README instructions are accurate.

---

## Out of scope (don't build)

- Real SAP / Oracle / bKash / Nagad integration or credentials
- iOS build and App Store setup
- A separate backend server
- Multi-user roles, admin panel, i18n (English only; note Bangla as future work)

## Session log

Claude Code: append one line per session — date, tasks completed, anything blocked.

- 20 Dec 2026: Phase 0 tasks 0.1–0.4 ticked (0.1 project already in root; 0.2 packages, 0.3 lints, 0.4 folders). Analyze clean, tests pass. Kept `material_ui` from generated template because Flutter 3.50 analyzer deprecates `package:flutter/material.dart` in this environment.
- 20 Dec 2026: Phase 0 tasks 0.5–0.7 ticked (App shell with Provider<GoRouter> + placeholder routes; core/utils logger + paisa money utils with tests; .gitignore keystores/env/coverage entries). Initial commit left to the reviewer.
- 20 Dec 2026: Phase 1 tasks 1.1–1.2 ticked (build.yaml with drift text DateTimes for sub-second ordering; 7 DAOs registered in AppDatabase; DAO tests for dealer search, outbox due ordering and stuck-syncing reset). Analyze clean, tests pass.
- 20 Dec 2026: Phase 1 task 1.3 file setup only — `web/sqlite3.wasm` (758,836 B, wasm magic verified) from the `sqlite3-3.9.3` release and `web/drift_worker.js` (359,033 B) from the `drift-2.36.0` release; README documents the versions/URLs. `flutter build web` succeeds and both assets land in `build/web/`. Reviewer verified persistence in headless Chrome (rows 1 → 2 → 3 across launches). Analyze clean, tests pass.
- 20 Dec 2026: Phase 1 tasks 1.4–1.6 ticked (15 SAP-shaped dealers with 3 near credit limit and 20 invented products in `core/erp/seed/`; OData wrap/unwrap + SAP amount parse/format helpers with malformed-input tests; `ErpApi` interface with SAP Gateway mapping docs and sealed `ApiException` hierarchy). No commits per reviewer instruction. Analyze clean, 28 tests pass.
- 20 Dec 2026: Phase 1 tasks 1.7, 1.8, 1.10 ticked (`core/utils/clock.dart`; `DebugSettings` + `DebugSettingsNotifier` persisted as JSON in `sync_meta` via generic DAO read/write, with a guard so an in-flight restore never clobbers a user change; `FakeErpApi` with latency/offline/5xx/timeout-after-commit/idempotency/credit-limit and a `reset()`; tests for the fake + settings model/notifier persistence). No commits per reviewer instruction. Analyze clean, 53 tests pass.
- 20 Dec 2026: Phase 1 task 1.9 ticked (plain immutable domain models for dealer/product/order with no Flutter/drift imports; SAP DTOs with shared `core/erp/sap_fields.dart` helpers for required/optional text, amounts and coordinates; `toDomain`/`toCompanion`/row mappers and order payload/`VBELN` response mapping; tests cover every seed record, missing/blank optional fields, numeric amounts and a `FakeErpApi` round trip). No commits per reviewer instruction. Analyze clean, 93 tests pass.
- 20 Dec 2026: Phase 2 tasks 2.1, 2.2 ticked (`AuthSession`/`AuthRepository` + impl over `ErpApi` token envelopes and `Clock`; `TokenStorage` with secure native / in-memory web; `AuthController` restoring in `build`; `LoginScreen` with demo credentials + fill button, loading and error/offline messages; router created once with a `ref.listen` ChangeNotifier bridge redirecting `/login` ↔ `/dealers`, initial `/dealers`; Dio provider with placeholder base URL + debug `LogInterceptor`; `AuthInterceptor` with single shared refresh on concurrent 401s and one marked replay; tests for interceptor via fake `HttpClientAdapter`, repository/token storage, login screen widget, and router redirect/login flow). No commits per reviewer instruction. Analyze clean, 111 tests pass.
- 20 Dec 2026: Phase 2 tasks 2.3–2.6 ticked (dealer/product/order-read repositories over drift + `pullFromErp` skipping malformed records with `log()`; `refreshAllProvider` pulling dealers + products with a Phase 3 note; `AppDrawer` with Dealers/Orders/Reports/Demo controls/Log out on main screens; `DealerListScreen` with stream search, credit bar (>90% error colour), pull-to-refresh and auto-pull when empty; `DealerDetailScreen` with credit card, recent orders, Check in placeholder and New order link; `ProductPicker`/`showProductPicker`; shared loading/empty/error+Retry views and offline SnackBar; `formatShortDate` util; widget test for dealer list + dealer repository unit test; updated `widget_test.dart` to use an in-memory DB and dispose the tree so drift's stream-cancel timer fires). No commits per reviewer instruction. Analyze clean, 119 tests pass.
- 20 Dec 2026: Phase 3 tasks 3.1–3.2 ticked (`OrderRepository` gained `placeOrder`, `watchAllOrders`, `watchOrder`; `OrderRepositoryImpl` generates `clientOrderId` once via injectable uuid generator, validates lines, and writes order + lines + pending outbox entry with `orderToSapDto` payload in one drift transaction with injectable `Clock`; `OrdersDao.insertOrder`/`insertLines`; repository tests cover row/payload shape, FakeErpApi acceptance, rollback when the outbox insert collides, and ArgumentError validation. `NewOrderController`/`NewOrderState` cart notifier with unit tests; `NewOrderScreen` at `/orders/new?dealerId=..` with dealer card or dropdown, picker/SKU/Scan placeholder, quantity stepper, live total, soft credit warning and submit → SnackBar + `/orders/<id>`, plus widget tests; router wired). No commits per reviewer instruction. Analyze clean, 135 tests pass.
- 20 Dec 2026: Phase 3 tasks 3.3 and 3.8 ticked (`core/sync/backoff.dart` half-jitter exponential backoff with 5 s base/5 min cap and tests; `core/sync/sync_engine.dart` single-flight `SyncEngine` with oldest-first push, per-entity failure classification, outbox+domain-row status updates in small transactions, retry backoff via injected `Clock`, `recoverOnStartup`, push-then-pull with `last_synced_at`, `syncEngineProvider` wired to `refreshAllProvider`, and `pendingCountProvider`/`lastSyncedAtProvider`; dealer list pull-to-refresh now calls `syncEngine.syncNow()`; `test/core/sync/sync_engine_test.dart` covers the full Phase 3.8 list including timeout-after-commit idempotency, credit rejection, fake-clock backoff, concurrent calls, stuck-syncing recovery, creation order, atomic order+outbox rollback and push-then-pull dealer balance reflection; README sync section added). No commits per reviewer instruction. Analyze clean, 151 tests pass.
- 20 Dec 2026: Phase 3 tasks 3.4–3.7 ticked (`SyncLifecycle` in `core/sync/sync_triggers.dart` wrapped around the router child in `App`: startup recover + sync, resume sync, 60 s resumed-only timer, none→connected connectivity hint, injectable deps, errors logged; `SyncEngine.isSyncing` stream + `isSyncingProvider`; `SyncStatusAction` with pending `Badge`, last-sync tooltip, SnackBar summary and spinner on the dealer/order screens; order list `/orders` and detail `/orders/:id` from a joined orders+dealer+outbox summary stream; rejected orders preload `/orders/new?...&from=` and resubmit with a new id/outbox entry while the original stays rejected; widget tests for the lifecycle triggers, status chips and badge, plus repository resubmit/summary tests). No commits per reviewer instruction. Analyze clean, 163 tests pass.
- 20 Dec 2026: Phase 4 tasks 4.1–4.3 ticked (sealed `LocationResult` + `LocationService`; `GeolocatorLocationService` with service/permission handling, high accuracy and a 15 s time limit; `MockLocationService` reading `DebugSettings.mockLocation`; `locationServiceProvider` swaps to the mock while one is set; `core/utils/geo.dart` haversine + `formatDistance`; visits domain `Visit`/`VisitStatus`, sealed `CheckInResult` and the repository interface; `VisitRepositoryImpl` measures distance, rejects outside 200 m and writes visit + pending outbox entry in one transaction with the SAP visit payload; dealer detail check-in button with loading state, result SnackBars (too far, permission, open settings) and last-visit line; sync kicked after an accepted check-in; tests for haversine/formatDistance, 199 m accept, 201 m reject, atomic rollback, denied permission and a visit pushed to synced by the SyncEngine). No commits per reviewer instruction. Analyze clean, 177 tests pass.
- 20 Dec 2026: Phase 4 tasks 4.4–4.5 ticked (`ScanScreen` with `mobile_scanner` 7.x no-duplicates detection, single-pop guard, camera-unavailable message and an always-visible manual SKU row; New order's Scan button resolves the value via `findBySku` or shows "Unknown product <value>"; Android CAMERA + fine/coarse location permissions; `/debug` `DebugScreen` with network toggle, failure-rate slider, timeout-after-commit, dealer teleport / 3 km north / real GPS, Sync now summary and confirmed Reset demo data backed by `AppDatabase.resetDemoData` + `FakeErpApi.reset()`; reset test added). 4.6 left unticked: no QR-rendering package (`qr`/`barcode`) exists in pubspec.lock, so it needs either the `qr_flutter` dependency (approval required) or pre-generated PNGs in `docs/`. No commits per reviewer instruction. Analyze clean, 179 tests pass.
- 20 Dec 2026 (reviewer): 4.6 done as a generated asset `docs/qr-sheet.png` via `tool/gen_qr_sheet.py` (Python qrcode, dev-time only), avoiding a new app dependency. Browser walkthrough verified check-in teleport/too-far, offline→online sync, and timeout-after-commit (one order, outstanding +৳1,580 once).
- 20 Dec 2026: Phase 5 tasks 5.1–5.2 ticked (`core/payments/payment_gateway.dart` with sealed `PaymentResult`, `PaymentGateway` and the generic `MockPaymentGateway` wallet sheet; payments domain `Payment`/`PaymentStatus` + repository; `PaymentRepositoryImpl` writes payment + outbox payload in one transaction; dealer detail "Collect payment" with Taka amount dialog → gateway → record → sync, plus recent payments list; README Payments section explaining a real tokenized checkout behind the interface). Tests: repository payload accepted by `FakeErpApi`, rollback, SyncEngine payment sync with pulled outstanding drop, wallet sheet success/`0000` failure/validation. No commits per reviewer instruction. Analyze clean, 187 tests pass.
- 20 Dec 2026: Phase 5 tasks 5.3–5.4 ticked (`core/notifications/notification_service.dart` with `NotificationService`, Android `LocalNotificationService` (channel `sync`/`Sync updates`, Android 13+ permission) and web/desktop `NoopNotificationService`; `SyncLifecycle` now notifies only after automatic syncs that pushed or rejected work, with a web SnackBar through `appScaffoldMessengerKey`; POST_NOTIFICATIONS in the Android manifest; reports domain models + `ReportsRepositoryImpl` aggregating the local order stream into a Mon–Sun week (rejected excluded), top-5 dealers and pending/synced/rejected counts; `/reports` screen with fl_chart bars, tooltips and count tiles). Tests: lifecycle notification fake, report week boundaries, top-5 ordering and empty week with an in-memory DB. 5.5 left unticked (optional HUMAN FCM work). No commits per reviewer instruction. Analyze clean, 192 tests pass.
- 21 Dec 2026: Phase 6 tasks 6.2 and 6.4 ticked (dealer list becomes a 380 px + detail split at ≥900 px, selection via `context.go('/dealers/:id')`, `DealerDetailRoute` keeps the narrow push behaviour and `DealerDetailBody` embeds without its own Scaffold; `/dealers/:id` renders the split on wide screens and "Select a dealer" fills the empty pane; widget tests at 1200×800 and 400×800; removed the unused `PlaceholderScreen` and stale `.gitkeep` files, cleaned README phase references and added a "Future work" section). No commits per reviewer instruction. `dart analyze --fatal-infos` clean, 194 tests pass.
- 21 Dec 2026 (reviewer): 6.5 generic paint-drop icon via `tool/gen_icons.py` (Pillow, dev-time) for Android mipmaps and web icons/favicon; app name "DealerConnect" on Android, web manifest and title. Wide split view verified at 1280×800 in headless Chrome.
- 21 Dec 2026 (reviewer): 6.3 coverage (non-generated lines): core/sync 92.7%, core/erp 91.4%, mappers/DTOs 100%, core/utils 98.1%, overall 67%. Added sync classification tests (unauthorized stops the run, reply without VBELN retried, visit/payment retry and reject states) and MockLocationService tests. 199 tests.
- 21 Dec 2026: Phase 7 task 7.4 ticked (README rewritten in reviewer order: pitch + placeholder links, screenshot placeholders, 3-minute tour mapped to the app's controls, Mermaid architecture + folder overview + stack, offline sync design with outbox/classification/backoff, SAP production notes, payments, testing, running locally, known limitations, future work). Docs only: no code changed; `flutter analyze` clean; `flutter test` not run because a build was running (per reviewer instruction).
- 21 Dec 2026: Phase 7 task 7.1 ticked (`.github/workflows/ci.yml`: `test` job regenerates drift code and fails on a stale `lib/` diff, then analyze + `flutter test --coverage` with the lcov artifact; `web` job builds with the repo-name base href, deploys to Pages on `main` via a `deploy` job with the `pages` concurrency group and `github-pages` environment; `apk` job builds a release APK on Temurin 21 and uploads it as `dealerconnect-apk`, with a note that 7.3 adds signing. README CI note added). No commits per reviewer instruction. Analyze clean, 199 tests pass.
- 21 Dec 2026 (reviewer): 6.1 Android half on a physical phone (Android 15, release APK): login, dealer pull, check-in (real GPS off shows "Location services are off"; teleport gives 0 m, synced), real camera QR scan of `docs/qr-sheet.png` (DC-PRI-004), offline order queued and kept across a force-stop with the session restored, online sync gives a VBELN, credit rejection + Edit & resubmit, background resume sync posts the "Sync finished · 1 rejected" notification, timeout-after-commit gives one VBELN and one charge, wallet payment syncs and lowers outstanding. Fixed: after submitting an order, Android back closed the app (flat routes + `context.go`); now `pushReplacement`, with a regression test. Also 7.3 signing config committed earlier (keystore itself is [HUMAN]).
- 29 Dec 2026: 5.6 stock levels added end to end (fake ERP deducts on commit, once per idempotency key; drift schema v2 with migration test; picker and order-line UI). Not yet checked on a device.
