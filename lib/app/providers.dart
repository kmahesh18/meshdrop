import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meshdrop/app/bootstrap.dart';
import 'package:meshdrop/core/ai/local_ai_service.dart';
import 'package:meshdrop/core/networking/discovery/udp_discovery_service.dart';
import 'package:meshdrop/core/networking/ecosystem_sync_service.dart';
import 'package:meshdrop/core/networking/pairing_service.dart';
import 'package:meshdrop/core/networking/transfer_engine.dart';
import 'package:meshdrop/core/platform/platform_service.dart';
import 'package:meshdrop/core/productivity/productivity_service.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/core/sync/offline_sync_service.dart';
import 'package:meshdrop/shared/models/companion_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Overridden at startup inside [ProviderScope] with the bootstrapped container.
final meshDropContainerProvider = Provider<MeshDropContainer>((ref) {
  throw UnimplementedError('meshDropContainerProvider must be overridden.');
});

final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => ref.watch(meshDropContainerProvider).database,
);

final platformServiceProvider = Provider<PlatformService>(
  (ref) => ref.watch(meshDropContainerProvider).platformService,
);

final discoveryServiceProvider = Provider<UdpDiscoveryService>(
  (ref) => ref.watch(meshDropContainerProvider).discoveryService,
);

final pairingServiceProvider = Provider<PairingService>(
  (ref) => ref.watch(meshDropContainerProvider).pairingService,
);

final transferEngineProvider = Provider<TransferEngine>(
  (ref) => ref.watch(meshDropContainerProvider).transferEngine,
);

final ecosystemServiceProvider = Provider<EcosystemSyncService>(
  (ref) => ref.watch(meshDropContainerProvider).ecosystemService,
);

final productivityServiceProvider = Provider<ProductivityService>(
  (ref) => ref.watch(meshDropContainerProvider).productivityService,
);

final offlineSyncServiceProvider = Provider<OfflineSyncService>(
  (ref) => ref.watch(meshDropContainerProvider).offlineSyncService,
);

final localAiServiceProvider = Provider<LocalAiService>(
  (ref) => ref.watch(meshDropContainerProvider).localAiService,
);

final discoveryStateProvider = StreamProvider<DiscoveryState>((ref) async* {
  final service = ref.watch(discoveryServiceProvider);
  yield service.currentState;
  yield* service.stateStream;
});

final ecosystemStateProvider = StreamProvider<EcosystemState>((ref) async* {
  final service = ref.watch(ecosystemServiceProvider);
  yield service.currentState;
  yield* service.stateStream;
});

final userProfileProvider = StreamProvider<UserProfileModel>((ref) async* {
  final service = ref.watch(productivityServiceProvider);
  yield service.currentProfile;
  yield* service.profileStream;
});

final homeLayoutsProvider =
    StreamProvider.family<List<HomeLayoutModel>, String>((ref, formFactor) {
      return ref.watch(appDatabaseProvider).watchHomeLayouts(formFactor);
    });

final tasksProvider = StreamProvider<List<TaskItem>>((ref) {
  return ref.watch(appDatabaseProvider).watchTasks();
});

final goalsProvider = StreamProvider<List<GoalItem>>((ref) {
  return ref.watch(appDatabaseProvider).watchGoals();
});

final habitsProvider = StreamProvider<List<HabitItem>>((ref) {
  return ref.watch(appDatabaseProvider).watchHabits();
});

final notesProvider = StreamProvider<List<NoteItem>>((ref) {
  return ref.watch(appDatabaseProvider).watchNotes();
});

final countdownsProvider = StreamProvider<List<CountdownModel>>((ref) {
  return ref.watch(appDatabaseProvider).watchCountdowns();
});

final remindersProvider = StreamProvider<List<ReminderItem>>((ref) {
  return ref.watch(appDatabaseProvider).watchReminders();
});

final syncPeerStatesProvider = StreamProvider<List<SyncPeerState>>((ref) {
  return ref.watch(appDatabaseProvider).watchSyncPeerStates();
});

final syncConflictsProvider = StreamProvider<List<SyncConflictItem>>((ref) {
  return ref.watch(appDatabaseProvider).watchOpenSyncConflicts();
});

final aiMemoriesProvider = StreamProvider<List<AiMemory>>((ref) {
  return ref.watch(appDatabaseProvider).watchAiMemories();
});

final trustedDevicesProvider = StreamProvider<List<TrustedPeer>>((ref) {
  return ref.watch(appDatabaseProvider).watchTrustedDevices();
});

final peerPermissionsProvider =
    StreamProvider.family<Map<String, bool>, String>((ref, deviceId) {
      return ref.watch(appDatabaseProvider).watchPeerPermissions(deviceId);
    });

final appCategoriesProvider = StreamProvider<Map<String, String>>((ref) {
  return ref.watch(appDatabaseProvider).watchAppCategories();
});

final activeTransfersProvider = StreamProvider<List<TransferSession>>((
  ref,
) async* {
  final engine = ref.watch(transferEngineProvider);
  yield engine.activeTransfers;
  yield* engine.activeTransfersStream;
});

final transferHistoryProvider = StreamProvider<List<TransferSession>>((ref) {
  return ref.watch(appDatabaseProvider).watchTransferHistory();
});

class ReceivedTextsNotifier extends Notifier<List<IncomingTextMessage>> {
  @override
  List<IncomingTextMessage> build() {
    final engine = ref.watch(transferEngineProvider);
    final sub = engine.incomingTextStream.listen((message) {
      state = <IncomingTextMessage>[message, ...state].take(20).toList();
    });
    ref.onDispose(sub.cancel);
    return const <IncomingTextMessage>[];
  }

  void dismiss(String messageId) {
    state = state.where((m) => m.messageId != messageId).toList();
  }
}

final receivedTextsProvider =
    NotifierProvider<ReceivedTextsNotifier, List<IncomingTextMessage>>(
      ReceivedTextsNotifier.new,
    );
