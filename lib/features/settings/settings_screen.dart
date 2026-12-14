import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/utils/file_utils.dart';
import 'package:meshdrop/design_system/components/status_components.dart';
import 'package:meshdrop/design_system/themes/meshdrop_theme.dart';
import 'package:meshdrop/features/settings/settings_controller.dart';
import 'package:meshdrop/shared/models/companion_models.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _nameController;
  late final TextEditingController _profileNameController;
  late final TextEditingController _greetingController;

  static const _accentPresets = <(String label, int colorVal)>[
    ('Monochrome', 0xFFFFFFFF),
    ('Emerald', 0xFF22C55E),
    ('Sky', 0xFF38BDF8),
    ('Amber', 0xFFF59E0B),
    ('Rose', 0xFFFB7185),
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: ref.read(settingsControllerProvider).deviceName,
    );
    final profile = ref.read(productivityServiceProvider).currentProfile;
    _profileNameController = TextEditingController(text: profile.displayName);
    _greetingController = TextEditingController(
      text: profile.customGreeting ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _profileNameController.dispose();
    _greetingController.dispose();
    super.dispose();
  }

  Future<void> _pickSaveDirectory() async {
    final selectedUri = await FilePicker.pickDirectory(
      dialogTitle: 'Select MeshDrop Save Folder',
    );
    if (selectedUri != null) {
      final path = selectedUri.scheme == 'file'
          ? selectedUri.toFilePath()
          : selectedUri.toString();
      if (path.isNotEmpty) {
        await ref
            .read(settingsControllerProvider.notifier)
            .setSaveDirectory(path);
      }
    }
  }

  Future<void> _pickLocalImage({required bool forAvatar}) async {
    final picked = await FilePicker.pickFiles(
      type: FileType.image,
      dialogTitle: forAvatar ? 'Pick Avatar Image' : 'Pick Home Wallpaper',
    );
    final path = picked.firstOrNull?.path;
    if (path == null || path.isEmpty) return;
    final svc = ref.read(productivityServiceProvider);
    final current = svc.currentProfile;
    await svc.updateProfile(
      forAvatar
          ? current.copyWith(avatarImagePath: path)
          : current.copyWith(wallpaperPath: path),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final container = ref.watch(meshDropContainerProvider);
    final identity = container.currentIdentity;
    final trustedAsync = ref.watch(trustedDevicesProvider);
    final profile =
        ref.watch(userProfileProvider).value ?? const UserProfileModel();
    final prodSvc = ref.read(productivityServiceProvider);

    return Scaffold(
      body: VercelScrollBody(
        children: [
          const FlowingPageHeader(
            title: 'Settings',
            subtitle: 'Profile, personalization, identity, and local storage',
          ),

          // Phase 6: Local User Profile & Personalization
          const SectionHeader(
            title: 'Personal Profile & Home',
            subtitle: 'Stored 100% locally — no cloud accounts required',
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _profileNameController,
                          decoration: const InputDecoration(
                            labelText: 'Your profile name',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        onPressed: () async {
                          final n = _profileNameController.text.trim();
                          final g = _greetingController.text.trim();
                          await prodSvc.updateProfile(
                            profile.copyWith(
                              displayName: n.isEmpty ? profile.displayName : n,
                              avatarText: n.isEmpty
                                  ? profile.avatarText
                                  : n.substring(0, 1).toUpperCase(),
                              customGreeting: g.isEmpty ? null : g,
                              clearCustomGreeting: g.isEmpty,
                            ),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Profile updated.')),
                            );
                          }
                        },
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _greetingController,
                    decoration: const InputDecoration(
                      labelText: 'Custom greeting (leave blank for time-based)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _pickLocalImage(forAvatar: true),
                        icon: const Icon(
                          Icons.person_outline_rounded,
                          size: 18,
                        ),
                        label: const Text('Pick Avatar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickLocalImage(forAvatar: false),
                        icon: const Icon(Icons.wallpaper_rounded, size: 18),
                        label: const Text('Pick Wallpaper'),
                      ),
                      if (profile.wallpaperPath != null)
                        TextButton(
                          onPressed: () => prodSvc.updateProfile(
                            profile.copyWith(clearWallpaper: true),
                          ),
                          child: const Text('Clear Wallpaper'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text('Accent Colour', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _accentPresets.map((p) {
                      return ChoiceChip(
                        selected: profile.accentColorValue == p.$2,
                        label: Text(p.$1),
                        onSelected: (_) => prodSvc.updateProfile(
                          profile.copyWith(accentColorValue: p.$2),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Typography Scale (${(profile.fontScale * 100).round()}%)',
                          style: theme.textTheme.titleMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (profile.fontScale != 1.0)
                        TextButton(
                          onPressed: () => prodSvc.updateProfile(
                            profile.copyWith(fontScale: 1.0),
                          ),
                          child: const Text('Reset'),
                        ),
                    ],
                  ),
                  Slider(
                    value: profile.fontScale,
                    min: 0.90,
                    max: 1.20,
                    divisions: 6,
                    onChanged: (v) =>
                        prodSvc.updateProfile(profile.copyWith(fontScale: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Pure black OLED dark canvas (#000000)'),
                    value: profile.pureOledBlack,
                    onChanged: (v) => prodSvc.updateProfile(
                      profile.copyWith(pureOledBlack: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Quiet Hours for local reminders'),
                    subtitle: Text(
                      profile.quietHoursEnabled
                          ? 'Silenced ${profile.quietStartHour}:00 – ${profile.quietEndHour}:00'
                          : 'Reminders fire immediately at scheduled time',
                    ),
                    value: profile.quietHoursEnabled,
                    onChanged: (v) => prodSvc.updateProfile(
                      profile.copyWith(quietHoursEnabled: v),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 28),
          const SectionHeader(title: 'Appearance'),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                  ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ],
                selected: {settings.themeMode},
                onSelectionChanged: (selection) {
                  ref
                      .read(settingsControllerProvider.notifier)
                      .setThemeMode(selection.first);
                },
              ),
            ),
          ),

          const SizedBox(height: 28),
          const SectionHeader(
            title: 'Device Identity',
            subtitle: 'How this device appears on your local network',
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _nameController,
                          maxLength: 64,
                          decoration: const InputDecoration(
                            labelText: 'Device name',
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: () async {
                          await ref
                              .read(settingsControllerProvider.notifier)
                              .setDeviceName(_nameController.text);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Device name updated.'),
                              ),
                            );
                          }
                        },
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Device ID: ${identity.deviceId}',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'TLS Fingerprint: ${FileUtils.shortFingerprint(identity.fingerprint)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: MeshDropColors.monoFontFamily,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Listening Port: ${container.server.boundPort ?? settings.serverPort}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 28),
          const SectionHeader(title: 'Discovery & Transfers'),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 6,
                  ),
                  title: const Text('Discoverable on local network'),
                  subtitle: const Text(
                    'Announce this device via UDP multicast on LAN',
                  ),
                  value: settings.discoveryVisible,
                  onChanged: (v) => ref
                      .read(settingsControllerProvider.notifier)
                      .setDiscoveryVisible(v),
                ),
                const Divider(),
                SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 6,
                  ),
                  title: const Text('Allow incoming transfers'),
                  subtitle: const Text(
                    'Prompt to accept files from paired devices',
                  ),
                  value: settings.receiveEnabled,
                  onChanged: (v) => ref
                      .read(settingsControllerProvider.notifier)
                      .setReceiveEnabled(v),
                ),
                const Divider(),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  title: const Text('Save location'),
                  subtitle: Text(
                    settings.saveDirectory,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: OutlinedButton(
                    onPressed: _pickSaveDirectory,
                    child: const Text('Change'),
                  ),
                ),
                const Divider(),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  title: const Text('Transfer History'),
                  subtitle: const Text(
                    'View completed, cancelled, and declined transfers',
                  ),
                  trailing: OutlinedButton(
                    onPressed: () => context.go('/history'),
                    child: const Text('Open'),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),
          const SectionHeader(title: 'Trusted Devices'),
          const SizedBox(height: 14),
          trustedAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('Error: $e'),
            data: (trusted) {
              if (trusted.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.verified_user_outlined,
                  title: 'No trusted devices',
                  message: 'Pair with a nearby device from the Devices tab.',
                );
              }
              return Card(
                child: Column(
                  children: [
                    for (var i = 0; i < trusted.length; i++) ...[
                      if (i > 0) const Divider(),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        leading: DevicePlatformIcon(
                          platform: trusted[i].platform,
                        ),
                        title: Text(trusted[i].displayName),
                        subtitle: Text(
                          FileUtils.shortFingerprint(
                            trusted[i].certFingerprint,
                          ),
                          style: const TextStyle(
                            fontFamily: MeshDropColors.monoFontFamily,
                            fontSize: 13,
                          ),
                        ),
                        trailing: TextButton(
                          onPressed: () => ref
                              .read(pairingServiceProvider)
                              .revokeTrust(trusted[i].deviceId),
                          child: Text(
                            'Revoke',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 28),
          const SectionHeader(title: 'About'),
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 10,
              ),
              title: const Text('MeshDrop v${ProtocolConstants.appVersion}'),
              subtitle: const Text(
                'Protocol v${ProtocolConstants.protocolVersion}  •  MIT License  •  Offline Local-First',
              ),
              trailing: TextButton(
                onPressed: () => ref
                    .read(settingsControllerProvider.notifier)
                    .clearHistory(),
                child: const Text('Clear History'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
