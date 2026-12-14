import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/utils/file_utils.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/components/status_components.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Resolves the best active (address, port) for a [TrustedPeer] using live
/// discovery first and falling back to the last known address.
(String, int)? resolvePeerEndpoint(
  TrustedPeer peer,
  List<DiscoveredPeer> discovered,
) {
  for (final d in discovered) {
    if (d.deviceId == peer.deviceId) {
      return (d.address, d.port);
    }
  }
  if (peer.lastAddress != null && peer.lastPort != null) {
    return (peer.lastAddress!, peer.lastPort!);
  }
  return null;
}

/// Picks one or more files using the OS picker and sends them to [peer].
Future<void> pickAndSendFilesToPeer({
  required BuildContext context,
  required WidgetRef ref,
  required TrustedPeer peer,
  List<String>? presetPaths,
}) async {
  final discovery = ref.read(discoveryStateProvider).value;
  final endpoint = resolvePeerEndpoint(
    peer,
    discovery?.peers ?? const <DiscoveredPeer>[],
  );
  if (endpoint == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${peer.displayName} is currently offline or unreachable on this network.',
          ),
        ),
      );
    }
    return;
  }

  List<String> paths;
  if (presetPaths != null && presetPaths.isNotEmpty) {
    paths = presetPaths;
  } else {
    final picked = await FilePicker.pickFiles(
      dialogTitle: 'Select files to send',
    );
    paths = picked.map((f) => f.path).whereType<String>().toList();
  }
  if (paths.isEmpty) return;

  try {
    await ref
        .read(transferEngineProvider)
        .sendFiles(
          peer: peer,
          peerAddress: endpoint.$1,
          peerPort: endpoint.$2,
          filePaths: paths,
        );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sent ${paths.length} file${paths.length == 1 ? '' : 's'} to ${peer.displayName}.',
          ),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Transfer failed: $e')));
    }
  }
}

/// Liquid-glass modal dialog prompting receiver to explicitly Accept or Reject
/// an incoming file transfer offer.
///
/// Uses [Dialog] + [SingleChildScrollView] + [Column] (never a [ListView]
/// inside an [AlertDialog]) so Flutter intrinsic layout never fails.
class IncomingTransferDialog extends StatelessWidget {
  const IncomingTransferDialog({
    super.key,
    required this.offer,
    required this.onDecision,
  });

  final IncomingTransferOffer offer;
  final void Function(bool accept) onDecision;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: LiquidGlassSurface(
          padding: const EdgeInsets.all(24),
          borderRadius: 24,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const LiquidGlassIconBadge(
                    icon: Icons.downloading_rounded,
                    size: 48,
                    iconSize: 24,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Incoming Transfer',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'From ${offer.senderDisplayName}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${offer.files.length} file${offer.files.length == 1 ? '' : 's'} • '
                '${FileUtils.formatBytes(offer.totalBytes)}',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 190),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.colorScheme.outline),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < offer.files.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.insert_drive_file_outlined,
                                size: 17,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  offer.files[i].name,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                FileUtils.formatBytes(offer.files[i].sizeBytes),
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Save to: ${offer.saveDirectory}',
                style: theme.textTheme.bodySmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        onDecision(false);
                        Navigator.of(context).pop();
                      },
                      child: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: () {
                        onDecision(true);
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.check_rounded, size: 19),
                      label: const Text('Accept Files'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dialog for sending a secure text snippet to a trusted peer.
class SendTextDialog extends StatefulWidget {
  const SendTextDialog({super.key, required this.peerName});

  final String peerName;

  @override
  State<SendTextDialog> createState() => _SendTextDialogState();
}

class _SendTextDialogState extends State<SendTextDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: LiquidGlassSurface(
          padding: const EdgeInsets.all(24),
          borderRadius: 24,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const LiquidGlassIconBadge(
                    icon: Icons.notes_rounded,
                    size: 44,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Send Text to ${widget.peerName}',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _controller,
                maxLines: 5,
                minLines: 3,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Paste a link, code snippet, or note...',
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: () {
                      final text = _controller.text.trim();
                      if (text.isNotEmpty) {
                        Navigator.of(context).pop(text);
                      }
                    },
                    icon: const Icon(Icons.send_rounded, size: 17),
                    label: const Text('Send Text'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Live transfer progress card with speed, ETA, and cancellation control.
class TransferSessionCard extends ConsumerWidget {
  const TransferSessionCard({super.key, required this.session});

  final TransferSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isSend = session.direction == TransferDirection.send;
    final platform = ref.read(platformServiceProvider);
    final firstSaved = session.files
        .map((f) => f.savedPath)
        .whereType<String>()
        .firstOrNull;

    final statusColor = switch (session.status) {
      TransferStatus.completed => theme.colorScheme.tertiary,
      TransferStatus.transferring => theme.colorScheme.primary,
      TransferStatus.pendingApproval => const Color(0xFFEAB308),
      TransferStatus.cancelled ||
      TransferStatus.rejected => const Color(0xFFEAB308),
      TransferStatus.failed => theme.colorScheme.error,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                LiquidGlassIconBadge(
                  icon: isSend
                      ? Icons.north_east_rounded
                      : Icons.south_west_rounded,
                  size: 42,
                  iconSize: 21,
                  borderRadius: 13,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${isSend ? 'Sending to' : 'Receiving from'} ${session.peerDisplayName}',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                StatusPill(label: session.status.name, color: statusColor),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: session.status == TransferStatus.pendingApproval
                  ? null
                  : session.progress,
              minHeight: 6,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${FileUtils.formatBytes(session.bytesTransferred)} / '
                    '${FileUtils.formatBytes(session.totalBytes)}'
                    '${session.status == TransferStatus.transferring ? ' • ${FileUtils.formatSpeed(session.bytesPerSecond)} • ETA ${FileUtils.formatEta(session.estimatedTimeRemaining)}' : ''}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (!session.status.isTerminal)
                  TextButton(
                    onPressed: () => ref
                        .read(transferEngineProvider)
                        .cancelTransfer(session.transferId),
                    child: const Text('Cancel'),
                  ),
                if (!isSend &&
                    session.status == TransferStatus.completed &&
                    firstSaved != null)
                  TextButton(
                    onPressed: () => platform.openFile(firstSaved),
                    child: const Text('Open'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
