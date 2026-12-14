import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/core/utils/file_utils.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/components/status_components.dart';
import 'package:meshdrop/design_system/themes/meshdrop_theme.dart';
import 'package:meshdrop/features/pairing/pairing_dialog.dart';
import 'package:meshdrop/features/transfer/transfer_widgets.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

class DevicesScreen extends ConsumerWidget {
  const DevicesScreen({super.key});

  Future<void> _manualConnect(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<(String, int)>(
      context: context,
      builder: (_) => const ManualConnectDialog(),
    );
    if (result == null) return;
    try {
      final peer = await ref
          .read(discoveryServiceProvider)
          .probeManualPeer(address: result.$1, port: result.$2);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Found ${peer.displayName} at ${peer.endpoint}.'),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Manual connect failed: $e')));
      }
    }
  }

  Future<void> _pairWithPeer(
    BuildContext context,
    WidgetRef ref,
    DiscoveredPeer peer,
  ) async {
    try {
      final trusted = await ref
          .read(pairingServiceProvider)
          .initiatePairing(peer);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Paired with ${trusted.displayName}.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Pairing failed: $e')));
      }
    }
  }

  Future<void> _sendText(
    BuildContext context,
    WidgetRef ref,
    TrustedPeer peer,
  ) async {
    final discovery = ref.read(discoveryStateProvider).value;
    final endpoint = resolvePeerEndpoint(
      peer,
      discovery?.peers ?? const <DiscoveredPeer>[],
    );
    if (endpoint == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${peer.displayName} is currently unreachable.'),
        ),
      );
      return;
    }

    final text = await showDialog<String>(
      context: context,
      builder: (_) => SendTextDialog(peerName: peer.displayName),
    );
    if (text == null || text.isEmpty) return;
    try {
      await ref
          .read(transferEngineProvider)
          .sendText(
            peer: peer,
            peerAddress: endpoint.$1,
            peerPort: endpoint.$2,
            text: text,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Text sent to ${peer.displayName}.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to send text: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final discoveryAsync = ref.watch(discoveryStateProvider);
    final trustedAsync = ref.watch(trustedDevicesProvider);
    final syncStates = ref.watch(syncPeerStatesProvider).value ?? const [];
    final syncConflicts = ref.watch(syncConflictsProvider).value ?? const [];
    final syncMap = {for (final s in syncStates) s.peerDeviceId: s};

    final discovered = discoveryAsync.value?.peers ?? const <DiscoveredPeer>[];
    final trusted = trustedAsync.value ?? const <TrustedPeer>[];
    final trustedIds = trusted.map((t) => t.deviceId).toSet();
    final unpairedNearby = discovered
        .where((p) => !trustedIds.contains(p.deviceId))
        .toList();

    return Scaffold(
      body: VercelScrollBody(
        children: [
          FlowingPageHeader(
            title: 'Devices',
            subtitle: 'Verified peers, permissions, and offline-first LAN sync',
            actions: [
              OutlinedButton.icon(
                onPressed: () => _manualConnect(context, ref),
                icon: const Icon(Icons.add_link_rounded, size: 18),
                label: const Text('Manual IP'),
              ),
              LiquidGlassActionButton(
                icon: Icons.sync_rounded,
                tooltip: 'Sync authorized peers now',
                onPressed: () async {
                  await ref
                      .read(offlineSyncServiceProvider)
                      .syncAllPeers(respectBackoff: false);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Offline sync check completed.'),
                      ),
                    );
                  }
                },
              ),
              LiquidGlassActionButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh discovery',
                onPressed: () => ref.read(discoveryServiceProvider).refresh(),
              ),
            ],
          ),
          if (syncConflicts.isNotEmpty) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sync Conflicts (${syncConflicts.length})',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Both devices edited the same record offline. Choose which version to keep:',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    for (final c in syncConflicts.take(5))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${c.entityType} (${c.entityId.substring(0, 8)})',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            OutlinedButton(
                              onPressed: () => ref
                                  .read(offlineSyncServiceProvider)
                                  .resolveConflict(c, keepRemote: false),
                              child: const Text('Keep Local'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () => ref
                                  .read(offlineSyncServiceProvider)
                                  .resolveConflict(c, keepRemote: true),
                              child: const Text('Keep Remote'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
          if (discoveryAsync.value?.statusMessage != null) ...[
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                leading: const Icon(
                  Icons.info_outline_rounded,
                  color: MeshDropColors.warning,
                ),
                title: Text(discoveryAsync.value!.statusMessage!),
                trailing: TextButton(
                  onPressed: () => _manualConnect(context, ref),
                  child: const Text('Manual IP'),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
          SectionHeader(
            title: 'Trusted Devices',
            subtitle: 'Pinned ECDSA certificates (${trusted.length})',
          ),
          const SizedBox(height: 14),
          if (trusted.isEmpty)
            const EmptyStateView(
              icon: Icons.verified_user_outlined,
              title: 'No trusted devices yet',
              message: 'Select a nearby device below and verify the 6-digit pairing code to establish trust.',
            )
          else
            Column(
              children: trusted.map((peer) {
                final live = discovered
                    .where((d) => d.deviceId == peer.deviceId)
                    .firstOrNull;
                final isOnline = live != null;
                final syncInfo = syncMap[peer.deviceId];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              DevicePlatformIcon(
                                platform: peer.platform,
                                size: 48,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      peer.displayName,
                                      style: theme.textTheme.titleLarge,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${peer.platform.label}  •  ${live?.endpoint ?? peer.lastAddress ?? 'Offline'}'
                                      '${syncInfo != null ? '  •  Sync: ${syncInfo.lastStatus}' : ''}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              StatusPill(
                                label: isOnline ? 'Online' : 'Offline',
                                color: isOnline
                                    ? theme.colorScheme.tertiary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              FilledButton.icon(
                                onPressed: () => pickAndSendFilesToPeer(
                                  context: context,
                                  ref: ref,
                                  peer: peer,
                                ),
                                icon: const Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 18,
                                ),
                                label: const Text('Send Files'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _sendText(context, ref, peer),
                                icon: const Icon(Icons.notes_rounded, size: 18),
                                label: const Text('Send Text'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) =>
                                      _PeerPermissionsDialog(peer: peer),
                                ),
                                icon: const Icon(
                                  Icons.admin_panel_settings_outlined,
                                  size: 18,
                                ),
                                label: const Text('Permissions'),
                              ),
                              TextButton(
                                onPressed: () => ref
                                    .read(pairingServiceProvider)
                                    .revokeTrust(peer.deviceId),
                                child: Text(
                                  'Revoke',
                                  style: TextStyle(
                                    color: theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          const SizedBox(height: 32),
          SectionHeader(
            title: 'Nearby Unpaired Devices',
            subtitle:
                'Discovered over local Wi-Fi or manual IP (${unpairedNearby.length})',
          ),
          const SizedBox(height: 14),
          if (unpairedNearby.isEmpty)
            EmptyStateView(
              icon: Icons.radar_rounded,
              title: 'Listening for nearby devices',
              message: 'Open MeshDrop on another device on the same Wi-Fi/LAN, or use Manual IP Connect.',
              action: OutlinedButton.icon(
                onPressed: () => _manualConnect(context, ref),
                icon: const Icon(Icons.add_link_rounded, size: 18),
                label: const Text('Connect via IP'),
              ),
            )
          else
            Column(
              children: unpairedNearby.map((peer) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      leading: DevicePlatformIcon(
                        platform: peer.platform,
                        size: 46,
                      ),
                      title: Text(
                        peer.displayName,
                        style: theme.textTheme.titleMedium,
                      ),
                      subtitle: Text(
                        '${peer.platform.label}  •  ${peer.endpoint}  •  ${FileUtils.shortFingerprint(peer.fingerprint)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: FilledButton(
                        onPressed: () => _pairWithPeer(context, ref, peer),
                        child: const Text('Pair'),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

class _PeerPermissionsDialog extends ConsumerWidget {
  const _PeerPermissionsDialog({required this.peer});

  final TrustedPeer peer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final permsAsync = ref.watch(peerPermissionsProvider(peer.deviceId));
    final perms = permsAsync.value ?? const <String, bool>{};
    final db = ref.read(appDatabaseProvider);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: LiquidGlassSurface(
          padding: const EdgeInsets.all(26),
          borderRadius: 28,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const LiquidGlassIconBadge(
                      icon: Icons.admin_panel_settings_outlined,
                      size: 48,
                      iconSize: 24,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Permissions for ${peer.displayName}',
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Control what this device can read or sync',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                for (final cap in CapabilityRegistry.toggleablePermissions) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(cap.title, style: theme.textTheme.titleMedium),
                    subtitle: Text(
                      cap.description,
                      style: theme.textTheme.bodySmall,
                    ),
                    value: perms[cap.id] ?? cap.defaultAuthorized,
                    onChanged: (enabled) async {
                      await db.setPeerPermission(
                        deviceId: peer.deviceId,
                        capabilityId: cap.id,
                        enabled: enabled,
                      );
                    },
                  ),
                  const Divider(),
                ],
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
