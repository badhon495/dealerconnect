# CLAUDE.md — DealerConnect

This file is read automatically by Claude Code. It holds the **standing rules** for this repo.
The **what to build, in what order** lives in `plan.md`. Read both before doing anything.

---

## 1. What this project is

**DealerConnect** is a portfolio Flutter app: a field sales tool for a paint distributor in Bangladesh.
A sales rep visits dealers, checks in with GPS, takes orders (even offline), scans product QR codes,
records payments, and syncs everything to a (mocked) SAP-style ERP when the network returns.

Purpose: demonstrate production-style Flutter work:
ERP-connected dealer/sales/inventory features, REST APIs, auth, payment gateways, QR scanning,
location services, offline data sync, notifications, testing, Git, and store releases.

**Hard deadline:** the app must be demo-ready by **27 Dec 2026**. Scope discipline beats features.
If a task is running long, finish the must-haves in `plan.md` and leave nice-to-haves unchecked.

**Targets:** Android + Web (hosted demo). iOS is out of scope (no macOS available) — keep code
platform-agnostic, but do not spend time on iOS-specific setup.

**Branding:** generic. Do NOT use any real company's name, logo, colors or product names.
Products are invented (e.g. "Weathercoat Exterior Emulsion 4L").

---

## 2. Tech stack (decided — don't swap without asking)

| Concern | Package | Notes |
|---|---|---|
| State management | `flutter_riverpod` | Use `Notifier` / `AsyncNotifier` / `Provider`. **No riverpod_generator** — keep codegen minimal. |
| Routing | `go_router` | Needed for clean web URLs. |
| HTTP | `dio` | Interceptors for auth header, token refresh, logging. |
| Local DB | `drift` + `drift_flutter` | SQLite on Android, WASM on web (see §6 gotchas). |
| QR / barcode | `mobile_scanner` | Also provide a manual SKU entry fallback (web cameras are unreliable). |
| Location | `geolocator` | Wrapped behind our own `LocationService` so it can be mocked. |
| Connectivity | `connectivity_plus` | A *hint* only, never proof of internet (see §5). |
| IDs | `uuid` | Client-generated order IDs = idempotency keys. |
| Local notifications | `flutter_local_notifications` | Android only; no-op on web. |
| Charts | `fl_chart` | Sales summary screen only. |
| Secure storage | `flutter_secure_storage` | Auth token on Android; fall back to in-memory on web. |
| Testing | `flutter_test`, `mocktail` | |
| Lints | `flutter_lints` | Plus rules in `analysis_options.yaml`. |

Add packages with `flutter pub add <name>` so the latest stable version is used.
**Do not add any other dependency without stating why in your reply and in the commit message.**

Models: plain immutable Dart classes (`final` fields, `const` constructors, `copyWith` where needed),
`sealed` classes for results/states. No freezed. JSON mapping is hand-written in DTO mappers
(this is deliberate — mapping SAP field names to domain names should be explicit and readable).

---

## 3. Architecture

Feature-first folders, three layers per feature. **No use-case classes** — repositories are called
directly from controllers. Keep it simple enough for one person to maintain.

```
lib/
  main.dart
  app/                    # App widget, router, theme, env config
  core/
    db/                   # drift database, tables, DAOs
    network/              # dio client, interceptors, ApiException
    erp/                  # ErpApi interface, FakeErpApi, OData envelope helpers, seed data
    sync/                 # SyncEngine, outbox, backoff, sync status provider
    location/             # LocationService interface + geolocator impl + mock impl
    payments/             # PaymentGateway interface + MockPaymentGateway
    notifications/        # NotificationService interface + impls
    debug/                # DebugSettings (network on/off, failure rate, mock location)
    utils/                # haversine, money formatting (BDT), date helpers
  features/
    auth/      data/ domain/ presentation/
    dealers/   data/ domain/ presentation/
    products/  data/ domain/ presentation/
    orders/    data/ domain/ presentation/
    visits/    data/ domain/ presentation/
    payments/  data/ domain/ presentation/
    reports/   data/ domain/ presentation/
test/                     # mirrors lib/
```

- `domain/` — models + repository **interfaces** (abstract classes). No Flutter imports.
- `data/` — DTOs (SAP-shaped), mappers, repository implementations (local DB + ErpApi).
- `presentation/` — screens, widgets, Riverpod controllers.

**Repository rule:** UI reads from the **local database** (drift streams). The network only
writes into the DB (pull) or drains the outbox (push). Screens never call `ErpApi` directly.

**Swappability rule:** every external dependency (ERP, location, payments, notifications, clock)
sits behind an interface provided by Riverpod, so tests and the debug panel can override it.

---

## 4. Mock ERP contract (SAP OData style)

There is no real backend. `FakeErpApi` implements `ErpApi`, runs in-process, and returns
**raw JSON maps shaped like SAP Gateway OData v2** so the DTO parsing is realistic:

```json
{ "d": { "results": [ { "KUNNR": "0000100023", "NAME1": "Rahman Paint House", ... } ] } }
```

Field names used (real SAP names — keep them in DTOs only; domain models use readable names):

| SAP field | Meaning | Domain field |
|---|---|---|
| `KUNNR` | Customer (dealer) number | `dealerId` |
| `NAME1` | Name | `name` |
| `ORT01` | City / area | `area` |
| `KLIMK` | Credit limit | `creditLimit` |
| `SKFOR` | Open receivables | `outstanding` |
| `MATNR` | Material number | `sku` |
| `MAKTX` | Material description | `name` |
| `MEINS` | Base unit of measure | `unit` |
| `VBELN` | Sales document (order) number | `erpOrderNumber` |

