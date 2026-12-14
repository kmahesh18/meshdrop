# 02 — State Management & DI with Riverpod

## What It Does & Why It Was Selected
Riverpod (`flutter_riverpod`) provides compile-safe dependency injection and reactive state management decoupled from Flutter's widget tree (`BuildContext`). Coming from React, it feels like a strongly typed combination of Context + TanStack Query / Zustand.

## How It Works in MeshDrop
- **Composition Root**: `lib/main.dart` bootstraps `MeshDropContainer` once and injects it via `ProviderScope(overrides: [meshDropContainerProvider.overrideWithValue(container)])`.
- **Stream Integration**: `trustedDevicesProvider`, `discoveryStateProvider`, `activeTransfersProvider`, and `transferHistoryProvider` in `lib/app/providers.dart` expose Drift and networking streams directly to widgets.
- **Selective Rebuilds**: `MeshDropApp` uses `ref.watch(settingsControllerProvider.select((s) => s.themeMode))` so renaming the device does not rebuild the entire `MaterialApp`.

## Key Source Files
- `lib/app/providers.dart` — All core service and stream providers.
- `lib/features/settings/settings_controller.dart` — `Notifier<AppSettingsState>` persisting changes to Drift and updating runtime services.

## Alternatives & Trade-offs
- **Bloc**: Very structured, higher boilerplate for simple stream-backed state.
- **Provider (legacy)**: Tied to widget tree hierarchy; runtime `ProviderNotFoundException` risks.

## Common Mistakes
- Using `ref.watch` inside button `onPressed` callbacks instead of `ref.read`.
- Forgetting `ref.onDispose(sub.cancel)` when listening to streams inside a `Notifier`.

## Interview Q&A
- **Q: Why does MeshDrop inject `MeshDropContainer` via `ProviderScope.overrides`?**
  - **A**: It makes widget and integration testing trivial: `test/widget_test.dart` spins up an isolated temp-directory `MeshDropContainer` with `startNetworking: false` and injects it without changing a single line of production UI code.

## Hands-On Exercise
Create a derived `Provider<int>` in `lib/app/providers.dart` that computes the count of currently online trusted devices (intersection of `trustedDevicesProvider` and `discoveryStateProvider`) and display it as a badge on the Devices navigation destination.
