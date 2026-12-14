import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meshdrop/app/bootstrap.dart';
import 'package:meshdrop/app/providers.dart';

class SettingsController extends Notifier<AppSettingsState> {
  @override
  AppSettingsState build() {
    return ref.read(meshDropContainerProvider).currentSettings;
  }

  Future<void> setDeviceName(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final container = ref.read(meshDropContainerProvider);
    await container.database.setPreference(PrefKeys.deviceName, clean);
    state = state.copyWith(deviceName: clean);
    container.syncRuntimeState(state);
    container.discoveryService.announceNow();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final container = ref.read(meshDropContainerProvider);
    await container.database.setPreference(PrefKeys.themeMode, mode.name);
    state = state.copyWith(themeMode: mode);
    container.syncRuntimeState(state);
  }

  Future<void> setSaveDirectory(String path) async {
    final clean = path.trim();
    if (clean.isEmpty) return;
    final container = ref.read(meshDropContainerProvider);
    await container.database.setPreference(PrefKeys.saveDirectory, clean);
    state = state.copyWith(saveDirectory: clean);
    container.syncRuntimeState(state);
  }

  Future<void> setDiscoveryVisible(bool visible) async {
    final container = ref.read(meshDropContainerProvider);
    await container.database.setPreference(
      PrefKeys.discoveryVisible,
      visible.toString(),
    );
    state = state.copyWith(discoveryVisible: visible);
    container.syncRuntimeState(state);
    if (visible) {
      container.discoveryService.announceNow();
    }
  }

  Future<void> setReceiveEnabled(bool enabled) async {
    final container = ref.read(meshDropContainerProvider);
    await container.database.setPreference(
      PrefKeys.receiveEnabled,
      enabled.toString(),
    );
    state = state.copyWith(receiveEnabled: enabled);
    container.syncRuntimeState(state);
  }

  Future<void> completeOnboarding({required String deviceName}) async {
    final clean = deviceName.trim().isEmpty
        ? state.deviceName
        : deviceName.trim();
    final container = ref.read(meshDropContainerProvider);
    await container.database.setPreference(PrefKeys.deviceName, clean);
    await container.database.setPreference(
      PrefKeys.onboardingCompleted,
      'true',
    );
    state = state.copyWith(deviceName: clean, onboardingCompleted: true);
    container.syncRuntimeState(state);
    container.discoveryService.announceNow();
  }

  Future<void> clearHistory() async {
    final container = ref.read(meshDropContainerProvider);
    await container.database.clearTransferHistory();
  }
}

final settingsControllerProvider =
    NotifierProvider<SettingsController, AppSettingsState>(
      SettingsController.new,
    );
