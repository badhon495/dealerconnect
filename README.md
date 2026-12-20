# dealerconnect

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Web assets for drift

drift runs SQLite through WASM on web, so `web/` must contain two runtime files.
They are committed and must match the resolved package versions (drift `2.36.0`,
sqlite3 `3.9.3`). When those versions change, re-download both:

| File | Source |
|---|---|
| `web/sqlite3.wasm` | https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-3.9.3/sqlite3.wasm |
| `web/drift_worker.js` | https://github.com/simolus3/drift/releases/download/drift-2.36.0/drift_worker.js |

`AppDatabase` references them as `sqlite3.wasm` and `drift_worker.js` (relative
URIs), so they are served next to `index.html`. `flutter build web` copies
everything in `web/` into `build/web/` automatically.

## Mock ERP and demo controls

There is no real backend. `core/erp/fake_erp_api.dart` (`FakeErpApi`) implements
the `ErpApi` interface in-process and returns SAP Gateway OData v2 envelopes, so
the DTO mappers parse realistic payloads. It simulates latency, offline mode,
random 5xx failures, credit-limit rejections, and a "commit succeeded but the
response timed out" mode that exists to prove the sync engine's idempotency.

`core/debug/debug_settings.dart` holds the switches the `/debug` demo controls
drive: `networkOnline`, `failureRate`, `minLatencyMs`/`maxLatencyMs`,
`timeoutAfterCommit` and an optional `mockLocation`. Changes are persisted as
JSON in the `sync_meta` table under the key `debug_settings`, so demo state
survives a reload without an extra dependency. `core/debug/debug_screen.dart`
is the panel itself: Network (ERP reachable, failure-rate slider, timeout after
commit), Location (teleport to a dealer, 3 km north of one, or back to real
GPS) and Data (Sync now, and Reset demo data which wipes local business rows
while keeping the controls, resets the in-memory fake ERP and repulls the seed
data).

Demo login credentials (also shown on the login screen): `rep@demo.com` /
`demo1234`.

The fake ERP's state (its order ledger and dealer balances) lives in page
memory, so a browser reload resets it while the device database keeps your
orders. Order numbers start from a time-based value so a reload never reuses
one. Run each demo flow (for example "timeout after commit") in one tab.

To test QR scanning on a phone, print or open `docs/qr-sheet.png` (five demo
SKUs; regenerate with `python3 tool/gen_qr_sheet.py`). The scan screen always
offers manual SKU entry for devices without a usable camera.

## Authentication and networking

- `features/auth/` — `AuthSession`/`AuthRepository` (domain), `AuthRepositoryImpl`
  (data: maps the OData token envelopes, persists the session via `TokenStorage`
  and stamps expiry from the injected `Clock`), `AuthController` (Riverpod
  `AsyncNotifier<AuthSession?>`; `build` restores the stored session) and
  `LoginScreen` (demo credentials printed on screen, one-tap fill, loading and
  error/offline messages).
- `core/storage/token_storage.dart` — `SecureTokenStorage` (platform keystore via
  `flutter_secure_storage`) on native, `InMemoryTokenStorage` on web.
- `app/router.dart` — the router is created once; a small `ChangeNotifier`
  bridged from `ref.listen(authControllerProvider)` refreshes it so redirects
  send signed-out users to `/login` and signed-in users from `/login` to
  `/dealers` (`initialLocation` is `/dealers`).
- `core/network/dio_client.dart` — Dio client with a placeholder Gateway base
  URL and debug-only `LogInterceptor` (via the shared `log()` wrapper).
- `core/network/auth_interceptor.dart` — attaches `Authorization: Bearer <token>`
  and, on HTTP 401, shares a single token refresh across concurrent requests,
  then replays each request once (marked in `options.extra` so a second 401
  cannot loop). If the refresh fails it calls `onSessionExpired` and passes the
  401 on. **The demo ERP (`FakeErpApi`) is in-process, so no Dio request is made
  during the demo**; this interceptor is what a real SAP Gateway client would
  use, and it is covered by tests that drive it through a fake
  `HttpClientAdapter`.

## Domain models and SAP mapping

SAP field names (`KUNNR`, `MAKTX`, `NETPR`, ...) live only in the `data/` layer.
Each feature has a plain immutable domain model under `domain/` (no Flutter or
drift imports) and a DTO under `data/` that maps one Gateway record:

