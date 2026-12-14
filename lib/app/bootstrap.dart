import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/core/ai/local_ai_service.dart';
import 'package:meshdrop/core/config/app_config.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/core/networking/dart_transfer_engine.dart';
import 'package:meshdrop/core/networking/discovery/udp_discovery_service.dart';
import 'package:meshdrop/core/networking/ecosystem_sync_service.dart';
import 'package:meshdrop/core/networking/meshdrop_server.dart';
import 'package:meshdrop/core/networking/pairing_service.dart';
import 'package:meshdrop/core/networking/transfer_engine.dart';
import 'package:meshdrop/core/platform/platform_service.dart';
import 'package:meshdrop/core/productivity/productivity_service.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/security/secret_store.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/core/sync/offline_sync_service.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Persisted user-editable settings snapshot.
class AppSettingsState {
  const AppSettingsState({
    required this.deviceName,
    required this.themeMode,
    required this.saveDirectory,
    required this.discoveryVisible,
    required this.receiveEnabled,
    required this.onboardingCompleted,
    required this.serverPort,
  });

  final String deviceName;
  final ThemeMode themeMode;
  final String saveDirectory;
  final bool discoveryVisible;
  final bool receiveEnabled;
  final bool onboardingCompleted;
  final int serverPort;

  AppSettingsState copyWith({
    String? deviceName,
    ThemeMode? themeMode,
    String? saveDirectory,
    bool? discoveryVisible,
    bool? receiveEnabled,
    bool? onboardingCompleted,
    int? serverPort,
  }) {
    return AppSettingsState(
      deviceName: deviceName ?? this.deviceName,
      themeMode: themeMode ?? this.themeMode,
      saveDirectory: saveDirectory ?? this.saveDirectory,
      discoveryVisible: discoveryVisible ?? this.discoveryVisible,
      receiveEnabled: receiveEnabled ?? this.receiveEnabled,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      serverPort: serverPort ?? this.serverPort,
    );
  }
}

/// Holds initialized application services wired during [bootstrapMeshDrop].
class MeshDropContainer {
  MeshDropContainer({
    required this.config,
    required this.platformService,
    required this.database,
    required this.initialIdentity,
    required this.initialSettings,
    required this.pairingService,
    required this.transferEngine,
    required this.server,
    required this.discoveryService,
    required this.ecosystemService,
    required this.productivityService,
    required this.offlineSyncService,
    required this.localAiService,
  }) : _currentIdentity = initialIdentity,
       _currentSettings = initialSettings;

  final AppConfig config;
  final PlatformService platformService;
  final AppDatabase database;
  final LocalDeviceIdentity initialIdentity;
  final AppSettingsState initialSettings;
  final PairingService pairingService;
  final TransferEngine transferEngine;
  final MeshDropServer server;
  final UdpDiscoveryService discoveryService;
  final EcosystemSyncService ecosystemService;
  final ProductivityService productivityService;
  final OfflineSyncService offlineSyncService;
  final LocalAiService localAiService;

  LocalDeviceIdentity _currentIdentity;
  AppSettingsState _currentSettings;

  LocalDeviceIdentity get currentIdentity => _currentIdentity;
  AppSettingsState get currentSettings => _currentSettings;

  void syncRuntimeState(AppSettingsState settings) {
    _currentSettings = settings;
    _currentIdentity = _currentIdentity.copyWith(
      displayName: settings.deviceName,
    );
  }

  Future<void> dispose() async {
    await offlineSyncService.dispose();
    await productivityService.dispose();
    await ecosystemService.dispose();
    await discoveryService.dispose();
    await server.stop();
    await transferEngine.dispose();
    await pairingService.dispose();
    await database.close();
  }
}

/// Preference keys stored in Drift's `app_preferences` table.
class PrefKeys {
  PrefKeys._();

  static const String deviceName = 'device_name';
  static const String themeMode = 'theme_mode';
  static const String saveDirectory = 'save_directory';
  static const String discoveryVisible = 'discovery_visible';
  static const String receiveEnabled = 'receive_enabled';
  static const String onboardingCompleted = 'onboarding_completed';
  static const String serverPort = 'server_port';
}

