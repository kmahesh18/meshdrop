import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/utils/file_utils.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/components/status_components.dart';
import 'package:meshdrop/design_system/themes/meshdrop_theme.dart';
import 'package:meshdrop/features/settings/settings_controller.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final historyAsync = ref.watch(transferHistoryProvider);
    final platform = ref.read(platformServiceProvider);
    final dateFormat = DateFormat('MMM d, HH:mm');

    return Scaffold(
      body: VercelScrollBody(
        children: [
          FlowingPageHeader(
            title: 'Transfer History',
            subtitle: 'Completed, declined, and cancelled local transfers',
            actions: [
              LiquidGlassActionButton(
                icon: Icons.delete_outline_rounded,
                tooltip: 'Clear history',
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Clear transfer history?'),
                      content: const Text(
                        'This removes transfer log entries from MeshDrop. Saved files on disk are not deleted.',
                      ),
                      actions: [
                        OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: const Text('Clear'),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true) {
                    await ref
                        .read(settingsControllerProvider.notifier)
                        .clearHistory();
                  }
                },
              ),
            ],
          ),
          historyAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text('Error loading history: $err'),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.history_rounded,
                  title: 'No transfer history yet',
                  message: 'Completed, declined, and cancelled file transfers will appear here.',
                );
              }

              return Column(
                children: items.map((session) {
                  final isSend = session.direction == TransferDirection.send;
                  final statusColor = switch (session.status) {
                    TransferStatus.completed => theme.colorScheme.tertiary,
                    TransferStatus.cancelled ||
                    TransferStatus.rejected => MeshDropColors.warning,
                    TransferStatus.failed => theme.colorScheme.error,
                    _ => theme.colorScheme.onSurfaceVariant,
                  };

                  final firstSaved = session.files
                      .map((f) => f.savedPath)
                      .whereType<String>()
                      .firstOrNull;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                LiquidGlassIconBadge(
                                  icon: isSend
                                      ? Icons.north_east_rounded
                                      : Icons.south_west_rounded,
                                  size: 44,
                                  iconSize: 21,
                                  borderRadius: 14,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    '${isSend ? 'Sent to' : 'Received from'} ${session.peerDisplayName}',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                                StatusPill(
                                  label: session.status.name,
                                  color: statusColor,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              '${session.files.length} file${session.files.length == 1 ? '' : 's'}  •  '
                              '${FileUtils.formatBytes(session.totalBytes)}  •  '
                              '${dateFormat.format(session.startedAt)}',
                              style: theme.textTheme.bodySmall,
                            ),
                            if (session.files.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: session.files
                                    .take(5)
                                    .map(
                                      (f) => Chip(
                                        label: Text(
                                          f.name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                            if (!isSend &&
                                session.status == TransferStatus.completed &&
                                firstSaved != null) ...[
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        platform.openFile(firstSaved),
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 17,
                                    ),
                                    label: const Text('Open File'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => platform
                                        .openContainingFolder(firstSaved),
                                    icon: const Icon(
                                      Icons.folder_open_rounded,
                                      size: 17,
                                    ),
                                    label: const Text('Open Folder'),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