| Feature | DTO | Mappers |
|---|---|---|
| Dealers | `DealerDto.fromSap` | `toDomain`, `toCompanion(updatedAt:)`, `dealerFromRow` |
| Products | `ProductDto.fromSap` | `toDomain`, `toCompanion`, `productFromRow` |
| Orders | `order_mapper.dart` | `orderToSapDto`, `parseOrderResponse`, `orderFromRows` |

`core/erp/sap_fields.dart` holds the shared field readers: required text throws
`FormatException` when missing/blank, optional text becomes `null`, amounts
accept strings or numbers and default to 0 when SAP omits them, and coordinates
become `null` when unparsable so one bad dealer never blocks the list.

## Dealers, products and the app shell

- `features/dealers/` — `DealerRepository` (domain) and `DealerRepositoryImpl`
  (data): the UI streams dealers from the drift table (`watchDealers(query:)`,
  `watchDealer(id)`); `pullFromErp()` fetches `DealerSet`, maps each record via
  `DealerDto`, skips malformed records with a `log()` line instead of failing
  the whole pull, and upserts the rest. Products follow the same pattern
  (`watchProducts(query:)`, `findBySku`, `pullFromErp`).
- `features/orders/` — `OrderRepository` streams orders with their lines
  (`watchOrdersForDealer`, `watchAllOrders`, `watchOrder`) and enriched summaries
  for the order screens (`watchOrderSummaries`, `watchOrderSummary`,
  `watchReplacementFor`). A summary joins each order with its dealer name and
  its outbox entry (attempts, `nextAttemptAt`) in one drift query. `placeOrder`
  validates the cart (non-empty, positive quantities), generates the
  `clientOrderId` (uuid v4, the ERP idempotency key) once, and in one drift
  transaction inserts the `orders` row (`pending`), all `order_lines` rows and a
  `pending` `outbox_entries` row whose `payloadJson` is `orderToSapDto(order)`.
  Any failure mid-transaction rolls the whole order back. Passing
  `replacesOrderId` links a resubmission to the rejected original without
  touching the original's rows or outbox entry.
- Screens (all read only from the local database; the network only fills it):
  - `/dealers` (`DealerListScreen`) — search by name/area (the text is passed to
    the drift stream), a credit-usage bar per dealer that turns the error colour
    above 90%, pull-to-refresh via `SyncEngine.syncNow()` (pushes the outbox and
    then pulls dealers + products), and one automatic sync when the dealer table
    is empty on first build. At 900 px and wider the list sits in a fixed
    380 px column with the selected dealer's detail beside it: selecting a
    dealer updates `/dealers/:id` with `context.go` (no push), so a refresh or a
    deep link keeps the selection, and the detail pane shows "Select a dealer"
    until one is picked. Narrow screens still push the detail screen.
  - `/dealers/:id` (`DealerDetailScreen`) — dealer info, credit usage bar,
    available credit, recent orders and payments (status, total, date),
    "Check in" (geofenced), "New order"
    (`/orders/new?dealerId=<id>`) and "Collect payment" (amount dialog in Taka,
    then the wallet sheet; see the Payments section). Unknown ids show
    "Dealer not found".
  - `/orders` (`OrderListScreen`) — every order newest first with dealer name,
    total and a status chip: Pending (grey), Syncing (blue + spinner), Synced
    (`VBELN <n>`, green), Retrying (amber, attempt number and `next try
    HH:mm:ss` from the outbox) and Rejected (red, ERP reason). The header shows
    the last synced time; pull-to-refresh runs a sync.
  - `/orders/:id` (`OrderDetailScreen`) — dealer, status chip, `VBELN`, created
    time, total and lines. A rejected order gets a reason card with
    "Edit & resubmit"; a resubmitted order links back to the original
    ("Replaces order <8 chars>") and the original links forward
    ("Resubmitted as <8 chars>").
  - `/orders/new?dealerId=<id>&from=<rejectedId>` (`NewOrderScreen`) — the dealer
    is pre-selected
    with name and available credit (opened without `dealerId` it shows a dealer
    dropdown from the local DB). Lines are added via `showProductPicker`, manual
    SKU entry (`ProductRepository.findBySku`, showing "Unknown product <sku>")
    or the Scan button (`ScanScreen`, a full-screen `mobile_scanner` camera that
    returns the first decoded value; manual SKU entry stays on screen for
    web/permission-denied cases). Each line has a
    quantity stepper (minimum 1) and remove; adding an existing SKU increments
    its quantity. Live total via `formatPaisa`; a soft credit warning appears
    when outstanding + total exceeds the limit but submit stays enabled. Submit
    is disabled while the cart is empty; on success it shows "Order saved — will
    sync when online" and goes to `/orders/<clientOrderId>`. With `from=` the
    rejected order's lines preload the cart and submit passes
    `replacesOrderId`, producing a new order and outbox entry while the
    original stays rejected for audit. Cart state lives in
    `NewOrderController` (`Notifier<NewOrderState>`), unit-tested.
  - `features/products/presentation/product_picker.dart` — `ProductPicker` and
    `showProductPicker(context)`: a searchable bottom sheet over the local
    catalogue that resolves to the chosen `Product` (used by the order screen).
  - `app/app_drawer.dart` — Drawer with Dealers, Orders, Reports, "Demo controls"
    (`/debug`) and Log out, used on the main screens.
  - `/debug` (`core/debug/debug_screen.dart`) — the demo controls described
    above, opened from the drawer.
