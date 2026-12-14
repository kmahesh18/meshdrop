import 'package:meshdrop/shared/models/peer_models.dart';

/// Replaceable transfer engine contract.
///
/// Phase 3 provides [DartTransferEngine] using streamed `dart:io` HTTPS I/O.
/// Phase 4 can swap in a Rust + Tokio engine via `flutter_rust_bridge`
/// implementing this exact interface without rewriting UI or Riverpod state.
abstract class TransferEngine {
  /// Live stream of active and recently updated transfer sessions.
  Stream<List<TransferSession>> get activeTransfersStream;

  /// Current snapshot of active transfer sessions.
  List<TransferSession> get activeTransfers;

  /// Stream of pending incoming file transfer offers awaiting user decision.
  Stream<IncomingTransferOffer> get incomingOffersStream;

  /// Stream of incoming text snippets received from trusted peers.
  Stream<IncomingTextMessage> get incomingTextStream;

  /// Sends one or more local files to a trusted peer at [peerAddress]:[peerPort].
  ///
  /// Enforces strict TLS certificate pinning against [peer.certFingerprint],
  /// negotiates receiver approval before streaming any bytes, streams files
  /// with bounded memory, and verifies SHA-256 integrity.
  Future<TransferSession> sendFiles({
    required TrustedPeer peer,
    required String peerAddress,
    required int peerPort,
    required List<String> filePaths,
  });

  /// Sends a text snippet securely to a trusted peer.
  Future<void> sendText({
    required TrustedPeer peer,
    required String peerAddress,
    required int peerPort,
    required String text,
  });

  /// Responds to a pending incoming transfer offer (accept or reject).
  void respondToOffer(String transferId, {required bool accept});

  /// Cancels an active outgoing or incoming transfer and cleans up temp files.
  Future<void> cancelTransfer(String transferId);

  /// Releases streams and active resources.
  Future<void> dispose();
}
