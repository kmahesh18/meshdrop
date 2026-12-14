import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/components/meshdrop_logo.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Flowing modern web-style centered scroll container that gives every screen
/// airy breathing room on desktop & mobile and automatically clears the
/// floating iPhone-style [LiquidGlassNavBar] dock at the bottom.
class VercelScrollBody extends StatelessWidget {
  const VercelScrollBody({
    super.key,
    required this.children,
    this.maxWidth = 880,
  });

  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final width = MediaQuery.sizeOf(context).width;
    final horizontalPadding = width >= 720 ? 32.0 : 20.0;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        topInset + 22,
        horizontalPadding,
        bottomInset + 122,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

/// Open, frameless Vercel-style flowing header with big tight-tracked display
/// title, optional subtitle, subtle brand mark, and floating Liquid Glass
/// action controls.
class FlowingPageHeader extends StatelessWidget {
  const FlowingPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showBrand = false,
    this.actions = const <Widget>[],
  });

  final String title;
  final String? subtitle;
  final bool showBrand;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBrand) ...[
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
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                actions[i],
              ],
            ],
          ),
          const SizedBox(height: 18),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.headlineLarge),
                  if (subtitle != null) ...[
                    const SizedBox(height: 6),
                    Text(subtitle!, style: theme.textTheme.bodySmall),
                  ],
                ],
              ),
            ),
            if (!showBrand && actions.isNotEmpty) ...[
              const SizedBox(width: 12),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    actions[i],
                  ],
                ],
              ),
            ],
          ],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isMuted = color == theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: isMuted
            ? (isDark ? const Color(0xFF141414) : const Color(0xFFF3F3F3))
            : color.withValues(alpha: isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isMuted
              ? theme.colorScheme.outline
              : color.withValues(alpha: isDark ? 0.36 : 0.32),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 14.5,
              color: isMuted ? theme.colorScheme.onSurface : color,
            ),
            const SizedBox(width: 6),
          ] else ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
          ],
          Text(
            label,
            style: TextStyle(
              color: isMuted ? theme.colorScheme.onSurface : color,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.1,
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 34),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LiquidGlassIconBadge(
              icon: icon,
              size: 56,
              iconSize: 26,
              borderRadius: 18,
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

class DevicePlatformIcon extends StatelessWidget {
  const DevicePlatformIcon({
    super.key,
    required this.platform,
    this.size = 46,
    this.tintColor,
  });

  final DevicePlatform platform;
  final double size;
  final Color? tintColor;

  @override
  Widget build(BuildContext context) {
    final icon = switch (platform) {
      DevicePlatform.android => Icons.smartphone_rounded,
      DevicePlatform.ios => Icons.phone_iphone_rounded,
      DevicePlatform.linux => Icons.computer_rounded,
      DevicePlatform.windows => Icons.desktop_windows_rounded,
      DevicePlatform.macos => Icons.laptop_mac_rounded,
      DevicePlatform.unknown => Icons.devices_other_rounded,
    };
    return LiquidGlassIconBadge(
      icon: icon,
      size: size,
      iconSize: size * 0.50,
      borderRadius: size * 0.32,
      tintColor: tintColor,
    );
  }
}