- Every screen handles loading, empty, error + Retry, and offline pulls
  (`NetworkException` shows an "Offline — showing saved data" SnackBar while the
  saved rows stay on screen). `test/features/dealers/presentation/dealer_list_screen_test.dart`
  covers rendering seeded dealers from an in-memory database and search
  filtering.

## Offline sync

- **Outbox** (`outbox_entries`): creating an order writes the order, its lines
  and one `pending` outbox row in a single drift transaction. Each entry carries
  the `clientOrderId` (uuid v4) as its idempotency key and the SAP-shaped JSON
  payload, so retries reuse the same key and can never create a duplicate ERP
  order.
- **`SyncEngine.syncNow()`** (`core/sync/sync_engine.dart`) is single-flight:
  concurrent callers await the same in-flight future. It pushes entries oldest
  first, marks the entry and its domain row `syncing`, calls the matching
  `ErpApi` method, then writes the outcome in a small transaction:
  - success → outbox/order `synced` and the order stores the returned `VBELN`;
  - network, timeout (including "timeout after commit"), 5xx or ambiguous
    malformed response → `retryableFailure` / order `retrying`, `attempts + 1`,
    and `nextAttemptAt = now + backoffDelay(attempts)`;
  - `BusinessException` (e.g. credit limit) → `rejected` with the reason stored
    on the outbox and the order; never retried automatically;
  - `NetworkException` stops the push loop early and leaves the remaining
    entries untouched; `UnauthorizedException` marks the current entry
    retryable and stops pushing.
- **Backoff** (`core/sync/backoff.dart`): `5 s * 2^(attempts - 1)` capped at
  5 minutes, with half jitter in `[50%, 100%]` of the computed delay. All
  timestamps come from the injected `Clock`, so tests advance time without
  sleeping.
- **Startup recovery**: `recoverOnStartup()` resets any outbox entry stuck in
  `syncing` back to `pending` (and its domain row too).
- **Pull after push**: only when the push phase did not hit a `NetworkException`,
  the engine pulls dealers then products and stores `last_synced_at`. Dealer
  balances therefore reflect just-synced orders.
- **UI state**: `pendingCountProvider` streams the number of unsynced entries,
  `lastSyncedAtProvider` streams the last successful pull timestamp, and
  `isSyncingProvider` streams whether a run is in flight. `SyncStatusAction`
  (app bar on the dealer and order screens) shows the pending badge, the
  last-sync tooltip and a spinner while syncing; tapping it syncs and reports
  the `SyncReport` in a SnackBar (`Synced 2 · 1 rejected`, `Offline — 3 waiting`,
  `All up to date`). The dealer and order lists also refresh with a pull.
- **Triggers** (`core/sync/sync_triggers.dart`): `SyncLifecycle` wraps the
  router's child in `App`. When a session appears it calls
  `recoverOnStartup()` then `syncNow()`; it syncs on every resume, every 60 s
  while resumed (the timer is cancelled on pause/hide), and when connectivity
  goes from none to connected (connectivity is a hint only). The period,
  connectivity stream, sync and recovery functions are injectable for widget
  tests.
