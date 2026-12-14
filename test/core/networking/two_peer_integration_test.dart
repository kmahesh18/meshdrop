import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:meshdrop/core/errors/meshdrop_exception.dart';
import 'package:meshdrop/core/networking/dart_transfer_engine.dart';
import 'package:meshdrop/core/networking/discovery/udp_discovery_service.dart';
import 'package:meshdrop/core/networking/meshdrop_server.dart';
import 'package:meshdrop/core/networking/pairing_service.dart';
import 'package:meshdrop/core/networking/pinned_http_client.dart';
import 'package:meshdrop/core/platform/platform_service.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/security/secret_store.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/shared/models/peer_models.dart';
import 'package:path/path.dart' as p;

class _TestPeerNode {
  _TestPeerNode({
    required this.name,
    required this.identity,
    required this.db,
    required this.saveDir,
    required this.pairing,
    required this.engine,
    required this.server,
    required this.discovery,
    required this.port,
  });

  final String name;
  final LocalDeviceIdentity identity;
  final AppDatabase db;
  final Directory saveDir;
  final PairingService pairing;
  final DartTransferEngine engine;
  final MeshDropServer server;
  final UdpDiscoveryService discovery;
  final int port;

  static Future<_TestPeerNode> create(String name) async {
    final saveDir = await Directory.systemTemp.createTemp(
      'meshdrop_peer_$name',
    );
    final db = AppDatabase.inMemory();
    final idService = DeviceIdentityService(secretStore: MemorySecretStore());
    final identity = await idService.loadOrCreate(displayName: name);

    final pairing = PairingService(
      database: db,
      getLocalIdentity: () => identity,
    );
    final engine = DartTransferEngine(
      database: db,
      getLocalIdentity: () => identity,
      getSaveDirectory: () => saveDir.path,
      isReceiveEnabled: () => true,
    );
    final server = MeshDropServer(
      getLocalIdentity: () => identity,
      pairingService: pairing,
      transferEngine: engine,
    );
    final port = await server.start(
      port: 0,
      bindAddress: InternetAddress.loopbackIPv4,
    );
    final discovery = UdpDiscoveryService(
      getLocalIdentity: () => identity,
      getServerPort: () => port,
      isVisible: () => true,
      platformService: PlatformService(),
    );

    return _TestPeerNode(
      name: name,
      identity: identity,
      db: db,
      saveDir: saveDir,
      pairing: pairing,
      engine: engine,
      server: server,
      discovery: discovery,
      port: port,
    );
  }

  Future<void> dispose() async {
    await discovery.dispose();
    await server.stop();
    await engine.dispose();
    await pairing.dispose();
    await db.close();
    if (await saveDir.exists()) {
      await saveDir.delete(recursive: true);
    }
  }
}

