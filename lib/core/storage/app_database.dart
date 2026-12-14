import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/shared/models/companion_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

part 'app_database.g.dart';

/// Persisted cryptographically paired peers.
class TrustedDevices extends Table {
  TextColumn get deviceId => text()();
  TextColumn get displayName => text()();
  TextColumn get platform => text()();
  TextColumn get deviceType => text()();
  TextColumn get certFingerprint => text()();
  TextColumn get certPem => text().nullable()();
  TextColumn get lastAddress => text().nullable()();
  IntColumn get lastPort => integer().nullable()();
  DateTimeColumn get pairedAt => dateTime()();
  DateTimeColumn get lastSeenAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {deviceId};
}

/// Persisted file transfer sessions (history).
class TransferRecords extends Table {
  TextColumn get transferId => text()();
  TextColumn get direction => text()(); // 'send' | 'receive'
  TextColumn get peerDeviceId => text()();
  TextColumn get peerDisplayName => text()();
  TextColumn get status => text()();
  IntColumn get totalBytes => integer()();
  IntColumn get bytesTransferred => integer()();
  TextColumn get saveDirectory => text().nullable()();
  TextColumn get errorMessage => text().nullable()();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {transferId};
}

/// Individual files belonging to a transfer session.
class TransferFileRecords extends Table {
  TextColumn get id => text()(); // '$transferId:$fileId'
  TextColumn get transferId => text()();
  TextColumn get fileId => text()();
  TextColumn get fileName => text()();
  IntColumn get sizeBytes => integer()();
  TextColumn get mimeType => text().nullable()();
  TextColumn get savedPath => text().nullable()();
  TextColumn get sha256 => text().nullable()();
  TextColumn get status => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Simple key-value application preferences (never stores private keys).
class AppPreferences extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// Reserved for resumable chunk-based transfers.
class TransferCheckpoints extends Table {
  TextColumn get transferId => text()();
  TextColumn get fileId => text()();
  IntColumn get chunkIndex => integer()();
  IntColumn get chunkSize => integer()();
  TextColumn get chunkSha256 => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {transferId, fileId, chunkIndex};
}

/// Phase 4: Per-device granular capability permissions.
class PeerPermissions extends Table {
  TextColumn get deviceId => text()();
  TextColumn get capabilityId => text()();
  BoolColumn get enabled => boolean()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {deviceId, capabilityId};
}

/// Phase 5: Persisted daily digital wellbeing snapshots.
class ActivitySnapshots extends Table {
  TextColumn get deviceId => text()();
  TextColumn get dateIso => text()(); // YYYY-MM-DD
  TextColumn get deviceName => text()();
  TextColumn get source => text()();
  IntColumn get totalSeconds => integer()();
  IntColumn get unlockCount => integer().withDefault(const Constant(0))();
  TextColumn get payloadJson => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {deviceId, dateIso};
}

/// Phase 5: Persisted daily health/step metrics.
class HealthRecords extends Table {
  TextColumn get deviceId => text()();
  TextColumn get dateIso => text()(); // YYYY-MM-DD
  TextColumn get deviceName => text()();
  TextColumn get source => text()();
  IntColumn get steps => integer()();
  RealColumn get distanceMeters => real().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {deviceId, dateIso};
}

/// Phase 5: User-defined application categories for Digital Wellbeing analytics.
class AppCategories extends Table {
  TextColumn get packageName => text()();
  TextColumn get category => text()();