- **Tests**: `test/core/sync/backoff_test.dart`,
  `test/core/sync/sync_engine_test.dart` and
  `test/core/sync/sync_triggers_test.dart` cover the Phase 3.8 list (offline →
  synced, timeout-after-commit idempotency, credit-limit rejection, fake-clock
  backoff, concurrent calls, stuck-syncing recovery, creation order, atomic
  order+outbox rollback, dealer-balance reflection after pull) plus the
  lifecycle timer/resume/connectivity triggers.

## Payments

`core/payments/payment_gateway.dart` defines the `PaymentGateway` boundary and
a sealed `PaymentResult` (`PaymentSuccess(reference)`, `PaymentCancelled`,
`PaymentFailed(message)`), provided by `paymentGatewayProvider` so tests and the
app can swap implementations. The demo uses `MockPaymentGateway`: a generic
"Mobile wallet" bottom sheet (no real brand) with an 11-digit wallet number, a
4-digit PIN, validation, a one-second processing state, and a `MW########`
reference. PIN `0000` always fails with "Insufficient wallet balance" so the
failure path can be shown. No real gateway is called and no credentials exist
in the app.

After a successful wallet result, `features/payments/` records the payment
locally: `PaymentRepository.recordPayment` writes a `payments` row (`pending`)
and a `pending` `outbox_entries` row (`entityType: payment`, `entityId` = the
payment uuid) in one drift transaction, with the SAP-shaped payload
`{"KUNNR", "ZZCLIENT_ID", "WRBTR", "ZZREF"}`. The sync engine then pushes it
through `ErpApi.submitPayment` exactly like an order; the pull that follows
refreshes the dealer's `SKFOR`, so the outstanding balance drops on screen.

### Plugging in a real tokenized checkout

A real bKash/Nagad-style tokenized checkout would sit behind the same
`PaymentGateway` interface, but the money-moving steps belong to a backend, not
the Flutter app:

1. **Create the payment server-side.** The app asks our backend to create a
   payment for `amountPaisa` + dealer; the backend calls the provider's create
   API with the merchant credentials and returns a checkout URL (and a provider
   payment id).
2. **Open the returned URL** in a webview (Android) or a browser tab/redirect
   (web). The app never signs provider requests itself.
3. **Callback/redirect** comes back with a `paymentID` (and status query
   parameters). The app only forwards that id to our backend.
4. **Execute the payment server-side** (`execute` with the `paymentID`).
5. **Verify server-side**: the backend calls the provider's query API to check
   the final status and amount before trusting anything the client saw.
6. **Only then record the payment** locally/on the backend and push it to the
   ERP. A cancelled or failed checkout records nothing.

The provider's *merchant invoice number* is our payment uuid, so a retried
create/execute can never charge twice: the provider (and our backend) treat the
same invoice number as the same payment. Gateway secrets (app key, secret,
username/password) live only on the server because anything shipped in an app
can be extracted; the app holds at most a short-lived payment id, and every
amount/status it receives is re-verified server-side before a payment is
accepted.

## Future work

Deliberately not built here; the interfaces and seams for most of them exist:

- **iOS build and App Store release** — the code is platform-agnostic, but no
  macOS machine was available, so only Android and web are built.
- **Real SAP Gateway client** — `ErpApi` documents the OData services and
  `core/network/` already has the Dio client (`dioProvider`) and the
  `AuthInterceptor` with single-flight token refresh; the demo answers through
  `FakeErpApi` in-process.
- **Bangla localisation** — the UI is English only; a Bangla locale and
  formatting (dates, Taka words) would go through `flutter_localizations`.
- **Firebase Cloud Messaging push notifications** — only local Android
  notifications exist today; FCM needs a Firebase project and
  `flutterfire configure`.
- **Persisting the fake ERP across reloads** — its ledger lives in page memory,
  so a browser reload resets ERP-side state (the device database keeps the
  orders). Persisting it would make multi-tab demos smoother.
- **Server-side payment verification** — the wallet is a mock; a real
  bKash/Nagad-style checkout needs a backend to create, execute and verify the
  payment before it is recorded (see the Payments section).