Behaviour `FakeErpApi` must simulate (all controlled by `DebugSettings`):
- Latency (default 300–1200 ms random).
- Offline mode → throws a network `DioException`-equivalent `ApiException.network`.
- Random failure rate (default 0%) → `ApiException.server`.
- **"Timeout after commit"** mode → saves the order, then throws a timeout. This exists to prove idempotency.
- Idempotency: keeps a map `clientOrderId → VBELN`. A repeated POST with the same key returns the
  **same** `VBELN` with HTTP-200 semantics, never a second order.
- Business rejection: if `outstanding + orderTotal > creditLimit` → `ApiException.business(code: 'CREDIT_LIMIT', message: ...)`.
- State persists for the session only (in memory). Seed data in `core/erp/seed/`.

Write the real-SAP notes (Gateway auth, `X-CSRF-Token` fetch before POST, `$top`/`$skip`/`$filter`)
as comments on the `ErpApi` interface and in the README — **do not** implement a real SAP client.

---

## 5. Offline sync — the most important code in the repo

Treat this as production code. It is the main thing reviewers will judge.

**Outbox table** (`outbox_entries`): `id` (uuid), `entityType` (`order` | `visit` | `payment`),
`entityId`, `payloadJson`, `status` (`pending` | `syncing` | `synced` | `retryableFailure` | `rejected`),
`attempts`, `lastError`, `nextAttemptAt`, `createdAt`, `updatedAt`.

**Rules**
1. Creating an order writes the order row **and** its outbox entry in **one drift transaction**.
2. `clientOrderId` (uuid v4) is generated on the device at creation and sent as the idempotency key. Never regenerate it on retry.
3. `SyncEngine.syncNow()` is **single-flight**: if a sync is running, later calls await the same future.
4. Entries are pushed oldest-first. On app restart, any entry stuck in `syncing` is reset to `pending`.
5. Error classification:
   - network / timeout / 5xx → `retryableFailure`, exponential backoff with jitter (base 5 s, cap 5 min), `attempts++`.
   - business rejection (e.g. credit limit) → `rejected` with the reason; **never retried automatically**; shown to the user with an "Edit & resubmit" action.
   - success → `synced`, store `erpOrderNumber` (VBELN) on the order.
6. Triggers: app start, app resume, connectivity regained, manual pull-to-refresh / "Sync now" button, and a periodic timer (60 s) while the app is foregrounded. Connectivity events are hints — always just attempt and classify the result.
7. Pull (dealers, products, balances) happens after push, so balances reflect just-synced orders.
8. UI always shows sync state: a badge with pending count, per-order status chip, and a last-synced timestamp.

All sync behaviour must be unit-tested (see `plan.md` Phase 3 test list). Inject a `Clock` so backoff is testable without real waiting.

---

## 6. Known gotchas

- **drift on web** needs `sqlite3.wasm` and `drift_worker.js` in `web/`. Use `drift_flutter`'s `driftDatabase(...)` with web options pointing to those files. Get the matching versions from the drift docs/releases for the installed drift version. Verify `flutter run -d chrome` works **in Phase 1**, not at the end.
- **GitHub Pages** serves from a sub-path → build with `--base-href /<repo-name>/`. go_router must use the default hash or path strategy consistently; prefer hash URLs (default) to avoid 404s on refresh.
- **Location on web demo:** reviewers are not in Dhaka. The debug panel must let a user set a mock location (e.g. "Teleport to dealer") so the geofenced check-in can be demonstrated anywhere.
- **Camera on web:** may be denied or absent. Always offer manual SKU entry.
- `flutter_local_notifications` and `flutter_secure_storage` need web-safe fallbacks (no-op / in-memory) selected via `kIsWeb`.
- Money: store as **integer paisa** (`int`), never `double`. Format as `৳1,234.50`.

---

## 7. Commands

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # after changing drift tables
flutter analyze
flutter test
flutter test --coverage
flutter run -d chrome
flutter run -d <android-device-id>
flutter build web --release --base-href /dealerconnect/
flutter build apk --release
```

---

## 8. Working rules for Claude Code

1. Work **phase by phase** from `plan.md`. At the start of a session, read `plan.md`, find the first unchecked task, and say which one you're starting.
2. When a task is done: `flutter analyze` must be clean and `flutter test` must pass. Then tick its checkbox in `plan.md`.
3. Commit after each completed task with Conventional Commits (`feat(sync): ...`, `test(orders): ...`, `chore: ...`). Small commits.
4. Ask before: changing the architecture or stack, adding a dependency not listed in §2, deleting tests, or expanding scope beyond `plan.md`.
5. Never commit secrets, keystores, `google-services.json`, or `.env` files. Add them to `.gitignore`.
6. Prefer clear, boring code over clever code. Public classes and non-obvious methods get a one-line doc comment explaining **why**, not what.
7. No `print` — use a small `log()` wrapper in `core/utils/logger.dart`.
8. Every screen handles loading, empty, error and offline states.
9. If something in `plan.md` turns out to be wrong or too big, stop and say so with a proposed alternative instead of silently changing it.
10. Keep `README.md` current: when a feature lands, update its section.
11. Steps marked **[HUMAN]** in `plan.md` need the developer (accounts, keys, publishing). Prepare everything around them, then stop and tell the developer exactly what to do.
