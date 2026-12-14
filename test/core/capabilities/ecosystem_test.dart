import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/core/networking/dart_transfer_engine.dart';
import 'package:meshdrop/core/networking/discovery/udp_discovery_service.dart';
import 'package:meshdrop/core/networking/ecosystem_sync_service.dart';
import 'package:meshdrop/core/networking/meshdrop_server.dart';
import 'package:meshdrop/core/networking/pairing_service.dart';
import 'package:meshdrop/core/platform/platform_service.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/security/secret_store.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/core/telemetry/linux_telemetry_collector.dart';
import 'package:meshdrop/core/wellbeing/activity_merger.dart';
import 'package:meshdrop/shared/models/ecosystem_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Phase 4: CapabilityRegistry & Per-Device Permissions', () {
    test('separates availability from sensitive default authorizations', () {
      expect(
        CapabilityRegistry.defaultPermissionFor(
          CapabilityRegistry.deviceTelemetryV1,
        ),
        isTrue,
      );
      expect(
        CapabilityRegistry.defaultPermissionFor(
          CapabilityRegistry.digitalWellbeingV1,
        ),
        isFalse,
      );
      expect(
        CapabilityRegistry.defaultPermissionFor(
          CapabilityRegistry.healthStepsV1,
        ),
        isFalse,
      );

      final negotiated = CapabilityRegistry.negotiate(
        localCapabilities: [
          CapabilityRegistry.fileTransferV1,
          CapabilityRegistry.deviceTelemetryV1,
          CapabilityRegistry.digitalWellbeingV1,
        ],
        remoteCapabilities: [
          CapabilityRegistry.fileTransferV1,
          CapabilityRegistry.deviceTelemetryV1,
          CapabilityRegistry.healthStepsV1,
        ],
      );
      expect(negotiated, {
        CapabilityRegistry.fileTransferV1,
        CapabilityRegistry.deviceTelemetryV1,
      });
    });

    test(
      'persists per-device permissions and app categories in Drift v3',
      () async {
        final db = AppDatabase.inMemory();
        addTearDown(db.close);

        // Sensitive capabilities default to OFF
        expect(
          await db.isPeerPermissionEnabled(
            'peer-1',
            CapabilityRegistry.digitalWellbeingV1,
          ),
          isFalse,
        );
        expect(
          await db.isPeerPermissionEnabled(
            'peer-1',
            CapabilityRegistry.healthStepsV1,
          ),
          isFalse,
        );

        await db.setPeerPermission(
          deviceId: 'peer-1',
          capabilityId: CapabilityRegistry.digitalWellbeingV1,
          enabled: true,
        );
        expect(
          await db.isPeerPermissionEnabled(
            'peer-1',
            CapabilityRegistry.digitalWellbeingV1,
          ),
          isTrue,
        );

        await db.setAppCategory('com.android.chrome', 'Learning');
        final cats = await db.getAppCategories();
        expect(cats['com.android.chrome'], 'Learning');
      },
    );
  });

  group('Phase 5: Overlap-Aware ActivityIntervalMerger', () {
    test('deduplicates overlapping Linux + Android screen time intervals', () {
      // Laptop active: 10:00–11:00 (3600s)
      // Phone active:  10:30–11:30 (3600s)
      // Overlap:       10:30–11:00 (1800s) -> Merged total MUST be 5400s!
      const base = 1700000000000;
      const min30 = 30 * 60 * 1000;
      const hr1 = 60 * 60 * 1000;

      final linuxSnap = WellbeingSnapshot(
        deviceId: 'linux-1',
        deviceName: 'Vivobook',
        platform: DevicePlatform.linux,
        source: 'gnome_idle_monitor',
        permissionGranted: true,
        todayScreenTimeSeconds: 3600,
        unlockCount: 1,
        topApps: const [],
        weeklyTotals: const [],
        todayIntervals: const [
          ActiveInterval(startMs: base, endMs: base + hr1, deviceId: 'linux-1'),
        ],
        capturedAt: DateTime.now(),
      );

      final androidSnap = WellbeingSnapshot(
        deviceId: 'android-1',
        deviceName: 'Phone',
        platform: DevicePlatform.android,
        source: 'android_usage_stats',
        permissionGranted: true,
        todayScreenTimeSeconds: 3600,
        unlockCount: 5,
        topApps: const [],
        weeklyTotals: const [],
        todayIntervals: const [
          ActiveInterval(
            startMs: base + min30,
            endMs: base + hr1 + min30,
            deviceId: 'android-1',
          ),
        ],
        capturedAt: DateTime.now(),
      );

      final merged = ActivityIntervalMerger.mergeSnapshots([
        linuxSnap,
        androidSnap,
      ]);
      expect(merged.perDeviceSeconds['Vivobook'], 3600);
      expect(merged.perDeviceSeconds['Phone'], 3600);
      expect(merged.rawCombinedSeconds, 7200);
      expect(merged.overlapSeconds, 1800);
      expect(merged.mergedTotalSeconds, 5400);
      expect(merged.mergedIntervals.length, 1);
    });
  });

  group(
    'Phase 4: Real Linux Telemetry & Authenticated Peer Permission Gating',
    () {
      test(
        'LinuxTelemetryCollector reads real OS, RAM, storage, and uptime',
        () async {
          if (!Platform.isLinux) return;
          final idService = DeviceIdentityService(
            secretStore: MemorySecretStore(),
          );
          final identity = await idService.loadOrCreate(
            displayName: 'TestLinux',
          );
          final tel = await LinuxTelemetryCollector().collect(identity);

          expect(tel.osVersion, isNotEmpty);
          expect(tel.totalMemoryBytes, greaterThan(0));
          expect(tel.totalStorageBytes, greaterThan(0));
          expect(tel.uptimeSeconds, greaterThan(0));
        },
      );

      test('authenticated /telemetry succeeds while /wellbeing is denied until explicit opt-in', () async {
        final dbA = AppDatabase.inMemory();
        final dbB = AppDatabase.inMemory();
        final saveA = await Directory.systemTemp.createTemp('meshdrop_eco_a_');
        final saveB = await Directory.systemTemp.createTemp('meshdrop_eco_b_');

        final idA = await DeviceIdentityService(
          secretStore: MemorySecretStore(),
        ).loadOrCreate(displayName: 'AliceLinux');
        final idB = await DeviceIdentityService(
          secretStore: MemorySecretStore(),
        ).loadOrCreate(displayName: 'BobLinux');

        final pairA = PairingService(
          database: dbA,
          getLocalIdentity: () => idA,
        );
        final pairB = PairingService(
          database: dbB,
          getLocalIdentity: () => idB,
        );
        final engA = DartTransferEngine(
          database: dbA,
          getLocalIdentity: () => idA,
          getSaveDirectory: () => saveA.path,
          isReceiveEnabled: () => true,
        );
        final engB = DartTransferEngine(
          database: dbB,
          getLocalIdentity: () => idB,
          getSaveDirectory: () => saveB.path,
          isReceiveEnabled: () => true,
        );
        final discA = UdpDiscoveryService(
          getLocalIdentity: () => idA,
          getServerPort: () => 0,
          isVisible: () => false,
          platformService: PlatformService(),
        );
        final discB = UdpDiscoveryService(
          getLocalIdentity: () => idB,
          getServerPort: () => 0,
          isVisible: () => false,
          platformService: PlatformService(),
        );
        final ecoA = EcosystemSyncService(
          database: dbA,
          platformService: PlatformService(),
          discoveryService: discA,
          getLocalIdentity: () => idA,
        );
        final ecoB = EcosystemSyncService(
          database: dbB,
          platformService: PlatformService(),
          discoveryService: discB,
          getLocalIdentity: () => idB,
        );
        final srvB = MeshDropServer(
          getLocalIdentity: () => idB,
          pairingService: pairB,
          transferEngine: engB,
          ecosystemService: ecoB,
        );

        addTearDown(() async {
          await ecoA.dispose();
          await ecoB.dispose();
          await discA.dispose();
          await discB.dispose();
          await srvB.stop();
          await engA.dispose();
          await engB.dispose();
          await pairA.dispose();
          await pairB.dispose();
          await dbA.close();
          await dbB.close();
          if (await saveA.exists()) await saveA.delete(recursive: true);
          if (await saveB.exists()) await saveB.delete(recursive: true);
        });

        final portB = await srvB.start(
          port: 0,
          bindAddress: InternetAddress.loopbackIPv4,
        );

        // Pair Alice & Bob mutually with pinned certPem.
        await dbA.upsertTrustedDevice(
          TrustedPeer(
            deviceId: idB.deviceId,
            displayName: idB.displayName,
            platform: DevicePlatform.linux,
            deviceType: DeviceType.desktop,
            certFingerprint: idB.fingerprint,
            certPem: idB.certPem,
            pairedAt: DateTime.now(),
            lastAddress: '127.0.0.1',
            lastPort: portB,
          ),
        );
        await dbB.upsertTrustedDevice(
          TrustedPeer(
            deviceId: idA.deviceId,
            displayName: idA.displayName,
            platform: DevicePlatform.linux,
            deviceType: DeviceType.desktop,
            certFingerprint: idA.fingerprint,
            certPem: idA.certPem,
            pairedAt: DateTime.now(),
            lastAddress: '127.0.0.1',
            lastPort: 45873,
          ),
        );

        // First refresh: Telemetry allowed by default, Wellbeing DENIED by default!
        await ecoA.refreshAll();
        expect(ecoA.currentState.remoteTelemetry[idB.deviceId], isNotNull);
        expect(ecoA.currentState.remoteWellbeing[idB.deviceId], isNull);
        expect(
          ecoA.currentState.remotePermissionDenied[idB.deviceId],
          contains(CapabilityRegistry.digitalWellbeingV1),
        );

        // Bob explicitly opts in Digital Wellbeing sharing for Alice.
        await dbB.setPeerPermission(
          deviceId: idA.deviceId,
          capabilityId: CapabilityRegistry.digitalWellbeingV1,
          enabled: true,
        );

        await ecoA.refreshAll();
        expect(ecoA.currentState.remoteWellbeing[idB.deviceId], isNotNull);
      });
    },
  );
}
