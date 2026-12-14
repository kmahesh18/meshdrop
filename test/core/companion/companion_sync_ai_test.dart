import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshdrop/app/bootstrap.dart';
import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/core/config/app_config.dart';
import 'package:meshdrop/core/home/home_widget_registry.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

void main() {
  group('Phase 6–9 Personal Companion, Productivity, Offline Sync & Local AI', () {
    test('HomeWidgetRegistry exposes all 14 widgets with independent phone/desktop defaults', () {
      expect(HomeWidgetRegistry.all.length, greaterThanOrEqualTo(14));
      final phone = HomeWidgetRegistry.defaultLayoutFor('phone');
      final desktop = HomeWidgetRegistry.defaultLayoutFor('desktop');
      expect(phone.formFactor, 'phone');
      expect(desktop.formFactor, 'desktop');
      expect(phone.id, isNot(desktop.id));
      expect(phone.widgets.any((w) => w.widgetType == 'step_count'), isTrue);
      expect(
        desktop.widgets.any((w) => w.widgetType == 'device_telemetry'),
        isTrue,
      );
    });

    test('Phase 7 Productivity CRUD, recurring tasks, habit streaks, and Phase 9 privacy guards', () async {
      final dir = await Directory.systemTemp.createTemp('meshdrop_p7_');
      final container = await bootstrapMeshDrop(
        config: AppConfig(customDataDir: dir.path, customPort: 0),
        startNetworking: false,
        databaseOverride: AppDatabase.inMemory(),
      );
      try {
        final prod = container.productivityService;
        final task = await prod.createTask(
          title: 'Submit OS lab',
          recurrenceRule: 'daily',
          dueAt: DateTime(2026, 12, 14, 9, 0),
        );
        await prod.toggleTaskCompleted(task);
        final allTasks = await container.database.getAllTasks(
          includeDeleted: false,
        );
        // Completing a daily recurring task spawns the next day's occurrence
        expect(allTasks.length, 2);
        expect(allTasks.where((t) => t.completed).length, 1);

        final habit = await prod.createHabit(title: 'Morning Run');
        final today = DateTime.now();
        await prod.toggleHabitForDate(habit, today);
        final savedHabit = (await container.database.getHabitById(habit.id))!;
        expect(savedHabit.currentStreak(today), 1);

        // Phase 9 Deterministic Engine & Health Privacy Guard (OFF by default!)
        final ai = container.localAiService;
        final healthReply = await ai.respond('how many steps today?');
        expect(healthReply.text.toLowerCase(), contains('excluded'));

        final taskReply = await ai.respond('add task Buy notebooks');
        expect(taskReply.proposedAction, isNotNull);
        expect(taskReply.proposedAction!.requiresConfirmation, isTrue);
        await ai.executeConfirmedAction(taskReply.proposedAction!);
        final afterAiTasks = await container.database.getAllTasks(
          includeDeleted: false,
        );
        expect(afterAiTasks.any((t) => t.title == 'Buy notebooks'), isTrue);
      } finally {
        await container.dispose();
        if (await dir.exists()) await dir.delete(recursive: true);
      }
    });

    test('Phase 8 Two-Peer Offline Sync: simultaneous offline edits, idempotency, tombstones & conflict resolution', () async {
      final dirA = await Directory.systemTemp.createTemp('meshdrop_sync_a_');
      final dirB = await Directory.systemTemp.createTemp('meshdrop_sync_b_');
      final peerA = await bootstrapMeshDrop(
        config: AppConfig(customDataDir: dirA.path, customPort: 0),
        startNetworking: false,
        databaseOverride: AppDatabase.inMemory(),
      );
      final peerB = await bootstrapMeshDrop(
        config: AppConfig(customDataDir: dirB.path, customPort: 0),
        startNetworking: false,
        databaseOverride: AppDatabase.inMemory(),
      );

      try {
        final portA = await peerA.server.start(
          port: 0,
          bindAddress: InternetAddress.loopbackIPv4,
        );
        final portB = await peerB.server.start(
          port: 0,
          bindAddress: InternetAddress.loopbackIPv4,
        );

        final idA = peerA.currentIdentity;
        final idB = peerB.currentIdentity;

        // Pair trust in both DBs
        final trustedB = TrustedPeer(
          deviceId: idB.deviceId,
          displayName: idB.displayName,
          platform: idB.platform,
          deviceType: idB.deviceType,
          certFingerprint: idB.fingerprint,
          certPem: idB.certPem,
          pairedAt: DateTime.now(),
          lastAddress: '127.0.0.1',
          lastPort: portB,
        );
        final trustedA = TrustedPeer(
          deviceId: idA.deviceId,
          displayName: idA.displayName,
          platform: idA.platform,
          deviceType: idA.deviceType,
          certFingerprint: idA.fingerprint,
          certPem: idA.certPem,
          pairedAt: DateTime.now(),
          lastAddress: '127.0.0.1',
          lastPort: portA,
        );
        await peerA.database.upsertTrustedDevice(trustedB);
        await peerB.database.upsertTrustedDevice(trustedA);

        // 1. Default permission is OFF -> sync exchange returns 0 applied / permission_denied
        await peerA.productivityService.createTask(title: 'Offline Task A');
        final deniedSummary = await peerA.offlineSyncService.syncWithPeer(
          peer: trustedB,
          address: '127.0.0.1',
          port: portB,
        );
        expect(deniedSummary.applied, 0);
        expect(
          (await peerB.database.getAllTasks(includeDeleted: false)).isEmpty,
          isTrue,
        );

        // 2. Grant opt-in productivity_sync_v1 on both peers
        await peerA.database.setPeerPermission(
          deviceId: idB.deviceId,
          capabilityId: CapabilityRegistry.productivitySyncV1,
          enabled: true,
        );
        await peerB.database.setPeerPermission(
          deviceId: idA.deviceId,
          capabilityId: CapabilityRegistry.productivitySyncV1,
          enabled: true,
        );

        // Simultaneous offline edits on both devices before reconnecting!
        await peerB.productivityService.createNote(
          title: 'Offline Note B',
          content: 'Written offline on phone',
        );
        final sharedTask = (await peerA.database.getAllTasks(
          includeDeleted: false,
        )).first;

        // Sync A <-> B
        await peerA.offlineSyncService.syncWithPeer(
          peer: trustedB,
          address: '127.0.0.1',
          port: portB,
        );
        // Run a second time to verify idempotency (zero duplicates!)
        await peerA.offlineSyncService.syncWithPeer(
          peer: trustedB,
          address: '127.0.0.1',
          port: portB,
        );

        final tasksOnB = await peerB.database.getAllTasks(
          includeDeleted: false,
        );
        final notesOnA = await peerA.database.getAllNotes(
          includeDeleted: false,
        );
        expect(tasksOnB.length, 1);
        expect(tasksOnB.first.id, sharedTask.id);
        expect(notesOnA.length, 1);
        expect(notesOnA.first.title, 'Offline Note B');

        // 3. Simultaneous conflicting offline edits to the SAME task version
        await peerA.productivityService.updateTask(
          sharedTask.copyWith(title: 'Edited on Laptop'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await peerB.productivityService.updateTask(
          tasksOnB.first.copyWith(title: 'Edited on Phone'),
        );

        final conflictRes = await peerA.offlineSyncService.syncWithPeer(
          peer: trustedB,
          address: '127.0.0.1',
          port: portB,
        );
        expect(conflictRes.conflicts, 1);

        // 4. Tombstone deletion propagates cleanly
        final latestOnA = (await peerA.database.getTaskById(sharedTask.id))!;
        await peerA.productivityService.deleteTask(latestOnA);
        await peerA.offlineSyncService.syncWithPeer(
          peer: trustedB,
          address: '127.0.0.1',
          port: portB,
        );
        expect(
          (await peerB.database.getAllTasks(includeDeleted: false)).isEmpty,
          isTrue,
        );
      } finally {
        await peerA.dispose();
        await peerB.dispose();
        if (await dirA.exists()) await dirA.delete(recursive: true);
        if (await dirB.exists()) await dirB.delete(recursive: true);
      }
    });
  });
}
