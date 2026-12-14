import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/home/home_widget_registry.dart';
import 'package:meshdrop/core/networking/ecosystem_sync_service.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/components/meshdrop_logo.dart';
import 'package:meshdrop/design_system/components/status_components.dart';
import 'package:meshdrop/design_system/themes/meshdrop_theme.dart';
import 'package:meshdrop/features/dashboard/home_widgets.dart';
import 'package:meshdrop/features/settings/settings_controller.dart';
import 'package:meshdrop/features/transfer/transfer_widgets.dart';
import 'package:meshdrop/shared/models/companion_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _dragging = false;

  Future<TrustedPeer?> _pickTrustedPeer(List<TrustedPeer> trusted) async {
    if (trusted.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pair with a device first on the Devices tab.'),
        ),
      );
      return null;
    }
    if (trusted.length == 1) return trusted.first;
    return showDialog<TrustedPeer>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Select Target Device'),
        children: trusted
            .map(
              (p) => SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(p),
                child: Row(
                  children: [
                    DevicePlatformIcon(platform: p.platform, size: 38),
                    const SizedBox(width: 12),
                    Text(p.displayName),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Future<void> _handleDroppedFiles(List<String> paths) async {
    if (paths.isEmpty) return;
    final trusted =
        ref.read(trustedDevicesProvider).value ?? const <TrustedPeer>[];
    final peer = await _pickTrustedPeer(trusted);
    if (peer == null || !mounted) return;
    await pickAndSendFilesToPeer(
      context: context,
      ref: ref,
      peer: peer,
      presetPaths: paths,
    );
  }

  Future<void> _quickSendFiles() async {
    final trusted =
        ref.read(trustedDevicesProvider).value ?? const <TrustedPeer>[];
    final peer = await _pickTrustedPeer(trusted);
    if (peer == null || !mounted) return;
    await pickAndSendFilesToPeer(context: context, ref: ref, peer: peer);
  }

  Future<void> _quickSendText() async {
    final trusted =
        ref.read(trustedDevicesProvider).value ?? const <TrustedPeer>[];
    final peer = await _pickTrustedPeer(trusted);
    if (peer == null || !mounted) return;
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Text sent to ${peer.displayName}.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to send text: $e')));
      }
    }
  }

  Widget _buildAvatar(BuildContext context, UserProfileModel profile) {
    final theme = Theme.of(context);
    final imgPath = profile.avatarImagePath;
    if (imgPath != null && imgPath.isNotEmpty && File(imgPath).existsSync()) {
      return CircleAvatar(
        radius: 20,
        backgroundImage: FileImage(File(imgPath)),
      );
    }
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: theme.colorScheme.primary,
      ),
      child: Text(
        profile.avatarText.isEmpty ? 'M' : profile.avatarText.substring(0, 1),
        style: TextStyle(
          color: theme.colorScheme.onPrimary,
          fontWeight: FontWeight.w700,
          fontSize: 16,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final container = ref.watch(meshDropContainerProvider);
    final identity = container.currentIdentity;
    final discovery = ref.watch(discoveryStateProvider).value;
    final eco =
        ref.watch(ecosystemStateProvider).value ?? const EcosystemState();
    final profile =
        ref.watch(userProfileProvider).value ?? const UserProfileModel();

    final isDesktop =
        Platform.isLinux || Platform.isWindows || Platform.isMacOS;
    final formFactor = (isDesktop || MediaQuery.sizeOf(context).width >= 760)
        ? 'desktop'
        : 'phone';
    final layouts =
        ref.watch(homeLayoutsProvider(formFactor)).value ??
        <HomeLayoutModel>[HomeWidgetRegistry.defaultLayoutFor(formFactor)];
    final activeLayout =
        layouts.where((l) => l.isActive).firstOrNull ?? layouts.first;
    final visibleWidgets = activeLayout.widgets.where((w) => w.visible).toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    final boundPort = container.server.boundPort ?? settings.serverPort;
    final primaryIp = (discovery?.localAddresses.isNotEmpty ?? false)
        ? discovery!.localAddresses.first
        : '127.0.0.1';
    final lanReady = discovery?.hasLocalNetwork ?? false;

    final scrollBody = VercelScrollBody(
      children: [
        // Top minimal brand + avatar + customize + refresh bar
        Row(
          children: [
            const MeshDropLogo(size: 32),
            const SizedBox(width: 10),
            Text(
              'MESHDROP',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.2,
              ),
            ),
            const Spacer(),
            StatusPill(
              label: lanReady ? 'LAN Ready' : 'Local Only',
              color: lanReady
                  ? theme.colorScheme.tertiary
                  : MeshDropColors.warning,
            ),
            const SizedBox(width: 8),
            LiquidGlassActionButton(
              icon: Icons.dashboard_customize_outlined,
              tooltip: 'Customize home layout',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => CustomizeHomeLayoutDialog(
                  formFactor: formFactor,
                  layouts: layouts,
                  activeLayout: activeLayout,
                ),
              ),
            ),
            const SizedBox(width: 8),
            LiquidGlassActionButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh telemetry & sync',
              onPressed: () {
                ref.read(discoveryServiceProvider).refresh();
                ref.read(ecosystemServiceProvider).refreshAll();
                ref.read(offlineSyncServiceProvider).syncAllPeers();
              },
            ),
          ],
        ),
        const SizedBox(height: 22),

        // Personalized greeting & device identity subtitle
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _buildAvatar(context, profile),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.resolvedGreeting(DateTime.now()),
                    style: theme.textTheme.headlineLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${settings.deviceName}  •  ${eco.localTelemetry?.osVersion ?? identity.platform.label}  •  $primaryIp:$boundPort',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),

        // Low-Battery Alerts (Phase 4)
        for (final alert in eco.lowBatteryAlerts) ...[
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 6,
              ),
              leading: LiquidGlassIconBadge(
                icon: Icons.battery_alert_rounded,
                tintColor: theme.colorScheme.error,
                size: 40,
                iconSize: 20,
              ),
              title: Text(alert, style: theme.textTheme.titleMedium),
              subtitle: const Text('Connected peer battery alert'),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Modular Personalized Widgets from Active Layout
        if (visibleWidgets.isEmpty)
          EmptyStateView(
            icon: Icons.dashboard_customize_outlined,
            title: 'Your home is completely minimal',
            message: 'Tap Customize to add Clock, Tasks, Steps, Telemetry, or Focus widgets.',
            action: FilledButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => CustomizeHomeLayoutDialog(
                  formFactor: formFactor,
                  layouts: layouts,
                  activeLayout: activeLayout,
                ),
              ),
              child: const Text('Customize Home'),
            ),
          )
        else
          for (final w in visibleWidgets) ...[
            HomeWidgetCard(
              placement: w,
              onSendFiles: _quickSendFiles,
              onSendText: _quickSendText,
              isDesktop: isDesktop,
              dragging: _dragging,
            ),
            const SizedBox(height: 16),
          ],
      ],
    );

    // Optional local wallpaper backdrop with OLED-safe dark scrim
    final wallpaperPath = profile.wallpaperPath;
    final hasWallpaper =
        wallpaperPath != null &&
        wallpaperPath.isNotEmpty &&
        File(wallpaperPath).existsSync();

    final layered = hasWallpaper
        ? Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: profile.wallpaperOpacity,
                child: Image.file(File(wallpaperPath), fit: BoxFit.cover),
              ),
              scrollBody,
            ],
          )
        : scrollBody;

    return Scaffold(
      body: isDesktop
          ? DropTarget(
              onDragEntered: (_) => setState(() => _dragging = true),
              onDragExited: (_) => setState(() => _dragging = false),
              onDragDone: (detail) {
                setState(() => _dragging = false);
                final paths = detail.files.map((f) => f.path).toList();
                _handleDroppedFiles(paths);
              },
              child: layered,
            )
          : layered,
    );
  }
}
