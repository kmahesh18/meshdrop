import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meshdrop/core/utils/file_utils.dart';
import 'package:meshdrop/shared/models/peer_models.dart';
import 'package:path/path.dart' as p;

void main() {
  group('FileUtils.sanitizeFilename', () {
    test('blocks path traversal and strips directory segments', () {
      expect(FileUtils.sanitizeFilename('../../etc/passwd'), 'passwd');
      expect(
        FileUtils.sanitizeFilename(r'C:\Users\victim\..\..\evil.exe'),
        'evil.exe',
      );
      expect(FileUtils.sanitizeFilename('...'), 'unnamed_file');
      expect(FileUtils.sanitizeFilename('   '), 'unnamed_file');
    });

    test('sanitizes control characters and Windows reserved names', () {
      expect(FileUtils.sanitizeFilename('file\x00name.txt'), 'file_name.txt');
      expect(FileUtils.sanitizeFilename('CON.txt'), '_CON.txt');
      expect(FileUtils.sanitizeFilename('nul'), '_nul');
    });
  });

  group('FileUtils.resolveUniquePath', () {
    test('numbers duplicate filenames without overwriting', () async {
      final tempDir = await Directory.systemTemp.createTemp('meshdrop_uniq_');
      addTearDown(() => tempDir.delete(recursive: true));

      final first = await FileUtils.resolveUniquePath(tempDir.path, 'doc.pdf');
      expect(p.basename(first), 'doc.pdf');
      await File(first).writeAsString('v1');

      final second = await FileUtils.resolveUniquePath(tempDir.path, 'doc.pdf');
      expect(p.basename(second), 'doc (1).pdf');
      await File(second).writeAsString('v2');

      final third = await FileUtils.resolveUniquePath(tempDir.path, 'doc.pdf');
      expect(p.basename(third), 'doc (2).pdf');
    });
  });

  group('Formatting & progress calculations', () {
    test('formats bytes, speed, and ETA accurately', () {
      expect(FileUtils.formatBytes(512), '512 B');
      expect(FileUtils.formatBytes(1536), '1.5 KB');
      expect(FileUtils.formatBytes(10 * 1024 * 1024), '10.0 MB');
      expect(FileUtils.formatSpeed(2 * 1024 * 1024), '2.0 MB/s');
      expect(FileUtils.formatEta(const Duration(seconds: 45)), '45s');
      expect(FileUtils.formatEta(const Duration(seconds: 125)), '2m 5s');
    });

    test('TransferSession calculates progress and ETA', () {
      final session = TransferSession(
        transferId: 't1',
        direction: TransferDirection.send,
        peerDeviceId: 'p1',
        peerDisplayName: 'Bob',
        files: const [
          TransferFileItem(fileId: 'f1', name: 'a.bin', sizeBytes: 1000),
          TransferFileItem(fileId: 'f2', name: 'b.bin', sizeBytes: 1000),
        ],
        status: TransferStatus.transferring,
        startedAt: DateTime.now(),
        bytesTransferred: 1000,
        bytesPerSecond: 250,
      );

      expect(session.totalBytes, 2000);
      expect(session.progress, closeTo(0.5, 0.001));
      expect(session.estimatedTimeRemaining, const Duration(seconds: 4));
    });
  });
}