  @override
  Set<Column<Object>> get primaryKey => {packageName};
}

// ============================================================================
// Phase 6–9 Tables (Drift Schema v4 — non-destructive upgrade from v3)
// ============================================================================

/// Phase 6: Named homepage widget layouts (independent per formFactor).
class HomeLayouts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get formFactor => text()(); // 'phone' | 'desktop'
  BoolColumn get isActive => boolean().withDefault(const Constant(false))();
  TextColumn get widgetsJson => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Phase 7: Local-first tasks & subtasks with stable UUID, version & tombstone.
class ProductivityTasks extends Table {
  TextColumn get id => text()();
  TextColumn get parentTaskId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  TextColumn get project => text().withDefault(const Constant('Personal'))();
  TextColumn get category => text().withDefault(const Constant('General'))();
  IntColumn get priority => integer().withDefault(const Constant(1))();
  TextColumn get labelsJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get dueAt => dateTime().nullable()();
  TextColumn get recurrenceRule => text().withDefault(const Constant('none'))();
  DateTimeColumn get reminderAt => dateTime().nullable()();
  BoolColumn get completed => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Phase 7: Local-first numeric/duration/boolean goals with auto-sources.
class ProductivityGoals extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get goalType => text().withDefault(const Constant('numeric'))();
  TextColumn get limitMode => text().withDefault(const Constant('minimum'))();
  RealColumn get targetValue => real()();
  RealColumn get currentValue => real().withDefault(const Constant(0.0))();
  TextColumn get unit => text().withDefault(const Constant(''))();
  TextColumn get recurrence => text().withDefault(const Constant('daily'))();
  DateTimeColumn get deadlineAt => dateTime().nullable()();
  TextColumn get autoSource => text().withDefault(const Constant('manual'))();
  TextColumn get milestonesJson => text().withDefault(const Constant('[]'))();
  TextColumn get historyJson => text().withDefault(const Constant('{}'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Phase 7: Local-first daily/weekly habits with completion calendar & streaks.
class ProductivityHabits extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get scheduleType => text().withDefault(const Constant('daily'))();
  TextColumn get weekdaysJson =>
      text().withDefault(const Constant('[1,2,3,4,5,6,7]'))();
  TextColumn get reminderTime => text().nullable()();
  TextColumn get completionsJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Phase 7: Markdown notes, quick notes, pinned notes, and personal journal.
class ProductivityNotes extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get content => text().withDefault(const Constant(''))();
  TextColumn get noteType => text().withDefault(const Constant('note'))();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  TextColumn get journalDateIso => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Phase 6/7: Countdown targets synced across authorized devices.
class CountdownItems extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  DateTimeColumn get targetAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Phase 7: Local scheduled notifications with snooze, recurrence & categories.
class LocalReminders extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get body => text().withDefault(const Constant(''))();
  TextColumn get category => text().withDefault(const Constant('general'))();
  DateTimeColumn get scheduledAt => dateTime()();
  TextColumn get timezoneName => text().withDefault(const Constant('local'))();
  DateTimeColumn get snoozedUntil => dateTime().nullable()();
  TextColumn get recurrenceRule => text().withDefault(const Constant('none'))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get deviceOnly => boolean().withDefault(const Constant(false))();
  DateTimeColumn get lastFiredAt => dateTime().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Phase 8: Transactional outbox for offline-first peer-to-peer sync.
class SyncOutbox extends Table {
  TextColumn get opId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get payloadJson => text()();
  IntColumn get recordVersion => integer()();
  IntColumn get updatedAtMs => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {opId};
}

/// Phase 8: Per-peer incremental sync cursors & last sync status.
class SyncPeerStates extends Table {
  TextColumn get peerDeviceId => text()();
  IntColumn get lastSentAtMs => integer().withDefault(const Constant(0))();
  IntColumn get lastReceivedAtMs => integer().withDefault(const Constant(0))();
  TextColumn get lastStatus => text().withDefault(const Constant('idle'))();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {peerDeviceId};
}

/// Phase 8: Recorded concurrent offline-edit conflicts for user review.
class SyncConflicts extends Table {
  TextColumn get id => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get peerDeviceId => text()();
  TextColumn get localJson => text()();
  TextColumn get remoteJson => text()();
  DateTimeColumn get detectedAt => dateTime()();
  BoolColumn get resolved => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Phase 9: User-controlled local AI personal memory entries.
class AiMemories extends Table {
  TextColumn get id => text()();
  TextColumn get content => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    TrustedDevices,
    TransferRecords,
    TransferFileRecords,
    AppPreferences,
    TransferCheckpoints,
    PeerPermissions,
    ActivitySnapshots,
    HealthRecords,
    AppCategories,
    HomeLayouts,
    ProductivityTasks,
    ProductivityGoals,
    ProductivityHabits,
    ProductivityNotes,
    CountdownItems,
    LocalReminders,
    SyncOutbox,
    SyncPeerStates,
    SyncConflicts,
    AiMemories,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  static const _uuid = Uuid();

  factory AppDatabase.forDirectory(String directoryPath) {
    final file = File(p.join(directoryPath, 'meshdrop.sqlite'));
    return AppDatabase(NativeDatabase.createInBackground(file));
  }

  factory AppDatabase.inMemory() => AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(trustedDevices, trustedDevices.certPem);
      }
      if (from < 3) {
        await m.createTable(peerPermissions);
        await m.createTable(activitySnapshots);
        await m.createTable(healthRecords);
        await m.createTable(appCategories);
      }
      if (from < 4) {
        await m.createTable(homeLayouts);
        await m.createTable(productivityTasks);
        await m.createTable(productivityGoals);
        await m.createTable(productivityHabits);
        await m.createTable(productivityNotes);
        await m.createTable(countdownItems);
        await m.createTable(localReminders);
        await m.createTable(syncOutbox);
        await m.createTable(syncPeerStates);
        await m.createTable(syncConflicts);
        await m.createTable(aiMemories);
      }
    },
  );

  // ---------------------------------------------------------------------------
  // Preferences
  // ---------------------------------------------------------------------------

  Future<String?> getPreference(String key) async {
    final row = await (select(
      appPreferences,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setPreference(String key, String value) async {
    await into(appPreferences).insertOnConflictUpdate(
      AppPreferencesCompanion(key: Value(key), value: Value(value)),
    );
  }

  Future<Map<String, String>> getAllPreferences() async {
    final rows = await select(appPreferences).get();
    return {for (final r in rows) r.key: r.value};
  }

  // ---------------------------------------------------------------------------
  // Trusted Devices & Per-Device Permissions (Phase 4)
  // ---------------------------------------------------------------------------

  Stream<List<TrustedPeer>> watchTrustedDevices() {
    return (select(trustedDevices)
          ..orderBy([(t) => OrderingTerm.desc(t.pairedAt)]))
        .watch()
        .map((rows) => rows.map(_rowToTrustedPeer).toList());
  }

  Future<List<TrustedPeer>> getTrustedDevices() async {
    final rows = await (select(
      trustedDevices,
    )..orderBy([(t) => OrderingTerm.desc(t.pairedAt)])).get();
    return rows.map(_rowToTrustedPeer).toList();
  }

  Future<TrustedPeer?> getTrustedDevice(String deviceId) async {
    final row = await (select(
      trustedDevices,
    )..where((t) => t.deviceId.equals(deviceId))).getSingleOrNull();
    return row == null ? null : _rowToTrustedPeer(row);
  }

  Future<void> upsertTrustedDevice(TrustedPeer peer) async {
    await into(trustedDevices).insertOnConflictUpdate(
      TrustedDevicesCompanion(
        deviceId: Value(peer.deviceId),
        displayName: Value(peer.displayName),
        platform: Value(peer.platform.name),
        deviceType: Value(peer.deviceType.name),
        certFingerprint: Value(peer.certFingerprint.toLowerCase()),
        certPem: Value(peer.certPem),
        lastAddress: Value(peer.lastAddress),
        lastPort: Value(peer.lastPort),
        pairedAt: Value(peer.pairedAt),
        lastSeenAt: Value(peer.lastSeenAt),
      ),
    );
  }

  Future<void> updateTrustedDeviceEndpoint(
    String deviceId,
    String address,
    int port,
  ) async {
    await (update(
      trustedDevices,
    )..where((t) => t.deviceId.equals(deviceId))).write(
      TrustedDevicesCompanion(
        lastAddress: Value(address),
        lastPort: Value(port),
        lastSeenAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> removeTrustedDevice(String deviceId) async {
    await transaction(() async {
      await (delete(
        peerPermissions,
      )..where((t) => t.deviceId.equals(deviceId))).go();
      await (delete(
        trustedDevices,
      )..where((t) => t.deviceId.equals(deviceId))).go();
    });
  }

  Future<bool> isPeerPermissionEnabled(
    String deviceId,
    String capabilityId,
  ) async {
    final row =
        await (select(peerPermissions)..where(
              (t) =>
                  t.deviceId.equals(deviceId) &
                  t.capabilityId.equals(capabilityId),
            ))
            .getSingleOrNull();
    if (row != null) return row.enabled;
    return CapabilityRegistry.defaultPermissionFor(capabilityId);
  }

  Future<void> setPeerPermission({
    required String deviceId,
    required String capabilityId,
    required bool enabled,
  }) async {
    await into(peerPermissions).insertOnConflictUpdate(
      PeerPermissionsCompanion(
        deviceId: Value(deviceId),
        capabilityId: Value(capabilityId),
        enabled: Value(enabled),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Stream<Map<String, bool>> watchPeerPermissions(String deviceId) {
    return (select(
      peerPermissions,
    )..where((t) => t.deviceId.equals(deviceId))).watch().map((rows) {
      final result = <String, bool>{
        for (final cap in CapabilityRegistry.toggleablePermissions)
          cap.id: cap.defaultAuthorized,
      };
      for (final row in rows) {
        result[row.capabilityId] = row.enabled;
      }
      return result;
    });
  }

  TrustedPeer _rowToTrustedPeer(TrustedDevice row) {
    return TrustedPeer(
      deviceId: row.deviceId,
      displayName: row.displayName,
      platform: DevicePlatform.fromWire(row.platform),
      deviceType: DeviceType.fromWire(row.deviceType),
      certFingerprint: row.certFingerprint,
      certPem: row.certPem,
      pairedAt: row.pairedAt,
      lastAddress: row.lastAddress,
      lastPort: row.lastPort,
      lastSeenAt: row.lastSeenAt,
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 5: Digital Wellbeing & Health Persistence
  // ---------------------------------------------------------------------------

  Future<void> saveActivitySnapshot({
    required String deviceId,
    required String dateIso,
    required String deviceName,
    required String source,
    required int totalSeconds,
    required int unlockCount,
    required String payloadJson,
  }) async {
    await into(activitySnapshots).insertOnConflictUpdate(
      ActivitySnapshotsCompanion(
        deviceId: Value(deviceId),
        dateIso: Value(dateIso),
        deviceName: Value(deviceName),
        source: Value(source),
        totalSeconds: Value(totalSeconds),
        unlockCount: Value(unlockCount),
        payloadJson: Value(payloadJson),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> saveHealthRecord({
    required String deviceId,
    required String dateIso,
    required String deviceName,
    required String source,
    required int steps,
    double? distanceMeters,
  }) async {
    await into(healthRecords).insertOnConflictUpdate(
      HealthRecordsCompanion(
        deviceId: Value(deviceId),
        dateIso: Value(dateIso),
        deviceName: Value(deviceName),
        source: Value(source),
        steps: Value(steps),
        distanceMeters: Value(distanceMeters),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<Map<String, String>> getAppCategories() async {
    final rows = await select(appCategories).get();
    return {for (final r in rows) r.packageName: r.category};
  }

  Stream<Map<String, String>> watchAppCategories() {
    return select(appCategories)
        .watch()
        .map((rows) => {for (final r in rows) r.packageName: r.category});
  }

  Future<void> setAppCategory(String packageName, String category) async {
    await into(appCategories).insertOnConflictUpdate(
      AppCategoriesCompanion(
        packageName: Value(packageName),
        category: Value(category),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 6: Personalized Home Layouts
  // ---------------------------------------------------------------------------

  Stream<List<HomeLayoutModel>> watchHomeLayouts(String formFactor) {
    return (select(homeLayouts)
          ..where((t) => t.formFactor.equals(formFactor))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch()
        .map((rows) => rows.map(_rowToHomeLayout).toList());
  }

  Future<List<HomeLayoutModel>> getHomeLayouts(String formFactor) async {
    final rows =
        await (select(homeLayouts)
              ..where((t) => t.formFactor.equals(formFactor))
              ..orderBy([(t) => OrderingTerm.asc(t.name)]))
            .get();
    return rows.map(_rowToHomeLayout).toList();
  }

  Future<void> saveHomeLayout(HomeLayoutModel layout) async {
    await transaction(() async {
      if (layout.isActive) {
        await (update(homeLayouts)
              ..where((t) => t.formFactor.equals(layout.formFactor)))
            .write(const HomeLayoutsCompanion(isActive: Value(false)));
      }
      await into(homeLayouts).insertOnConflictUpdate(
        HomeLayoutsCompanion(
          id: Value(layout.id),
          name: Value(layout.name),
          formFactor: Value(layout.formFactor),
          isActive: Value(layout.isActive),
          widgetsJson: Value(layout.encodeWidgets()),
          updatedAt: Value(layout.updatedAt),
        ),
      );
    });
  }

  Future<void> deleteHomeLayout(String layoutId) async {
    await (delete(homeLayouts)..where((t) => t.id.equals(layoutId))).go();
  }

  HomeLayoutModel _rowToHomeLayout(HomeLayout row) {
    return HomeLayoutModel(
      id: row.id,
      name: row.name,
      formFactor: row.formFactor,
      isActive: row.isActive,
      widgets: HomeLayoutModel.decodeWidgets(row.widgetsJson),
      updatedAt: row.updatedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 7: Productivity CRUD + Phase 8 Transactional Outbox
  // ---------------------------------------------------------------------------

  Future<void> _enqueueOutbox({
    required String entityType,
    required String entityId,
    required String payloadJson,
    required int recordVersion,
    required DateTime updatedAt,
    required bool deleted,
  }) async {
    await into(syncOutbox).insert(
      SyncOutboxCompanion(
        opId: Value(_uuid.v4()),
        entityType: Value(entityType),
        entityId: Value(entityId),
        payloadJson: Value(payloadJson),
        recordVersion: Value(recordVersion),
        updatedAtMs: Value(updatedAt.toUtc().millisecondsSinceEpoch),
        deleted: Value(deleted),
        retryCount: const Value(0),
        createdAt: Value(DateTime.now()),
      ),
    );
  }

  // --- Tasks ---

  Stream<List<TaskItem>> watchTasks({bool includeDeleted = false}) {
    final query = select(productivityTasks)
      ..orderBy([
        (t) => OrderingTerm.asc(t.completed),
        (t) => OrderingTerm.desc(t.priority),
        (t) => OrderingTerm.asc(t.dueAt),
      ]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    return query.watch().map((rows) => rows.map(_rowToTask).toList());
  }

  Future<List<TaskItem>> getAllTasks({bool includeDeleted = true}) async {
    final query = select(productivityTasks);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_rowToTask).toList();
  }

  Future<TaskItem?> getTaskById(String id) async {
    final row = await (select(
      productivityTasks,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _rowToTask(row);
  }

  Future<void> upsertTask(TaskItem task, {bool recordOutbox = true}) async {
    await transaction(() async {
      await into(productivityTasks).insertOnConflictUpdate(
        ProductivityTasksCompanion(
          id: Value(task.id),
          parentTaskId: Value(task.parentTaskId),
          title: Value(task.title),
          notes: Value(task.notes),
          project: Value(task.project),
          category: Value(task.category),
          priority: Value(task.priority),
          labelsJson: Value(jsonEncode(task.labels)),
          dueAt: Value(task.dueAt),
          recurrenceRule: Value(task.recurrenceRule),
          reminderAt: Value(task.reminderAt),
          completed: Value(task.completed),
          completedAt: Value(task.completedAt),
          createdAt: Value(task.createdAt),
          updatedAt: Value(task.updatedAt),
          version: Value(task.version),
          deletedAt: Value(task.deletedAt),
        ),
      );
      if (recordOutbox) {
        await _enqueueOutbox(
          entityType: 'task',
          entityId: task.id,
          payloadJson: jsonEncode(task.toJson()),
          recordVersion: task.version,
          updatedAt: task.updatedAt,
          deleted: task.isDeleted,
        );
      }
    });
  }

  TaskItem _rowToTask(ProductivityTask row) {
    List<String> labels = const [];
    try {
      labels = (jsonDecode(row.labelsJson) as List)
          .map((e) => e.toString())
          .toList();
    } catch (_) {}
    return TaskItem(
      id: row.id,
      parentTaskId: row.parentTaskId,
      title: row.title,
      notes: row.notes,
      project: row.project,
      category: row.category,
      priority: row.priority,
      labels: labels,
      dueAt: row.dueAt,
      recurrenceRule: row.recurrenceRule,
      reminderAt: row.reminderAt,
      completed: row.completed,
      completedAt: row.completedAt,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      version: row.version,
      deletedAt: row.deletedAt,
    );
  }

  // --- Goals ---

  Stream<List<GoalItem>> watchGoals({bool includeDeleted = false}) {
    final query = select(productivityGoals)
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    return query.watch().map((rows) => rows.map(_rowToGoal).toList());
  }

  Future<List<GoalItem>> getAllGoals({bool includeDeleted = true}) async {
    final query = select(productivityGoals);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_rowToGoal).toList();
  }

  Future<GoalItem?> getGoalById(String id) async {
    final row = await (select(
      productivityGoals,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _rowToGoal(row);
  }

  Future<void> upsertGoal(GoalItem goal, {bool recordOutbox = true}) async {
    await transaction(() async {
      await into(productivityGoals).insertOnConflictUpdate(
        ProductivityGoalsCompanion(
          id: Value(goal.id),
          title: Value(goal.title),
          goalType: Value(goal.goalType),
          limitMode: Value(goal.limitMode),
          targetValue: Value(goal.targetValue),
          currentValue: Value(goal.currentValue),
          unit: Value(goal.unit),
          recurrence: Value(goal.recurrence),
          deadlineAt: Value(goal.deadlineAt),
          autoSource: Value(goal.autoSource),
          milestonesJson: Value(jsonEncode(goal.milestones)),
          historyJson: Value(jsonEncode(goal.history)),
          createdAt: Value(goal.createdAt),
          updatedAt: Value(goal.updatedAt),
          version: Value(goal.version),
          deletedAt: Value(goal.deletedAt),
        ),
      );
      if (recordOutbox) {
        await _enqueueOutbox(
          entityType: 'goal',
          entityId: goal.id,
          payloadJson: jsonEncode(goal.toJson()),
          recordVersion: goal.version,
          updatedAt: goal.updatedAt,
          deleted: goal.isDeleted,
        );
      }
    });
  }

  GoalItem _rowToGoal(ProductivityGoal row) {
    List<double> milestones = const [];
    Map<String, double> history = const {};
    try {
      milestones = (jsonDecode(row.milestonesJson) as List)
          .whereType<num>()
          .map((n) => n.toDouble())
          .toList();
    } catch (_) {}
    try {
      final raw = jsonDecode(row.historyJson) as Map<String, dynamic>;
      history = {
        for (final e in raw.entries)
          if (e.value is num) e.key: (e.value as num).toDouble(),
      };
    } catch (_) {}
    return GoalItem(
      id: row.id,
      title: row.title,
      goalType: row.goalType,
      limitMode: row.limitMode,
      targetValue: row.targetValue,
      currentValue: row.currentValue,
      unit: row.unit,
      recurrence: row.recurrence,
      deadlineAt: row.deadlineAt,
      autoSource: row.autoSource,
      milestones: milestones,
      history: history,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      version: row.version,
      deletedAt: row.deletedAt,
    );
  }

  // --- Habits ---

  Stream<List<HabitItem>> watchHabits({bool includeDeleted = false}) {
    final query = select(productivityHabits)
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    return query.watch().map((rows) => rows.map(_rowToHabit).toList());
  }

  Future<List<HabitItem>> getAllHabits({bool includeDeleted = true}) async {
    final query = select(productivityHabits);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_rowToHabit).toList();
  }

  Future<HabitItem?> getHabitById(String id) async {
    final row = await (select(
      productivityHabits,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _rowToHabit(row);
  }

  Future<void> upsertHabit(HabitItem habit, {bool recordOutbox = true}) async {
    await transaction(() async {
      await into(productivityHabits).insertOnConflictUpdate(
        ProductivityHabitsCompanion(
          id: Value(habit.id),
          title: Value(habit.title),
          scheduleType: Value(habit.scheduleType),
          weekdaysJson: Value(jsonEncode(habit.weekdays)),
          reminderTime: Value(habit.reminderTime),
          completionsJson: Value(jsonEncode(habit.completedDatesIso)),
          createdAt: Value(habit.createdAt),
          updatedAt: Value(habit.updatedAt),
          version: Value(habit.version),
          deletedAt: Value(habit.deletedAt),
        ),
      );
      if (recordOutbox) {
        await _enqueueOutbox(
          entityType: 'habit',
          entityId: habit.id,
          payloadJson: jsonEncode(habit.toJson()),
          recordVersion: habit.version,
          updatedAt: habit.updatedAt,
          deleted: habit.isDeleted,
        );
      }
    });
  }

  HabitItem _rowToHabit(ProductivityHabit row) {
    List<int> weekdays = const [1, 2, 3, 4, 5, 6, 7];
    List<String> completions = const [];
    try {
      weekdays = (jsonDecode(row.weekdaysJson) as List)
          .whereType<num>()
          .map((n) => n.toInt())
          .toList();
    } catch (_) {}
    try {
      completions = (jsonDecode(row.completionsJson) as List)
          .map((e) => e.toString())
          .toList();
    } catch (_) {}
    return HabitItem(
      id: row.id,
      title: row.title,
      scheduleType: row.scheduleType,
      weekdays: weekdays,
      reminderTime: row.reminderTime,
      completedDatesIso: completions,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      version: row.version,
      deletedAt: row.deletedAt,
    );
  }

  // --- Notes & Journal ---

  Stream<List<NoteItem>> watchNotes({bool includeDeleted = false}) {
    final query = select(productivityNotes)
      ..orderBy([
        (t) => OrderingTerm.desc(t.pinned),
        (t) => OrderingTerm.desc(t.updatedAt),
      ]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    return query.watch().map((rows) => rows.map(_rowToNote).toList());
  }

  Future<List<NoteItem>> getAllNotes({bool includeDeleted = true}) async {
    final query = select(productivityNotes);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_rowToNote).toList();
  }

  Future<NoteItem?> getNoteById(String id) async {
    final row = await (select(
      productivityNotes,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _rowToNote(row);
  }

  Future<void> upsertNote(NoteItem note, {bool recordOutbox = true}) async {
    await transaction(() async {
      await into(productivityNotes).insertOnConflictUpdate(
        ProductivityNotesCompanion(
          id: Value(note.id),
          title: Value(note.title),
          content: Value(note.content),
          noteType: Value(note.noteType),
          pinned: Value(note.pinned),
          tagsJson: Value(jsonEncode(note.tags)),
          journalDateIso: Value(note.journalDateIso),
          createdAt: Value(note.createdAt),
          updatedAt: Value(note.updatedAt),
          version: Value(note.version),
          deletedAt: Value(note.deletedAt),
        ),
      );
      if (recordOutbox) {
        await _enqueueOutbox(
          entityType: 'note',
          entityId: note.id,
          payloadJson: jsonEncode(note.toJson()),
          recordVersion: note.version,
          updatedAt: note.updatedAt,
          deleted: note.isDeleted,
        );
      }
    });
  }

  NoteItem _rowToNote(ProductivityNote row) {
    List<String> tags = const [];
    try {
      tags = (jsonDecode(row.tagsJson) as List)
          .map((e) => e.toString())
          .toList();
    } catch (_) {}
    return NoteItem(
      id: row.id,
      title: row.title,
      content: row.content,
      noteType: row.noteType,
      pinned: row.pinned,
      tags: tags,
      journalDateIso: row.journalDateIso,
      createdAt: row.createdAt,
      updatedAt: row.updatedAt,
      version: row.version,
      deletedAt: row.deletedAt,
    );
  }

  // --- Countdowns ---

  Stream<List<CountdownModel>> watchCountdowns({bool includeDeleted = false}) {
    final query = select(countdownItems)
      ..orderBy([(t) => OrderingTerm.asc(t.targetAt)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    return query.watch().map((rows) => rows.map(_rowToCountdown).toList());
  }

  Future<List<CountdownModel>> getAllCountdowns({
    bool includeDeleted = true,
  }) async {
    final query = select(countdownItems);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_rowToCountdown).toList();
  }

  Future<CountdownModel?> getCountdownById(String id) async {
    final row = await (select(
      countdownItems,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _rowToCountdown(row);
  }

  Future<void> upsertCountdown(
    CountdownModel item, {
    bool recordOutbox = true,
  }) async {
    await transaction(() async {
      await into(countdownItems).insertOnConflictUpdate(
        CountdownItemsCompanion(
          id: Value(item.id),
          title: Value(item.title),
          targetAt: Value(item.targetAt),
          updatedAt: Value(item.updatedAt),
          version: Value(item.version),
          deletedAt: Value(item.deletedAt),
        ),
      );
      if (recordOutbox) {
        await _enqueueOutbox(
          entityType: 'countdown',
          entityId: item.id,
          payloadJson: jsonEncode(item.toJson()),
          recordVersion: item.version,
          updatedAt: item.updatedAt,
          deleted: item.isDeleted,
        );
      }
    });
  }

  CountdownModel _rowToCountdown(CountdownItem row) {
    return CountdownModel(
      id: row.id,
      title: row.title,
      targetAt: row.targetAt,
      updatedAt: row.updatedAt,
      version: row.version,
      deletedAt: row.deletedAt,
    );
  }

  // --- Reminders ---

  Stream<List<ReminderItem>> watchReminders({bool includeDeleted = false}) {
    final query = select(localReminders)
      ..orderBy([(t) => OrderingTerm.asc(t.scheduledAt)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    return query.watch().map((rows) => rows.map(_rowToReminder).toList());
  }

  Future<List<ReminderItem>> getAllReminders({
    bool includeDeleted = true,
  }) async {
    final query = select(localReminders);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_rowToReminder).toList();
  }

  Future<ReminderItem?> getReminderById(String id) async {
    final row = await (select(
      localReminders,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _rowToReminder(row);
  }

  Future<void> upsertReminder(
    ReminderItem item, {
    bool recordOutbox = true,
  }) async {
    await transaction(() async {
      await into(localReminders).insertOnConflictUpdate(
        LocalRemindersCompanion(
          id: Value(item.id),
          title: Value(item.title),
          body: Value(item.body),
          category: Value(item.category),
          scheduledAt: Value(item.scheduledAt),
          timezoneName: Value(item.timezoneName),
          snoozedUntil: Value(item.snoozedUntil),
          recurrenceRule: Value(item.recurrenceRule),
          enabled: Value(item.enabled),
          deviceOnly: Value(item.deviceOnly),
          lastFiredAt: Value(item.lastFiredAt),
          updatedAt: Value(item.updatedAt),
          version: Value(item.version),
          deletedAt: Value(item.deletedAt),
        ),
      );
      if (recordOutbox && !item.deviceOnly) {
        await _enqueueOutbox(
          entityType: 'reminder',
          entityId: item.id,
          payloadJson: jsonEncode(item.toJson()),
          recordVersion: item.version,
          updatedAt: item.updatedAt,
          deleted: item.isDeleted,
        );
      }
    });
  }

  ReminderItem _rowToReminder(LocalReminder row) {
    return ReminderItem(
      id: row.id,
      title: row.title,
      body: row.body,
      category: row.category,
      scheduledAt: row.scheduledAt,
      timezoneName: row.timezoneName,
      snoozedUntil: row.snoozedUntil,
      recurrenceRule: row.recurrenceRule,
      enabled: row.enabled,
      deviceOnly: row.deviceOnly,
      lastFiredAt: row.lastFiredAt,
      updatedAt: row.updatedAt,
      version: row.version,
      deletedAt: row.deletedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 8: Offline Sync Outbox, Peer Cursors & Conflicts
  // ---------------------------------------------------------------------------

  Future<List<SyncOutboxData>> getPendingOutboxSince(int sinceMs) async {
    return (select(syncOutbox)
          ..where((t) => t.updatedAtMs.isBiggerThanValue(sinceMs))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAtMs)]))
        .get();
  }

  Future<SyncPeerState?> getSyncPeerState(String peerDeviceId) async {
    return (select(
      syncPeerStates,
    )..where((t) => t.peerDeviceId.equals(peerDeviceId))).getSingleOrNull();
  }

  Stream<List<SyncPeerState>> watchSyncPeerStates() =>
      select(syncPeerStates).watch();

  Future<void> upsertSyncPeerState({
    required String peerDeviceId,
    required int lastSentAtMs,
    required int lastReceivedAtMs,
    required String lastStatus,
    DateTime? lastSyncedAt,
  }) async {
    await into(syncPeerStates).insertOnConflictUpdate(
      SyncPeerStatesCompanion(
        peerDeviceId: Value(peerDeviceId),
        lastSentAtMs: Value(lastSentAtMs),
        lastReceivedAtMs: Value(lastReceivedAtMs),
        lastStatus: Value(lastStatus),
        lastSyncedAt: Value(lastSyncedAt ?? DateTime.now()),
      ),
    );
  }

  Future<void> recordSyncConflict({
    required String entityType,
    required String entityId,
    required String peerDeviceId,
    required String localJson,
    required String remoteJson,
  }) async {
    await into(syncConflicts).insert(
      SyncConflictsCompanion(
        id: Value(_uuid.v4()),
        entityType: Value(entityType),
        entityId: Value(entityId),
        peerDeviceId: Value(peerDeviceId),
        localJson: Value(localJson),
        remoteJson: Value(remoteJson),
        detectedAt: Value(DateTime.now()),
        resolved: const Value(false),
      ),
    );
  }

  Stream<List<SyncConflictItem>> watchOpenSyncConflicts() {
    return (select(syncConflicts)
          ..where((t) => t.resolved.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.detectedAt)]))
        .watch()
        .map(
          (rows) => rows
              .map(
                (r) => SyncConflictItem(
                  id: r.id,
                  entityType: r.entityType,
                  entityId: r.entityId,
                  peerDeviceId: r.peerDeviceId,
                  localJson: r.localJson,
                  remoteJson: r.remoteJson,
                  detectedAt: r.detectedAt,
                  resolved: r.resolved,
                ),
              )
              .toList(),
        );
  }

  Future<void> markConflictResolved(String conflictId) async {
    await (update(syncConflicts)..where((t) => t.id.equals(conflictId))).write(
      const SyncConflictsCompanion(resolved: Value(true)),
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 9: User-Controlled Local AI Personal Memory
  // ---------------------------------------------------------------------------

  Stream<List<AiMemory>> watchAiMemories() => (select(
    aiMemories,
  )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).watch();

  Future<List<AiMemory>> getAiMemories() => (select(
    aiMemories,
  )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).get();

  Future<void> addAiMemory(String content) async {
    final clean = content.trim();
    if (clean.isEmpty) return;
    await into(aiMemories).insert(
      AiMemoriesCompanion(
        id: Value(_uuid.v4()),
        content: Value(clean),
        createdAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> deleteAiMemory(String id) async {
    await (delete(aiMemories)..where((t) => t.id.equals(id))).go();
  }

  // ---------------------------------------------------------------------------
  // Transfer History
  // ---------------------------------------------------------------------------

  Future<void> saveTransferSession(TransferSession session) async {
    await transaction(() async {
      await into(transferRecords).insertOnConflictUpdate(
        TransferRecordsCompanion(
          transferId: Value(session.transferId),
          direction: Value(session.direction.name),
          peerDeviceId: Value(session.peerDeviceId),
          peerDisplayName: Value(session.peerDisplayName),
          status: Value(session.status.name),
          totalBytes: Value(session.totalBytes),
          bytesTransferred: Value(session.bytesTransferred),
          saveDirectory: Value(session.saveDirectory),
          errorMessage: Value(session.errorMessage),
          startedAt: Value(session.startedAt),
          completedAt: Value(session.completedAt),
        ),
      );

      for (final file in session.files) {
        await into(transferFileRecords).insertOnConflictUpdate(
          TransferFileRecordsCompanion(
            id: Value('${session.transferId}:${file.fileId}'),
            transferId: Value(session.transferId),
            fileId: Value(file.fileId),
            fileName: Value(file.name),
            sizeBytes: Value(file.sizeBytes),
            mimeType: Value(file.mimeType),
            savedPath: Value(file.savedPath),
            sha256: Value(file.sha256),
            status: Value(file.status.name),
          ),
        );
      }
    });
  }

  Stream<List<TransferSession>> watchTransferHistory() {
    return (select(transferRecords)
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .watch()
        .asyncMap((records) async {
          final result = <TransferSession>[];
          for (final rec in records) {
            final fileRows = await (select(
              transferFileRecords,
            )..where((t) => t.transferId.equals(rec.transferId))).get();
            result.add(
              TransferSession(
                transferId: rec.transferId,
                direction: TransferDirection.fromString(rec.direction),
                peerDeviceId: rec.peerDeviceId,
                peerDisplayName: rec.peerDisplayName,
                status: TransferStatus.fromString(rec.status),
                startedAt: rec.startedAt,
                completedAt: rec.completedAt,
                bytesTransferred: rec.bytesTransferred,
                saveDirectory: rec.saveDirectory,
                errorMessage: rec.errorMessage,
                files: fileRows
                    .map(
                      (f) => TransferFileItem(
                        fileId: f.fileId,
                        name: f.fileName,
                        sizeBytes: f.sizeBytes,
                        mimeType: f.mimeType,
                        savedPath: f.savedPath,
                        sha256: f.sha256,
                        status: TransferStatus.fromString(f.status),
                      ),
                    )
                    .toList(),
              ),
            );
          }
          return result;
        });
  }

  Future<void> clearTransferHistory() async {
    await transaction(() async {
      await delete(transferFileRecords).go();
      await delete(transferRecords).go();
    });
  }
}
