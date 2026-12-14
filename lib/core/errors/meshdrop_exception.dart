/// Base exception for all typed MeshDrop errors.
sealed class MeshDropException implements Exception {
  const MeshDropException(this.message, {this.code = 'unknown', this.cause});

  final String message;
  final String code;
  final Object? cause;

  @override
  String toString() => 'MeshDropException($code): $message';
}

/// Raised when a peer's presented TLS certificate fingerprint does not match
/// the expected or previously pinned fingerprint.
class PeerIdentityMismatchException extends MeshDropException {
  const PeerIdentityMismatchException({
    required this.expectedFingerprint,
    required this.actualFingerprint,
    String? message,
  }) : super(
         message ?? 'Peer certificate fingerprint mismatch. Connection aborted for security.',
         code: 'identity_mismatch',
       );

  final String expectedFingerprint;
  final String actualFingerprint;
}

/// Raised when a remote peer is not in the local trusted devices store.
class UntrustedPeerException extends MeshDropException {
  const UntrustedPeerException([
    super.message = 'Device is not trusted. Pair devices before transferring.',
  ]) : super(code: 'untrusted_peer');
}

/// Raised when pairing is rejected or times out.
class PairingException extends MeshDropException {
  const PairingException(
    super.message, {
    super.code = 'pairing_failed',
    super.cause,
  });
}

/// Raised when network connectivity or HTTP/TLS transport fails.
class NetworkTransportException extends MeshDropException {
  const NetworkTransportException(
    super.message, {
    super.code = 'network_error',
    super.cause,
  });
}

/// Raised when file integrity (SHA-256 or byte count) verification fails.
class IntegrityVerificationException extends MeshDropException {
  const IntegrityVerificationException(
    super.message, {
    super.code = 'integrity_mismatch',
  });
}

/// Raised when a transfer is explicitly cancelled by sender or receiver.
class TransferCancelledException extends MeshDropException {
  const TransferCancelledException([super.message = 'Transfer was cancelled.'])
    : super(code: 'cancelled');
}

/// Raised when a transfer offer is declined by the receiver.
class TransferRejectedException extends MeshDropException {
  const TransferRejectedException([
    super.message = 'Transfer was declined by the receiver.',
  ]) : super(code: 'transfer_rejected');
}

/// Raised when local filesystem or storage operations fail.
class StorageException extends MeshDropException {
  const StorageException(
    super.message, {
    super.code = 'storage_error',
    super.cause,
  });
}