/// Bootstraps storage, persistent cryptographic identity, embedded HTTPS server,
/// UDP multicast discovery, Phase 4/5 ecosystem sync, Phase 6/7 personal
/// companion & productivity, Phase 8 offline sync, and Phase 9 local AI.
Future<MeshDropContainer> bootstrapMeshDrop({
  required AppConfig config,
  bool startNetworking = true,
  AppDatabase? databaseOverride,
}) async {
  AppLogger.init();
  final log = AppLogger.of('Bootstrap');
  final platformService = PlatformService();

  final dataDir = await platformService.resolveDataDirectory(
    customDataDir: config.customDataDir,
  );
  final defaultSaveDir = await platformService.resolveDefaultSaveDirectory(
    customDataDir: config.customDataDir,
  );
  final database = databaseOverride ?? AppDatabase.forDirectory(dataDir);

  final prefs = await database.getAllPreferences();
  final defaultName = platformService.generateDefaultDeviceName();
  final deviceName = prefs[PrefKeys.deviceName] ?? defaultName;
  final saveDir = prefs[PrefKeys.saveDirectory] ?? defaultSaveDir;
  final discoveryVisible =
      (prefs[PrefKeys.discoveryVisible] ?? 'true') == 'true';
  final receiveEnabled = (prefs[PrefKeys.receiveEnabled] ?? 'true') == 'true';
  final onboardingCompleted =
      (prefs[PrefKeys.onboardingCompleted] ?? 'false') == 'true';
  final storedPort = int.tryParse(prefs[PrefKeys.serverPort] ?? '');
  final effectivePort =
      config.customPort ?? storedPort ?? ProtocolConstants.defaultServerPort;
  final themeMode = switch (prefs[PrefKeys.themeMode]) {
    'light' => ThemeMode.light,
    'system' => ThemeMode.system,
    _ => ThemeMode.dark,
  };

  final initialSettings = AppSettingsState(
    deviceName: deviceName,
    themeMode: themeMode,
    saveDirectory: saveDir,
    discoveryVisible: discoveryVisible,
    receiveEnabled: receiveEnabled,
    onboardingCompleted: onboardingCompleted,
    serverPort: effectivePort,
  );

  final fileSecretStore = IsolatedFileSecretStore(dataDir);
  final primarySecretStore = config.isIsolatedMode
      ? fileSecretStore
      : FlutterSecureSecretStore();
  final identityService = DeviceIdentityService(
    secretStore: primarySecretStore,
    fallbackSecretStore: config.isIsolatedMode ? null : fileSecretStore,
  );
  final identity = await identityService.loadOrCreate(displayName: deviceName);

  late final MeshDropContainer container;

  final pairingService = PairingService(
    database: database,
    getLocalIdentity: () => container.currentIdentity,
  );

  final transferEngine = DartTransferEngine(
    database: database,
    getLocalIdentity: () => container.currentIdentity,
    getSaveDirectory: () => container.currentSettings.saveDirectory,
    isReceiveEnabled: () => container.currentSettings.receiveEnabled,
  );

  final server = MeshDropServer(
    getLocalIdentity: () => container.currentIdentity,
    pairingService: pairingService,
    transferEngine: transferEngine,
  );

  final discoveryService = UdpDiscoveryService(
    getLocalIdentity: () => container.currentIdentity,
    getServerPort: () =>
        server.boundPort ?? container.currentSettings.serverPort,
    isVisible: () => container.currentSettings.discoveryVisible,
    platformService: platformService,
    multicastGroup: config.multicastGroup,
    discoveryPort: config.discoveryPort,
  );

  final ecosystemService = EcosystemSyncService(
    database: database,
    platformService: platformService,
    discoveryService: discoveryService,
    getLocalIdentity: () => container.currentIdentity,
  );

  final productivityService = ProductivityService(
    database: database,
    platformService: platformService,
    ecosystemService: ecosystemService,
  );

  final offlineSyncService = OfflineSyncService(
    database: database,
    discoveryService: discoveryService,
    getLocalIdentity: () => container.currentIdentity,
    onRemindersSynced: productivityService.rescheduleAllEnabledReminders,
  );

  final localAiService = LocalAiService(
    database: database,
    productivity: productivityService,
    ecosystem: ecosystemService,
    discovery: discoveryService,
    getLocalIdentity: () => container.currentIdentity,
  );

  server.attachEcosystemService(ecosystemService);
  server.attachOfflineSyncService(offlineSyncService);
  server.attachLocalAiService(localAiService);

  container = MeshDropContainer(
    config: config,
    platformService: platformService,
    database: database,
    initialIdentity: identity,
    initialSettings: initialSettings,
    pairingService: pairingService,
    transferEngine: transferEngine,
    server: server,
    discoveryService: discoveryService,
    ecosystemService: ecosystemService,
    productivityService: productivityService,
    offlineSyncService: offlineSyncService,
    localAiService: localAiService,
  );

  await productivityService.start(fallbackDisplayName: deviceName);
  await localAiService.init();

  if (startNetworking) {
    try {
      await server.start(port: effectivePort);
    } catch (e) {
      log.warning(
        'Port $effectivePort unavailable ($e); falling back to ephemeral port.',
      );
      await server.start(port: 0);
    }
    await discoveryService.start();
    await ecosystemService.start();
    await offlineSyncService.start();
  }

  return container;
}
