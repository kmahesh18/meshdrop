import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/components/meshdrop_logo.dart';
import 'package:meshdrop/features/settings/settings_controller.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final TextEditingController _nameController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final initialName = ref.read(settingsControllerProvider).deviceName;
    _nameController = TextEditingController(text: initialName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    setState(() => _saving = true);
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .completeOnboarding(deviceName: _nameController.text);
      if (mounted) {
        context.go('/dashboard');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: LiquidGlassSurface(
                padding: const EdgeInsets.all(32),
                borderRadius: 30,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const MeshDropLogo(size: 56),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'MeshDrop',
                                style: theme.textTheme.headlineLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Local-first device ecosystem',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 30),
                    Text('Name this device', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(
                      'Nearby MeshDrop devices on your Wi-Fi or LAN will see this name.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _nameController,
                      textInputAction: TextInputAction.done,
                      maxLength: 64,
                      style: theme.textTheme.bodyLarge,
                      decoration: const InputDecoration(
                        labelText: 'Device name',
                        hintText: 'e.g. Mahesh Vivobook',
                        counterText: '',
                      ),
                      onSubmitted: (_) => _finish(),
                    ),
                    const SizedBox(height: 26),
                    const _InfoRow(
                      icon: Icons.wifi_tethering_rounded,
                      title: '100% Local Network',
                      description: 'Files, text, and telemetry move directly over LAN with zero cloud servers.',
                    ),
                    const SizedBox(height: 16),
                    const _InfoRow(
                      icon: Icons.verified_user_outlined,
                      title: 'Verified Pairing & TLS Pinning',
                      description: 'Pair once with a 6-digit code bound to each device ECDSA certificate.',
                    ),
                    const SizedBox(height: 16),
                    const _InfoRow(
                      icon: Icons.folder_outlined,
                      title: 'Explicit Receive Approval',
                      description: 'No incoming file is written to disk until you review and approve it.',
                    ),
                    const SizedBox(height: 30),
                    FilledButton(
                      onPressed: _saving ? null : _finish,
                      child: Text(
                        _saving ? 'Starting MeshDrop...' : 'Continue',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LiquidGlassIconBadge(
          icon: icon,
          size: 40,
          iconSize: 20,
          borderRadius: 13,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(description, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}
