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
