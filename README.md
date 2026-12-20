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
