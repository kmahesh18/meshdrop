# 01 — Flutter & Dart in MeshDrop

## What It Does & Why It Was Selected
Flutter compiles a single Dart codebase into native ARM64/x64 machine code (AOT) for Android, Linux, and Windows while rendering a consistent Material 3 UI at 60–120 fps. Coming from React/TypeScript, think of Flutter widgets as immutable UI descriptions (`build()`) and Dart as a sound null-safe, strongly typed language with `async`/`await` + `Stream` primitives built into `dart:async`.

## How It Works in MeshDrop
- **Adaptive layouts**: `AdaptiveShell` in `lib/app/router.dart` reads `MediaQuery.sizeOf(context).width >= 720` to switch seamlessly between a desktop `NavigationRail` and a mobile `NavigationBar`.
- **Custom vector rendering**: `MeshDropLogo` (`lib/design_system/components/meshdrop_logo.dart`) uses `CustomPainter` to draw the geometric emblem with zero external image assets or internet fonts.
- **Strict static typing**: `analysis_options.yaml` enables `strict-casts`, `strict-inference`, and `strict-raw-types`.

## Key Source Files
- `lib/main.dart` — Entrypoint parsing CLI flags (`--data-dir`, `--port`).
- `lib/app/app.dart` — `MaterialApp.router` + `WidgetsBindingObserver` lifecycle hooks.
- `lib/design_system/themes/meshdrop_theme.dart` — Material 3 light/dark `ThemeData`.

## Alternatives & Trade-offs
- **Electron / Tauri**: Great for desktop, weak on Android.
- **Kotlin Multiplatform + Compose**: Strong on Android, less mature Linux/Windows desktop ecosystem than Flutter.
- *Trade-off*: Flutter ships its own rendering engine (larger binary than a pure native CLI, ~20–30 MB), in exchange for identical UI and networking code across Linux, Android, and Windows.

## Common Mistakes
- Doing heavy I/O or crypto inside `build()` — always keep business logic outside widgets.
- Forgetting to cancel `StreamSubscription`s or dispose `TextEditingController`s in `State.dispose()`.

## Interview Q&A
- **Q: How does Dart's event loop handle concurrent network I/O without blocking the UI?**
  - **A**: Dart runs on a single-threaded isolate event loop (similar to Node.js). Asynchronous `dart:io` sockets and file streams yield back to the event loop between chunks, keeping frame rendering responsive. CPU-heavy tasks (or future Phase 4 Rust I/O) run off the UI thread via isolates or FFI.

## Hands-On Exercise
Add a keyboard shortcut (`Ctrl+R` on desktop) in `DashboardScreen` using Flutter's `Shortcuts` / `Actions` widgets to trigger `ref.read(discoveryServiceProvider).refresh()`.
