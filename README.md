# DealerConnect

DealerConnect is an offline-first field sales app for a paint distributor in Bangladesh: a sales rep visits dealers, checks in with GPS, takes orders even with no network, scans product QR codes, records payments and syncs everything to a SAP-style ERP when the connection returns. It is a portfolio project built to show Flutter, Riverpod, drift, go_router and offline-sync design; all companies, dealers and products are invented, and there is no real backend.

**[Open the live demo](https://badhon495.github.io/dealerconnect/)** · **[Download the Android APK](https://github.com/badhon495/dealerconnect/releases/download/V0.1/app-release.apk)** (V0.1 pre-release, 77 MB) · [All releases](https://github.com/badhon495/dealerconnect/releases)

## Screenshots

<img src="web/icons/Icon-512.png" alt="DealerConnect app icon" width="64">

| Login | Dealers | Rejected order | Offline queue |
|---|---|---|---|
| <img src="docs/screenshots/login.png" width="200"> | <img src="docs/screenshots/dealers.png" width="200"> | <img src="docs/screenshots/order-rejected.png" width="200"> | <img src="docs/screenshots/sync-offline.png" width="200"> |

| Demo controls | Reports |
|---|---|
| <img src="docs/screenshots/demo-controls.png" width="200"> | <img src="docs/screenshots/reports.png" width="200"> |

Wide layout (900 px and wider):

<img src="docs/screenshots/wide.png" width="640">

## 3-minute reviewer tour

The main flow in seven steps. Do the whole tour in **one browser tab**: the fake ERP keeps its state in page memory, so a reload starts it fresh.

1. **Log in.** On the login screen tap **Use demo credentials** (it fills `rep@demo.com` / `demo1234`) and tap **Sign in**.
2. **Teleport to a dealer and check in.** Open the drawer → **Demo controls** → **Teleport to dealer…** → **Banani Decor House**. Go to **Dealers** → **Banani Decor House** and tap **Check in**: "Checked in (0 m from dealer)". Back in Demo controls tap **Teleport 3 km away from…** → **Banani Decor House**, return to the dealer and tap **Check in** again: "You are 3.0 km from this dealer — move within 200 m to check in".
3. **Go offline.** In Demo controls turn **ERP reachable** off.
4. **Build and place an order offline.** Open **Mirpur Paint Palace** → **New order**, type `DC-EXT-004` into **Enter SKU** and tap **Add** (or use **Add product** / **Scan**), then **Submit order**. The order is saved on the device and shows a **Retrying** chip with its next attempt time; the sync icon in the app bar shows a pending badge.
5. **Come back online.** In Demo controls turn **ERP reachable** on, open **Orders** and tap the sync icon: the order becomes **Synced** with a **VBELN**.
6. **Trigger a credit-limit rejection.** Open **Rahman Paint House** (about ৳12,500 of credit left) → **New order** → add `DC-EXT-020` and tap **+** once (2 × ৳7,200; the screen already warns) → **Submit order**. It becomes **Rejected** with the ERP reason. Tap **Edit & resubmit**, lower the quantity to 1 and submit: the new order syncs and links to the rejected one, which stays for audit.
7. **Prove idempotency with "timeout after commit".** In Demo controls turn **Timeout after commit** on, then place any order: the ERP saves it but the reply times out, so it shows **Retrying**. Turn the switch off, wait a few seconds for the retry to become due and tap the sync icon: the order gets one **VBELN**, and the dealer's outstanding grew by the order total only once.

## Architecture

Feature-first folders, three layers per feature: `domain/` (models and repository interfaces, no Flutter imports), `data/` (DTOs, mappers, repository implementations) and `presentation/` (screens, widgets, Riverpod controllers). There are no use-case classes; controllers call repositories directly.

```mermaid
flowchart TD
    UI["UI screens<br/>features/*/presentation"] --> C["Riverpod controllers<br/>Notifiers and Providers"]
    C --> R["Repositories<br/>features/*/data"]
    R -->|"reads and streams"| DB[("drift local DB<br/>SQLite on Android, WASM on web")]
    R -->|"one transaction: order/payment/visit + outbox entry"| OB["outbox_entries"]
    OB --> SE["SyncEngine"]
    SE -->|"push oldest-first"| ERP["ErpApi<br/>FakeErpApi in the demo"]
    ERP -->|"master data (pull)"| SE
    SE -->|"writes pulled data"| DB
    T["Triggers<br/>start · resume · connectivity regained<br/>60 s foreground timer · after a write · manual"] --> SE
```

### Folder overview

```
lib/
  main.dart
  app/              App widget, router, theme, drawer, sync status action
  core/
    db/             drift database, tables, DAOs
    network/        Dio client, auth interceptor
    erp/            ErpApi, FakeErpApi, OData helpers, seed data
    sync/           SyncEngine, backoff, triggers, sync providers
    location/       LocationService + geolocator and mock implementations
    payments/       PaymentGateway + mock wallet
    notifications/  NotificationService (Android local, no-op on web)
    storage/        TokenStorage (secure on native, in memory on web)
    debug/          DebugSettings + the demo controls screen
    utils/          money (paisa), haversine, dates, clock, logger
    widgets/        Shared loading / empty / error views
  features/
    auth/ dealers/ orders/ payments/ products/ reports/ visits/
      data/ domain/ presentation/
```

### Stack

| Concern | Package |
|---|---|
| State management | `flutter_riverpod` |
| Routing | `go_router` |
| HTTP | `dio` |
| Local DB | `drift` + `drift_flutter` |
| QR / barcode | `mobile_scanner` |
| Location | `geolocator` |
| Connectivity | `connectivity_plus` |
| IDs | `uuid` |
| Local notifications | `flutter_local_notifications` |
| Charts | `fl_chart` |
| Secure storage | `flutter_secure_storage` |
| Testing | `flutter_test`, `mocktail` |
| Lints | `flutter_lints` |

Models are plain immutable Dart classes (no freezed); JSON mapping is hand-written in DTO mappers so SAP field names stay in the data layer. Money is integer paisa, formatted as `৳1,234.50`. Material widgets are imported from `material_ui`, a drop-in mirror of Flutter's Material library, because the Flutter SDK used here deprecates `package:flutter/material.dart`.

### Feature notes

#### Auth and networking

- `features/auth/` — `AuthSession`/`AuthRepository` (domain), `AuthRepositoryImpl` (data: maps the OData token envelopes, persists the session via `TokenStorage` and stamps expiry from the injected `Clock`), `AuthController` (Riverpod `AsyncNotifier<AuthSession?>`; `build` restores the stored session) and `LoginScreen` (demo credentials printed on screen, one-tap fill, loading and error/offline messages).
- `core/storage/token_storage.dart` — `SecureTokenStorage` (platform keystore via `flutter_secure_storage`) on native, `InMemoryTokenStorage` on web.
- `app/router.dart` — the router is created once; a small `ChangeNotifier` bridged from `ref.listen(authControllerProvider)` refreshes it so redirects send signed-out users to `/login` and signed-in users from `/login` to `/dealers` (`initialLocation` is `/dealers`).
- `core/network/dio_client.dart` — Dio client with a placeholder Gateway base URL and a debug-only `LogInterceptor` (via the shared `log()` wrapper).
- `core/network/auth_interceptor.dart` — attaches `Authorization: Bearer <token>` and, on HTTP 401, shares a single token refresh across concurrent requests, then replays each request once (marked in `options.extra` so a second 401 cannot loop). If the refresh fails it calls `onSessionExpired` and passes the 401 on. **The demo ERP (`FakeErpApi`) is in-process, so no Dio request is made during the demo**; this interceptor is what a real SAP Gateway client would use, and it is covered by tests that drive it through a fake `HttpClientAdapter`.

#### Domain models and SAP mapping

SAP field names (`KUNNR`, `MAKTX`, `NETPR`, ...) live only in the `data/` layer. Each feature has a plain immutable domain model under `domain/` (no Flutter or drift imports) and a DTO under `data/` that maps one Gateway record:

| Feature | DTO | Mappers |
|---|---|---|
| Dealers | `DealerDto.fromSap` | `toDomain`, `toCompanion(updatedAt:)`, `dealerFromRow` |
| Products | `ProductDto.fromSap` | `toDomain`, `toCompanion`, `productFromRow` |
| Orders | `order_mapper.dart` | `orderToSapDto`, `parseOrderResponse`, `orderFromRows` |

`core/erp/sap_fields.dart` holds the shared field readers: required text throws `FormatException` when missing/blank, optional text becomes `null`, amounts accept strings or numbers and default to 0 when SAP omits them, and coordinates become `null` when unparsable so one bad dealer never blocks the list.

#### Dealers, products and the app shell

- `features/dealers/` — `DealerRepository` (domain) and `DealerRepositoryImpl` (data): the UI streams dealers from the drift table (`watchDealers(query:)`, `watchDealer(id)`); `pullFromErp()` fetches `DealerSet`, maps each record via `DealerDto`, skips malformed records with a `log()` line instead of failing the whole pull, and upserts the rest. Products follow the same pattern (`watchProducts(query:)`, `findBySku`, `pullFromErp`).
- `features/orders/` — `OrderRepository` streams orders with their lines (`watchOrdersForDealer`, `watchAllOrders`, `watchOrder`) and enriched summaries for the order screens (`watchOrderSummaries`, `watchOrderSummary`, `watchReplacementFor`). A summary joins each order with its dealer name and its outbox entry (attempts, `nextAttemptAt`) in one drift query. `placeOrder` validates the cart (non-empty, positive quantities), generates the `clientOrderId` (uuid v4, the ERP idempotency key) once, and in one drift transaction inserts the `orders` row (`pending`), all `order_lines` rows and a `pending` `outbox_entries` row whose `payloadJson` is `orderToSapDto(order)`. Any failure mid-transaction rolls the whole order back. Passing `replacesOrderId` links a resubmission to the rejected original without touching the original's rows or outbox entry.
- Screens (all read only from the local database; the network only fills it):
  - `/dealers` (`DealerListScreen`) — search by name/area (the text is passed to the drift stream), a credit-usage bar per dealer that turns the error colour above 90%, pull-to-refresh via `SyncEngine.syncNow()` (pushes the outbox and then pulls dealers + products), and one automatic sync when the dealer table is empty on first build. At 900 px and wider the list sits in a fixed 380 px column with the selected dealer's detail beside it: selecting a dealer updates `/dealers/:id` with `context.go` (no push), so a refresh or a deep link keeps the selection, and the detail pane shows "Select a dealer" until one is picked. Narrow screens still push the detail screen.
  - `/dealers/:id` (`DealerDetailScreen`) — dealer info, credit usage bar, available credit, recent orders and payments (status, total, date), "Check in" (geofenced), "New order" (`/orders/new?dealerId=<id>`) and "Collect payment" (amount dialog in Taka, then the wallet sheet; see Payments). Unknown ids show "Dealer not found".
  - `/orders` (`OrderListScreen`) — every order newest first with dealer name, total and a status chip: Pending (grey), Syncing (blue + spinner), Synced (`VBELN <n>`, green), Retrying (amber, attempt number and `next try HH:mm:ss` from the outbox) and Rejected (red, ERP reason). The header shows the last synced time; pull-to-refresh runs a sync.
  - `/orders/:id` (`OrderDetailScreen`) — dealer, status chip, `VBELN`, created time, total and lines. A rejected order gets a reason card with "Edit & resubmit"; a resubmitted order links back to the original ("Replaces order <8 chars>") and the original links forward ("Resubmitted as <8 chars>").
  - `/orders/new?dealerId=<id>&from=<rejectedId>` (`NewOrderScreen`) — the dealer is pre-selected with name and available credit (opened without `dealerId` it shows a dealer dropdown from the local DB). Lines are added via `showProductPicker`, manual SKU entry (`ProductRepository.findBySku`, showing "Unknown product <sku>") or the Scan button (`ScanScreen`, a full-screen `mobile_scanner` camera that returns the first decoded value; manual SKU entry stays on screen for web/permission-denied cases). Each line has a quantity stepper (minimum 1) and remove; adding an existing SKU increments its quantity. Live total via `formatPaisa`; a soft credit warning appears when outstanding + total exceeds the limit but submit stays enabled. Submit is disabled while the cart is empty; on success it shows "Order saved — will sync when online" and goes to `/orders/<clientOrderId>`. With `from=` the rejected order's lines preload the cart and submit passes `replacesOrderId`, producing a new order and outbox entry while the original stays rejected for audit. Cart state lives in `NewOrderController` (`Notifier<NewOrderState>`), unit-tested.
  - `features/products/presentation/product_picker.dart` — `ProductPicker` and `showProductPicker(context)`: a searchable bottom sheet over the local catalogue that resolves to the chosen `Product` (used by the order screen).
  - **Stock levels** — the pull stores SAP unrestricted stock (`LABST`, whole packs) on each product. The picker shows "120 in stock" or "Out of stock"; each order line shows the same figure and warns when the quantity is above it. The warning does not block the order: the ERP accepts it as a backorder. The figure is from the last sync, so orders still queued on the device are not subtracted from it. `FakeErpApi` takes stock when it commits an order, once per idempotency key. The column arrived in schema version 2, and the drift migration keeps existing rows.
  - `app/app_drawer.dart` — Drawer with Dealers, Orders, Reports, "Demo controls" (`/debug`) and Log out, used on the main screens.
  - `/debug` (`core/debug/debug_screen.dart`) — the demo controls described under Running locally.
- Every screen handles loading, empty, error + Retry, and offline pulls (`NetworkException` shows an "Offline — showing saved data" SnackBar while the saved rows stay on screen). `test/features/dealers/presentation/dealer_list_screen_test.dart` covers rendering seeded dealers from an in-memory database and search filtering.

## Offline sync design

This is the core of the project: the app must keep working with no network, and the ERP must never receive the same order twice.

### The outbox

Every write that must reach the ERP (order, check-in visit, payment) also writes a row to `outbox_entries`:

| Column | Meaning |
|---|---|
| `id` | Primary key, a uuid. |
| `entityType` | `order` \| `visit` \| `payment`. |
| `entityId` | Id of the domain row; for orders this is the `clientOrderId` and therefore the idempotency key. |
| `payloadJson` | The SAP-shaped request body (order header + `to_Items`, visit, or payment). |
| `status` | `pending` \| `syncing` \| `synced` \| `retryableFailure` \| `rejected`. |
| `attempts` | Failed push attempts so far. |
| `lastError` | The ERP message or transport error, shown in the UI. |
| `nextAttemptAt` | Backoff timestamp; the entry is not due before it. |
| `createdAt`, `updatedAt` | Timestamps from the injected `Clock`; `createdAt` gives oldest-first order. |

- `pending` is always due. `syncing` means a push is running (or the app died mid-push). `synced` and `rejected` are terminal. `retryableFailure` is due once `nextAttemptAt` has passed.
- Creating an order writes the `orders` row, its `order_lines` and the `pending` outbox row in **one drift transaction**: either everything exists or nothing does, so the app can never show an order the ERP will never hear about (or vice versa).

### Idempotency

`clientOrderId` (uuid v4) is generated on the device when the order is created and is sent as the ERP idempotency key (`X-Idempotency-Key` in a real Gateway). It is **never regenerated on retry**: a timeout, a 5xx or a lost reply can be retried safely, because the ERP recognises the key and returns the original `VBELN` instead of creating a second order. "Edit & resubmit" deliberately creates a **new** order with a **new** `clientOrderId` and stores `replacesOrderId` pointing at the rejected original, which stays rejected for audit.

### The push loop

`SyncEngine.syncNow()`:

1. Is **single-flight**: if a run is already in progress, later callers await the same future instead of starting another.
2. Loads the due entries **oldest first** (`createdAt`).
3. Marks each entry and its domain row `syncing`, calls the matching `ErpApi` method with the idempotency key, then writes the outcome in a small transaction.

Error classification:

| Outcome | Outbox | Order chip | Next |
|---|---|---|---|
| Success (`VBELN` for orders) | `synced` | Synced `VBELN` | Leaves the queue. |
| Network error (offline) | `retryableFailure` | Retrying | Backoff; the push loop **stops** and the rest stay untouched. |
| Timeout (including timeout after commit), 5xx, ambiguous/malformed reply | `retryableFailure` | Retrying | Backoff; retried with the same key. |
| Unauthorized | `retryableFailure` | Retrying | Backoff; the run **stops** because auth is broken for the session. |
| Business rejection (e.g. `CREDIT_LIMIT`, unknown dealer) | `rejected` | Rejected + reason | **Never retried automatically**; the rep can "Edit & resubmit". |
| Corrupt payload JSON | `rejected` | Rejected | Never retried; parked for a human. |

### Backoff

`core/sync/backoff.dart` computes `5 s * 2^(attempts - 1)`, capped at 5 minutes, with **half jitter**: the result is randomly chosen in `[50%, 100%]` of that value. Retries spread out instead of hitting the ERP together, while still waiting at least half the computed delay. All timestamps come from the injected `Clock`, so tests advance time instead of sleeping.

### Push, then pull

After the push phase (and only if it did not hit a network error) the engine pulls dealers, then products, into the local database and stores `last_synced_at`. Pulling after pushing means dealer balances already reflect just-synced orders. A pull failure is reported in the `SyncReport`, not thrown, so the push result is never lost.

### Startup recovery

On startup `recoverOnStartup()` moves any outbox entry stuck in `syncing` (the app was killed mid-push) back to `pending`, and the same for its order, visit or payment row. No entry is lost to a crash.

### Triggers

`SyncLifecycle` (in `core/sync/sync_triggers.dart`) wraps every screen and starts syncing when a session appears (after startup recovery), on every app resume, every 60 s while the app is resumed (the timer stops on pause/hide), and when connectivity goes from none to connected. Connectivity is only a **hint**: the engine always attempts the request and classifies the real result. A sync is also kicked right after placing an order, an accepted check-in or a recorded payment, and manually from the app-bar sync icon or pull-to-refresh.

### UI state

`pendingCountProvider` streams the number of entries that still need work (anything not `synced` or `rejected`), `lastSyncedAtProvider` streams the last successful pull timestamp, and `isSyncingProvider` streams whether a run is in flight. `SyncStatusAction` (app bar on the dealer and order screens) shows the pending badge, the last-sync tooltip and a spinner while syncing; tapping it syncs and reports the `SyncReport` in a SnackBar (`Synced 2 · 1 rejected`, `Offline — 3 waiting`, `All up to date`).

### Why screens read from the local database

The local database is the single source of truth for the UI: the network only **writes into it** (pull) or **drains the outbox** (push). Screens stream from drift, so they work identically offline, update reactively when a sync writes a `VBELN` or a rejection reason, and never depend on a request succeeding. No screen calls `ErpApi` directly; repositories own all network access.

### What the "timeout after commit" demo proves

`FakeErpApi` commits the order (it reserves the `VBELN` and increases the dealer's outstanding) and *then* throws a timeout, exactly like a real ERP whose response is lost after it saved the document. The engine treats the timeout as retryable. On the retry the fake sees the same `clientOrderId` and returns the original `VBELN` without creating a second order or charging the dealer twice. That is the whole point of the idempotency key, and `test/core/sync/sync_engine_test.dart` asserts exactly one order exists after the retry.

## Going to production with SAP

There is no real SAP backend here: `FakeErpApi` implements `ErpApi` in-process and returns SAP Gateway OData v2 shapes. `ErpApi`'s doc comments describe how each method maps to a real `ZDC_SRV` Gateway service, and this is what a production client would need:

- **OData v2 services.** `DealerSet` and `ProductSet` for master data (`GET`), `SalesOrderSet`, `VisitSet` and `PaymentSet` for documents (`POST`). Collections answer `{"d": {"results": [...]}}`, single entities `{"d": {...}}`.
- **CSRF token.** Modifying calls need a token: `GET` the service root with `X-CSRF-Token: Fetch`, keep the `SAP_SESSIONID` / `MYSAPSSO2` cookies, and replay the `x-csrf-token` response header on the `POST`. Refetch and retry once when Gateway answers HTTP 403 `CSRF token validation failed`.
- **Auth.** Gateway commonly accepts Basic auth over HTTPS, SAML 2.0 assertion bearer tokens, or OAuth 2.0 tokens from SAP BTP. The app already models `login` / `refreshToken`; `AuthInterceptor` attaches the bearer token and refreshes once on 401.
- **Paging and filtering.** `$top` (page size), `$skip` (offset), `$filter` (e.g. `$filter=ORT01 eq 'Uttara'`), `$orderby`, following the `d.__next` link until it is absent.
- **Errors.** Business errors arrive as the OData error envelope `{"error": {"code": "CREDIT_LIMIT", "message": {"value": "..."}}}` and map to `ApiException.business`; transport failures map to `ApiException.network` and timeouts to `ApiException.timeout`.
- **Idempotency.** Standard OData has no idempotency key for `POST`, so the client sends its `clientOrderId` in an `X-Idempotency-Key` header. A real ABAP service would persist the key server-side (for example in a custom Z-table) and return the original `VBELN` on a replay; the fake keeps the same ledger in memory.
- **What would change.** A `DioErpApi implements ErpApi` built on the existing `dioProvider` and `AuthInterceptor` (already written and tested against a fake `HttpClientAdapter`) would replace the fake for real deployments. `FakeErpApi` stays for tests and the hosted demo, and `SyncEngine` does not change at all because it only knows the `ErpApi` interface.

## Payments

`core/payments/payment_gateway.dart` defines the `PaymentGateway` boundary and a sealed `PaymentResult` (`PaymentSuccess(reference)`, `PaymentCancelled`, `PaymentFailed(message)`), provided by `paymentGatewayProvider` so tests and the app can swap implementations. The demo uses `MockPaymentGateway`: a generic "Mobile wallet" bottom sheet (no real brand) with an 11-digit wallet number, a 4-digit PIN, validation, a one-second processing state, and a `MW########` reference. PIN `0000` always fails with "Insufficient wallet balance" so the failure path can be shown. No real gateway is called and no credentials exist in the app.

After a successful wallet result, `features/payments/` records the payment locally: `PaymentRepository.recordPayment` writes a `payments` row (`pending`) and a `pending` `outbox_entries` row (`entityType: payment`, `entityId` = the payment uuid) in one drift transaction, with the SAP-shaped payload `{"KUNNR", "ZZCLIENT_ID", "WRBTR", "ZZREF"}`. The sync engine then pushes it through `ErpApi.submitPayment` exactly like an order; the pull that follows refreshes the dealer's `SKFOR`, so the outstanding balance drops on screen.

### Plugging in a real tokenized checkout

A real bKash/Nagad-style tokenized checkout would sit behind the same `PaymentGateway` interface, but the money-moving steps belong to a backend, not the Flutter app:

1. **Create the payment server-side.** The app asks our backend to create a payment for `amountPaisa` + dealer; the backend calls the provider's create API with the merchant credentials and returns a checkout URL (and a provider payment id).
2. **Open the returned URL** in a webview (Android) or a browser tab/redirect (web). The app never signs provider requests itself.
3. **Callback/redirect** comes back with a `paymentID` (and status query parameters). The app only forwards that id to our backend.
4. **Execute the payment server-side** (`execute` with the `paymentID`).
5. **Verify server-side**: the backend calls the provider's query API to check the final status and amount before trusting anything the client saw.
6. **Only then record the payment** locally/on the backend and push it to the ERP. A cancelled or failed checkout records nothing.

The provider's *merchant invoice number* is our payment uuid, so a retried create/execute can never charge twice: the provider (and our backend) treat the same invoice number as the same payment. Gateway secrets (app key, secret, username/password) live only on the server because anything shipped in an app can be extracted; the app holds at most a short-lived payment id, and every amount/status it receives is re-verified server-side before a payment is accepted.

## Testing approach

- **Unit tests** for the sync engine (offline → synced, timeout-after-commit idempotency, credit-limit rejection, unauthorized stops the run, reply without `VBELN` retried, visit/payment retry and reject states, fake-clock backoff, concurrent calls, stuck-`syncing` recovery, creation order, atomic order + outbox rollback, dealer-balance reflection after pull), backoff, sync triggers, `FakeErpApi`, OData helpers, DTO mappers, repositories against an in-memory drift database, and the money/geo/date utilities.
- **Fake clock and in-memory drift**: `Clock` is injected everywhere time matters (backoff, expiry, timestamps) and repositories run on an in-memory database, so tests never sleep or touch disk.
- **Widget tests** for login, the dealer list (seeded rows + search), the new-order cart, order status chips, the sync lifecycle triggers, the wide split view and the payment sheet. `test/` mirrors `lib/`.
- **Coverage** (non-generated lines, `flutter test --coverage`): `core/sync` 92.7%, `core/erp` 91.4%, mappers/DTOs 100%, `core/utils` 98.1%, overall 67% (measured before stock levels were added). 208 tests.

Commands:

```bash
flutter test
flutter test --coverage
```

## Running locally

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

The hosted build uses `--base-href /dealerconnect/` because GitHub Pages serves from a sub-path; the router uses hash URLs (go_router's default), so refreshing a deep link does not 404.

### Release signing

`android/app/build.gradle.kts` signs release builds with the keystore named in `android/key.properties` (gitignored):

```properties
storeFile=/absolute/path/to/dealerconnect.jks
storePassword=...
keyAlias=dealerconnect
keyPassword=...
```

In CI the same values can come from the `ANDROID_KEYSTORE_PATH`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD` environment variables. Without either, release builds fall back to debug signing so pull-request builds still work. Never commit the keystore or `key.properties`.

### CI

`.github/workflows/ci.yml` runs on every push and pull request to `main` (and on demand). The `test` job regenerates the drift code and fails if the committed `*.g.dart` files are stale, then runs `flutter analyze` and `flutter test --coverage` (the lcov file is uploaded as an artifact). The `web` job builds the web app and, on pushes to `main`, the `deploy` job publishes it to GitHub Pages; the `apk` job builds a release APK and uploads it as the `dealerconnect-apk` artifact.

### Web assets for drift

drift runs SQLite through WASM on web, so `web/` must contain two runtime files. They are committed and must match the resolved package versions (drift `2.36.0`, sqlite3 `3.9.3`). When those versions change, re-download both:

| File | Source |
|---|---|
| `web/sqlite3.wasm` | https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.9.3/sqlite3.wasm |
| `web/drift_worker.js` | https://github.com/simolus3/drift/releases/download/drift-2.36.0/drift_worker.js |

`AppDatabase` references them as `sqlite3.wasm` and `drift_worker.js` (relative URIs), so they are served next to `index.html`. `flutter build web` copies everything in `web/` into `build/web/` automatically.

### Demo controls

There is no real backend. `core/erp/fake_erp_api.dart` (`FakeErpApi`) implements the `ErpApi` interface in-process and returns SAP Gateway OData v2 envelopes, so the DTO mappers parse realistic payloads. It simulates latency, offline mode, random 5xx failures, credit-limit rejections, and a "commit succeeded but the response timed out" mode that exists to prove the sync engine's idempotency.

`core/debug/debug_settings.dart` holds the switches the `/debug` demo controls drive: `networkOnline`, `failureRate`, `minLatencyMs`/`maxLatencyMs`, `timeoutAfterCommit` and an optional `mockLocation`. Changes are persisted as JSON in the `sync_meta` table under the key `debug_settings`, so demo state survives a reload without an extra dependency. `core/debug/debug_screen.dart` is the panel itself: Network (ERP reachable, failure-rate slider, timeout after commit), Location (teleport to a dealer, 3 km north of one, or back to real GPS) and Data (Sync now, and Reset demo data which wipes local business rows while keeping the controls, resets the in-memory fake ERP and repulls the seed data).

Demo login credentials (also shown on the login screen): `rep@demo.com` / `demo1234`.

## Known limitations

- **No iOS build.** The code is platform-agnostic, but no macOS machine was available, so only Android and web are built and released.
- **The fake ERP is in memory.** A browser reload resets its ledger and dealer balances while the device database keeps your orders. Order numbers start from a time-based value so a reload never reuses one. Run each demo flow in one tab.
- **Web auth is in memory.** The token is kept in memory on web, so a reload logs you out (native builds use secure storage).
- **Location on web.** The browser may have no GPS or may not be in Dhaka; use Demo controls → Teleport to a dealer.
- **Camera on web.** The camera may be denied or absent; the order screen always offers manual SKU entry.
- **QR testing.** Use `docs/qr-sheet.png` (five demo SKUs; regenerate with `python3 tool/gen_qr_sheet.py`).

## Future work

Deliberately not built here; the interfaces and seams for most of them exist:

- **iOS build and App Store release** — the code is platform-agnostic, but no macOS machine was available, so only Android and web are built.
- **Real SAP Gateway client** — `ErpApi` documents the OData services and `core/network/` already has the Dio client (`dioProvider`) and the `AuthInterceptor` with single-flight token refresh; the demo answers through `FakeErpApi` in-process.
- **Bangla localisation** — the UI is English only; a Bangla locale and formatting (dates, Taka words) would go through `flutter_localizations`.
- **Firebase Cloud Messaging push notifications** — only local Android notifications exist today; FCM needs a Firebase project and `flutterfire configure`.
- **Persisting the fake ERP across reloads** — its ledger lives in page memory, so a browser reload resets ERP-side state (the device database keeps the orders). Persisting it would make multi-tab demos smoother.
- **Server-side payment verification** — the wallet is a mock; a real bKash/Nagad-style checkout needs a backend to create, execute and verify the payment before it is recorded (see the Payments section).