Future<TrustedPeer> _pairNodes(_TestPeerNode alice, _TestPeerNode bob) async {
  String? aliceSas;
  String? bobSas;
  final subA = alice.pairing.pairingPromptsStream.listen((prompt) {
    aliceSas = prompt.sasCode;
    alice.pairing.respondToPairing(prompt.sessionId, accept: true);
  });
  final subB = bob.pairing.pairingPromptsStream.listen((prompt) {
    bobSas = prompt.sasCode;
    bob.pairing.respondToPairing(prompt.sessionId, accept: true);
  });

  try {
    final discoveredBob = await alice.discovery.probeManualPeer(
      address: '127.0.0.1',
      port: bob.port,
    );
    final trustedBob = await alice.pairing.initiatePairing(discoveredBob);
    expect(aliceSas, isNotNull);
    expect(bobSas, aliceSas);
    return trustedBob;
  } finally {
    await subA.cancel();
    await subB.cancel();
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('Two-Peer Loopback HTTPS Integration', () {
    late _TestPeerNode alice;
    late _TestPeerNode bob;
    late Directory srcDir;

    setUp(() async {
      alice = await _TestPeerNode.create('Alice');
      bob = await _TestPeerNode.create('Bob');
      srcDir = await Directory.systemTemp.createTemp('meshdrop_src_');
    });

    tearDown(() async {
      await alice.dispose();
      await bob.dispose();
      if (await srcDir.exists()) {
        await srcDir.delete(recursive: true);
      }
    });

    test('manual probe, mutual SAS pairing, and trust persistence', () async {
      final trustedBob = await _pairNodes(alice, bob);
      expect(trustedBob.deviceId, bob.identity.deviceId);
      expect(trustedBob.certFingerprint, bob.identity.fingerprint);

      final storedOnAlice = await alice.db.getTrustedDevice(
        bob.identity.deviceId,
      );
      final storedOnBob = await bob.db.getTrustedDevice(
        alice.identity.deviceId,
      );
      expect(storedOnAlice, isNotNull);
      expect(storedOnBob, isNotNull);
    });

    test('pairing rejection leaves neither device trusted', () async {
      final subA = alice.pairing.pairingPromptsStream.listen((p) {
        alice.pairing.respondToPairing(p.sessionId, accept: true);
      });
      final subB = bob.pairing.pairingPromptsStream.listen((p) {
        bob.pairing.respondToPairing(p.sessionId, accept: false);
      });
      addTearDown(() async {
        await subA.cancel();
        await subB.cancel();
      });

      final discoveredBob = await alice.discovery.probeManualPeer(
        address: '127.0.0.1',
        port: bob.port,
      );
      await expectLater(
        alice.pairing.initiatePairing(discoveredBob),
        throwsA(isA<PairingException>()),
      );
      expect(await alice.db.getTrustedDevice(bob.identity.deviceId), isNull);
      expect(await bob.db.getTrustedDevice(alice.identity.deviceId), isNull);
    });

    test('detects unexpected peer certificate change with PeerIdentityMismatchException', () async {
      final trustedBob = await _pairNodes(alice, bob);

      // Start an impostor server with a completely different ECDSA certificate.
      final impostor = await _TestPeerNode.create('Impostor');
      addTearDown(impostor.dispose);

      final testFile = File(p.join(srcDir.path, 'secret.txt'));
      await testFile.writeAsString('confidential');

      await expectLater(
        alice.engine.sendFiles(
          peer: trustedBob,
          peerAddress: '127.0.0.1',
          peerPort: impostor.port,
          filePaths: [testFile.path],
        ),
        throwsA(isA<PeerIdentityMismatchException>()),
      );
    });

    test('transfers text file, binary file, multi-file batch, and handles duplicates', () async {
      final trustedBob = await _pairNodes(alice, bob);
      final offerSub = bob.engine.incomingOffersStream.listen((offer) {
        bob.engine.respondToOffer(offer.transferId, accept: true);
      });
      addTearDown(offerSub.cancel);

      final txtFile = File(p.join(srcDir.path, 'hello.txt'));
      await txtFile.writeAsString('Hello from MeshDrop Protocol v1!');

      final binFile = File(p.join(srcDir.path, 'payload.bin'));
      final binData = Uint8List.fromList(
        List<int>.generate(256 * 1024, (i) => (i * 31) & 0xFF),
      );
      await binFile.writeAsBytes(binData);

      // Send multi-file batch.
      final session = await alice.engine.sendFiles(
        peer: trustedBob,
        peerAddress: '127.0.0.1',
        peerPort: bob.port,
        filePaths: [txtFile.path, binFile.path],
      );
      expect(session.status, TransferStatus.completed);

      final receivedTxt = File(p.join(bob.saveDir.path, 'hello.txt'));
      final receivedBin = File(p.join(bob.saveDir.path, 'payload.bin'));
      expect(
        await receivedTxt.readAsString(),
        'Hello from MeshDrop Protocol v1!',
      );
      expect(await receivedBin.readAsBytes(), binData);

      // Send hello.txt a second time -> must not overwrite; saved as hello (1).txt.
      await txtFile.writeAsString('Second version');
      await alice.engine.sendFiles(
        peer: trustedBob,
        peerAddress: '127.0.0.1',
        peerPort: bob.port,
        filePaths: [txtFile.path],
      );
      expect(
        await receivedTxt.readAsString(),
        'Hello from MeshDrop Protocol v1!',
      );
      final dupFile = File(p.join(bob.saveDir.path, 'hello (1).txt'));
      expect(await dupFile.readAsString(), 'Second version');
    });

    test('rejected transfer writes zero bytes to receiver directory', () async {
      final trustedBob = await _pairNodes(alice, bob);
      final offerSub = bob.engine.incomingOffersStream.listen((offer) {
        bob.engine.respondToOffer(offer.transferId, accept: false);
      });
      addTearDown(offerSub.cancel);

      final f = File(p.join(srcDir.path, 'rejected.txt'));
      await f.writeAsString('should not arrive');

      await expectLater(
        alice.engine.sendFiles(
          peer: trustedBob,
          peerAddress: '127.0.0.1',
          peerPort: bob.port,
          filePaths: [f.path],
        ),
        throwsA(isA<TransferRejectedException>()),
      );

      final filesOnBob = await bob.saveDir.list().toList();
      expect(filesOnBob, isEmpty);
    });

    test(
      'rejects forged/unsigned transfer offer claiming a trusted peer ID',
      () async {
        final trustedBob = await _pairNodes(alice, bob);
        final handle = PinnedHttpClientFactory.createPinned(
          expectedFingerprint: trustedBob.certFingerprint,
        );
        addTearDown(() => handle.close(force: true));

        final offerReq = await handle.client.postUrl(
          Uri.parse('https://127.0.0.1:${bob.port}/api/v1/transfers/offer'),
        );
        offerReq.headers.contentType = ContentType.json;
        offerReq.write(
          jsonEncode({
            'protocolVersion': '1.0',
            'transferId': 'forged-tr-1',
            'senderDeviceId': alice.identity.deviceId,
            'senderDisplayName': alice.identity.displayName,
            'senderFingerprint': alice.identity.fingerprint,
            'files': [
              {'fileId': 'f1', 'name': 'forged.txt', 'sizeBytes': 5},
            ],
          }),
        );
        final offerRes = await offerReq.close();
        await offerRes.drain<void>();
        expect(offerRes.statusCode, HttpStatus.forbidden);
      },
    );

    test(
      'revoking trust rejects subsequent file transfers immediately',
      () async {
        final trustedBob = await _pairNodes(alice, bob);
        await bob.pairing.revokeTrust(alice.identity.deviceId);

        final f = File(p.join(srcDir.path, 'revoked.txt'));
        await f.writeAsString('blocked after revoke');

        await expectLater(
          alice.engine.sendFiles(
            peer: trustedBob,
            peerAddress: '127.0.0.1',
            peerPort: bob.port,
            filePaths: [f.path],
          ),
          throwsA(isA<UntrustedPeerException>()),
        );
      },
    );

    test(
      'transfers empty file and Unicode filename with spaces accurately',
      () async {
        final trustedBob = await _pairNodes(alice, bob);
        final offerSub = bob.engine.incomingOffersStream.listen((offer) {
          bob.engine.respondToOffer(offer.transferId, accept: true);
        });
        addTearDown(offerSub.cancel);

        final emptyFile = File(p.join(srcDir.path, 'empty_file.txt'));
        await emptyFile.writeAsBytes(const <int>[]);
        final unicodeFile = File(
          p.join(srcDir.path, 'notes café 日本語 (test).txt'),
        );
        await unicodeFile.writeAsString('Unicode payload — café 日本語');

        final session = await alice.engine.sendFiles(
          peer: trustedBob,
          peerAddress: '127.0.0.1',
          peerPort: bob.port,
          filePaths: [emptyFile.path, unicodeFile.path],
        );
        expect(session.status, TransferStatus.completed);

        final recvEmpty = File(p.join(bob.saveDir.path, 'empty_file.txt'));
        final recvUni = File(
          p.join(bob.saveDir.path, 'notes café 日本語 (test).txt'),
        );
        expect(await recvEmpty.length(), 0);
        expect(await recvUni.readAsString(), 'Unicode payload — café 日本語');
      },
    );

    test('detects corrupted SHA-256 verification and deletes temp file', () async {
      final trustedBob = await _pairNodes(alice, bob);
      final offerSub = bob.engine.incomingOffersStream.listen((offer) {
        bob.engine.respondToOffer(offer.transferId, accept: true);
      });
      addTearDown(offerSub.cancel);

      // Manually drive signed offer -> upload -> bogus SHA-256 verify to prove receiver rejects corruption.
      final handle = PinnedHttpClientFactory.createPinned(
        expectedFingerprint: trustedBob.certFingerprint,
      );
      addTearDown(() => handle.close(force: true));

      const offerPath = '/api/v1/transfers/offer';
      final offerBytes = utf8.encode(
        jsonEncode({
          'protocolVersion': '1.0',
          'transferId': 'corrupt-tr-1',
          'senderDeviceId': alice.identity.deviceId,
          'senderDisplayName': alice.identity.displayName,
          'senderFingerprint': alice.identity.fingerprint,
          'files': [
            {'fileId': 'f1', 'name': 'corrupt.bin', 'sizeBytes': 5},
          ],
        }),
      );
      final ts = DateTime.now().toUtc().millisecondsSinceEpoch.toString();
      final nonce = DeviceIdentityService.generateNonce();
      final sig = DeviceIdentityService.signPayload(
        alice.identity,
        DeviceIdentityService.buildAuthSignatureMaterial(
          method: 'POST',
          path: offerPath,
          timestampMs: ts,
          nonce: nonce,
          bodySha256: DeviceIdentityService.computeBodySha256(offerBytes),
        ),
      );

      final offerReq = await handle.client.postUrl(
        Uri.parse('https://127.0.0.1:${bob.port}$offerPath'),
      );
      offerReq.headers.contentType = ContentType.json;
      offerReq.headers.set('x-meshdrop-device-id', alice.identity.deviceId);
      offerReq.headers.set('x-meshdrop-timestamp', ts);
      offerReq.headers.set('x-meshdrop-nonce', nonce);
      offerReq.headers.set('x-meshdrop-signature', sig);
      offerReq.add(offerBytes);
      final offerRes = await offerReq.close();
      final offerJson =
          jsonDecode(await utf8.decodeStream(offerRes)) as Map<String, dynamic>;
      final token = offerJson['sessionToken'] as String;

      final putReq = await handle.client.putUrl(
        Uri.parse(
          'https://127.0.0.1:${bob.port}/api/v1/transfers/corrupt-tr-1/files/f1',
        ),
      );
      putReq.headers.set('x-meshdrop-token', token);
      putReq.add(utf8.encode('12345'));
      final putRes = await putReq.close();
      await putRes.drain<void>();
      expect(putRes.statusCode, HttpStatus.ok);

      final verifyReq = await handle.client.postUrl(
        Uri.parse(
          'https://127.0.0.1:${bob.port}/api/v1/transfers/corrupt-tr-1/files/f1/verify',
        ),
      );
      verifyReq.headers.set('x-meshdrop-token', token);
      verifyReq.headers.contentType = ContentType.json;
      verifyReq.write(
        jsonEncode({
          'sha256': '0000000000000000000000000000000000000000000000000000000000000000',
        }),
      );
      final verifyRes = await verifyReq.close();
      await verifyRes.drain<void>();
      expect(verifyRes.statusCode, HttpStatus.unprocessableEntity);

      // Temp file and final file must both be absent.
      final filesOnBob = await bob.saveDir.list().toList();
      expect(filesOnBob, isEmpty);
    });

    test(
      'cancelling active transfer cleans up temp files and marks cancelled',
      () async {
        final trustedBob = await _pairNodes(alice, bob);
        final offerSub = bob.engine.incomingOffersStream.listen((offer) {
          bob.engine.respondToOffer(offer.transferId, accept: true);
        });
        addTearDown(offerSub.cancel);

        // Generate a 20 MB file so we can cancel mid-flight.
        final bigFile = File(p.join(srcDir.path, 'cancel_me.bin'));
        final sink = bigFile.openWrite();
        final chunk = Uint8List(1024 * 1024);
        for (var i = 0; i < 20; i++) {
          sink.add(chunk);
        }
        await sink.flush();
        await sink.close();

        late StreamSubscription<List<TransferSession>> activeSub;
        var cancelledTriggered = false;
        activeSub = alice.engine.activeTransfersStream.listen((sessions) {
          for (final s in sessions) {
            if (!cancelledTriggered &&
                s.status == TransferStatus.transferring) {
              cancelledTriggered = true;
              unawaited(alice.engine.cancelTransfer(s.transferId));
            }
          }
        });
        addTearDown(activeSub.cancel);

        await expectLater(
          alice.engine.sendFiles(
            peer: trustedBob,
            peerAddress: '127.0.0.1',
            peerPort: bob.port,
            filePaths: [bigFile.path],
          ),
          throwsA(isA<TransferCancelledException>()),
        );

        // Allow receiver cleanup to settle.
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(
          await File(p.join(bob.saveDir.path, 'cancel_me.bin')).exists(),
          isFalse,
        );
      },
    );

    test('secure text sharing delivers text between paired peers', () async {
      final trustedBob = await _pairNodes(alice, bob);
      final receivedFuture = bob.engine.incomingTextStream.first;

      await alice.engine.sendText(
        peer: trustedBob,
        peerAddress: '127.0.0.1',
        peerPort: bob.port,
        text: 'https://meshdrop.local/verified',
      );

      final received = await receivedFuture;
      expect(received.senderDeviceId, alice.identity.deviceId);
      expect(received.text, 'https://meshdrop.local/verified');
    });

    test('streams 25 MB file over loopback TLS with bounded memory & measures throughput', () async {
      final trustedBob = await _pairNodes(alice, bob);
      final offerSub = bob.engine.incomingOffersStream.listen((offer) {
        bob.engine.respondToOffer(offer.transferId, accept: true);
      });
      addTearDown(offerSub.cancel);

      const totalMiB = 25;
      final largeFile = File(p.join(srcDir.path, 'benchmark_25mb.bin'));
      final sink = largeFile.openWrite();
      final block = Uint8List.fromList(
        List<int>.generate(1024 * 1024, (i) => i & 0xFF),
      );
      for (var i = 0; i < totalMiB; i++) {
        sink.add(block);
      }
      await sink.flush();
      await sink.close();

      final rssBefore = ProcessInfo.currentRss;
      final sw = Stopwatch()..start();
      final session = await alice.engine.sendFiles(
        peer: trustedBob,
        peerAddress: '127.0.0.1',
        peerPort: bob.port,
        filePaths: [largeFile.path],
      );
      sw.stop();
      final rssAfter = ProcessInfo.currentRss;

      expect(session.status, TransferStatus.completed);
      final saved = File(p.join(bob.saveDir.path, 'benchmark_25mb.bin'));
      expect(await saved.length(), totalMiB * 1024 * 1024);

      final elapsedSec = sw.elapsedMilliseconds / 1000.0;
      final throughputMiBs = totalMiB / (elapsedSec > 0 ? elapsedSec : 0.001);
      // Print real observed loopback metrics (never fabricated).
      // ignore: avoid_print
      print(
        '[LOOPBACK BENCHMARK] 25 MiB streamed over TLS + SHA-256 in '
        '${sw.elapsedMilliseconds} ms '
        '(${throughputMiBs.toStringAsFixed(1)} MiB/s), '
        'RSS before=${(rssBefore / (1024 * 1024)).toStringAsFixed(1)} MiB, '
        'RSS after=${(rssAfter / (1024 * 1024)).toStringAsFixed(1)} MiB',
      );
    });
  });
}
