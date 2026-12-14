import 'package:flutter_test/flutter_test.dart';
import 'package:meshdrop/core/security/device_identity_service.dart';
import 'package:meshdrop/core/security/secret_store.dart';

void main() {
  group('DeviceIdentityService', () {
    test(
      'persists UUID, certificate, and fingerprint across reloads',
      () async {
        final store = MemorySecretStore();
        final service = DeviceIdentityService(secretStore: store);

        final first = await service.loadOrCreate(displayName: 'Alpha');
        expect(first.deviceId, isNotEmpty);
        expect(first.fingerprint.length, 64);
        expect(first.certPem, contains('BEGIN CERTIFICATE'));
        expect(first.privateKeyPem, contains('BEGIN EC PRIVATE KEY'));

        final second = await service.loadOrCreate(displayName: 'Alpha Renamed');
        expect(second.deviceId, first.deviceId);
        expect(second.fingerprint, first.fingerprint);
        expect(second.certPem, first.certPem);
        expect(second.displayName, 'Alpha Renamed');
      },
    );

    test('SAS code is 6 digits, deterministic, and symmetric across peers', () {
      const fpA =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      const fpB =
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

      final sasAB = DeviceIdentityService.computeSasCode(
        fingerprintA: fpA,
        fingerprintB: fpB,
        clientNonce: '11223344',
        serverNonce: '55667788',
      );
      final sasBA = DeviceIdentityService.computeSasCode(
        fingerprintA: fpB,
        fingerprintB: fpA,
        clientNonce: '11223344',
        serverNonce: '55667788',
      );

      expect(sasAB.length, 6);
      expect(int.tryParse(sasAB), isNotNull);
      expect(sasAB, sasBA);

      final sasDifferentNonce = DeviceIdentityService.computeSasCode(
        fingerprintA: fpA,
        fingerprintB: fpB,
        clientNonce: '99999999',
        serverNonce: '55667788',
      );
      expect(sasDifferentNonce, isNot(sasAB));
    });
  });
}
