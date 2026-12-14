import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/core/constants/protocol_constants.dart';
import 'package:meshdrop/core/utils/file_utils.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Liquid-glass modal dialog presenting the TLS-bound 6-digit Short
/// Authentication String (SAS) for explicit mutual pairing verification.
class PairingVerificationDialog extends StatelessWidget {
  const PairingVerificationDialog({
    super.key,
    required this.prompt,
    required this.onDecision,
  });

  final PairingPrompt prompt;
  final void Function(bool accept) onDecision;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final formattedSas =
        '${prompt.sasCode.substring(0, 3)} ${prompt.sasCode.substring(3)}';

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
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
                    icon: Icons.verified_user_outlined,
                    size: 46,
                    iconSize: 23,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      prompt.isIncoming
                          ? 'Incoming Pairing'
                          : 'Verify Security Code',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Confirm that this 6-digit code matches the code shown on ${prompt.peerDisplayName} (${prompt.peerPlatform.label}).',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 20,
                  horizontal: 14,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.28),
                  ),
                ),
                child: Text(
                  formattedSas,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'GeistMono',
                    fontSize: 38,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 5,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('Certificate Fingerprint', style: theme.textTheme.bodySmall),
              const SizedBox(height: 4),
              SelectableText(
                FileUtils.shortFingerprint(prompt.peerFingerprint),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'GeistMono',
                  fontSize: 13.5,
                ),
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
                    child: FilledButton(
                      onPressed: () {
                        onDecision(true);
                        Navigator.of(context).pop();
                      },
                      child: const Text('Codes Match — Trust'),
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

/// Dialog for manually connecting to a peer by IP address and port when UDP
/// multicast discovery is unavailable or blocked.
class ManualConnectDialog extends StatefulWidget {
  const ManualConnectDialog({super.key});

  @override
  State<ManualConnectDialog> createState() => _ManualConnectDialogState();
}

class _ManualConnectDialogState extends State<ManualConnectDialog> {
  final _ipController = TextEditingController();
  final _portController = TextEditingController(
    text: ProtocolConstants.defaultServerPort.toString(),
  );
  String? _error;

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    super.dispose();
  }

  void _submit() {
    final ip = _ipController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    if (ip.isEmpty) {
      setState(() => _error = 'Enter a valid IPv4 address or hostname.');
      return;
    }
    if (port == null ||
        port < ProtocolConstants.minPort ||
        port > ProtocolConstants.maxPort) {
      setState(() => _error = 'Port must be between 1024 and 65535.');
      return;
    }
    Navigator.of(context).pop((ip, port));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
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
                    icon: Icons.add_link_rounded,
                    size: 44,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Manual Peer Connect',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Enter the local IP address and port shown on the other MeshDrop device.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _ipController,
                decoration: const InputDecoration(
                  labelText: 'IP address',
                  hintText: '192.168.1.42',
                ),
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _portController,
                decoration: const InputDecoration(
                  labelText: 'Port',
                  hintText: '45873',
                ),
                keyboardType: TextInputType.number,
                onSubmitted: (_) => _submit(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _submit,
                    child: const Text('Connect'),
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
