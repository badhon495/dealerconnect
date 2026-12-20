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

`core/debug/debug_settings.dart` holds the switches the debug panel (Phase 4)
will drive: `networkOnline`, `failureRate`, `minLatencyMs`/`maxLatencyMs`,
`timeoutAfterCommit` and an optional `mockLocation`. Changes are persisted as
JSON in the `sync_meta` table under the key `debug_settings`, so demo state
survives a reload without an extra dependency.

Demo login credentials (also shown on the login screen): `rep@demo.com` /
`demo1234`.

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
  (`watchOrdersForDealer`, `watchAllOrders`, `watchOrder`). `placeOrder` validates
  the cart (non-empty, positive quantities), generates the `clientOrderId`
  (uuid v4, the ERP idempotency key) once, and in one drift transaction inserts
  the `orders` row (`pending`), all `order_lines` rows and a `pending`
  `outbox_entries` row whose `payloadJson` is `orderToSapDto(order)`. Any failure
  mid-transaction rolls the whole order back.
- Screens (all read only from the local database; the network only fills it):
  - `/dealers` (`DealerListScreen`) — search by name/area (the text is passed to
    the drift stream), a credit-usage bar per dealer that turns the error colour
    above 90%, pull-to-refresh via `SyncEngine.syncNow()` (pushes the outbox and
    then pulls dealers + products), and one automatic sync when the dealer table
    is empty on first build.
  - `/dealers/:id` (`DealerDetailScreen`) — dealer info, credit usage bar,
    available credit, recent orders (status, total, date), "Check in"
    (placeholder SnackBar until Phase 4) and "New order"
    (`/orders/new?dealerId=<id>`). Unknown ids show "Dealer not found".
  - `/orders/new?dealerId=<id>` (`NewOrderScreen`) — the dealer is pre-selected
    with name and available credit (opened without `dealerId` it shows a dealer
    dropdown from the local DB). Lines are added via `showProductPicker`, manual
    SKU entry (`ProductRepository.findBySku`, showing "Unknown product <sku>")
    or the Scan button (placeholder SnackBar until Phase 4). Each line has a
    quantity stepper (minimum 1) and remove; adding an existing SKU increments
    its quantity. Live total via `formatPaisa`; a soft credit warning appears
    when outstanding + total exceeds the limit but submit stays enabled. Submit
    is disabled while the cart is empty; on success it shows "Order saved — will
    sync when online" and goes to `/orders/<clientOrderId>`. Cart state lives in
    `NewOrderController` (`Notifier<NewOrderState>`), unit-tested.
  - `features/products/presentation/product_picker.dart` — `ProductPicker` and
    `showProductPicker(context)`: a searchable bottom sheet over the local
    catalogue that resolves to the chosen `Product` (used by the order screen
    in Phase 3).
  - `app/app_drawer.dart` — Drawer with Dealers, Orders, Reports, "Demo controls"
    (`/debug`) and Log out, used on the main screens.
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
- **UI state**: `pendingCountProvider` streams the number of unsynced entries
  and `lastSyncedAtProvider` streams the last successful pull timestamp. The
  dealer list pull-to-refresh uses `SyncEngine.syncNow()`.
- **Tests**: `test/core/sync/backoff_test.dart` and
  `test/core/sync/sync_engine_test.dart` cover the Phase 3.8 list (offline →
  synced, timeout-after-commit idempotency, credit-limit rejection, fake-clock
  backoff, concurrent calls, stuck-syncing recovery, creation order, atomic
  order+outbox rollback and dealer-balance reflection after pull).
