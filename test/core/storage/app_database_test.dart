import 'package:flutter_test/flutter_test.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.inMemory();
  });

  tearDown(() async {
    await db.close();
  });

  test('persists and updates application preferences', () async {
    await db.setPreference('device_name', 'Vivobook');
    await db.setPreference('theme_mode', 'dark');
    expect(await db.getPreference('device_name'), 'Vivobook');
    expect(await db.getPreference('theme_mode'), 'dark');

    await db.setPreference('device_name', 'Vivobook S15');
    expect(await db.getPreference('device_name'), 'Vivobook S15');
  });

  test('persists, queries, and revokes trusted devices', () async {
    final peer = TrustedPeer(
      deviceId: 'peer-1',
      displayName: 'Android Phone',
      platform: DevicePlatform.android,
      deviceType: DeviceType.phone,
      certFingerprint:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      pairedAt: DateTime.now(),
      lastAddress: '192.168.1.50',
      lastPort: 45873,
    );

    await db.upsertTrustedDevice(peer);
    final loaded = await db.getTrustedDevice('peer-1');
    expect(loaded, isNotNull);
    expect(loaded!.displayName, 'Android Phone');
    expect(loaded.certFingerprint, peer.certFingerprint);

    await db.removeTrustedDevice('peer-1');
    expect(await db.getTrustedDevice('peer-1'), isNull);
  });

  test('persists and clears transfer history with file items', () async {
    final session = TransferSession(
      transferId: 'tr-100',
      direction: TransferDirection.receive,
      peerDeviceId: 'peer-1',
      peerDisplayName: 'Android Phone',
      status: TransferStatus.completed,
      startedAt: DateTime.now(),
      completedAt: DateTime.now(),
      bytesTransferred: 2048,
      saveDirectory: '/tmp/meshdrop',
      files: const [
        TransferFileItem(
          fileId: 'f1',
          name: 'notes.txt',
          sizeBytes: 2048,
          savedPath: '/tmp/meshdrop/notes.txt',
          sha256: 'deadbeef',
          status: TransferStatus.completed,
        ),
      ],
    );

    await db.saveTransferSession(session);
    final list = await db.watchTransferHistory().first;
    expect(list.length, 1);
    expect(list.first.files.length, 1);
    expect(list.first.files.first.name, 'notes.txt');

    await db.clearTransferHistory();
    final empty = await db.watchTransferHistory().first;
    expect(empty, isEmpty);
  });
}
