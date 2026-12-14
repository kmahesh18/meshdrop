import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/features/dashboard/dashboard_screen.dart';
import 'package:meshdrop/features/devices/devices_screen.dart';
import 'package:meshdrop/features/history/history_screen.dart';
import 'package:meshdrop/features/insights/insights_screen.dart';
import 'package:meshdrop/features/onboarding/onboarding_screen.dart';
import 'package:meshdrop/features/pairing/pairing_dialog.dart';
import 'package:meshdrop/features/settings/settings_controller.dart';
import 'package:meshdrop/features/settings/settings_screen.dart';
import 'package:meshdrop/features/transfer/transfer_widgets.dart';
import 'package:meshdrop/features/workspace/workspace_screen.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

CustomTransitionPage<void> _smoothPage(LocalKey key, Widget child) {
  return CustomTransitionPage<void>(
    key: key,
    child: child,
    transitionDuration: const Duration(milliseconds: 200),
    reverseTransitionDuration: const Duration(milliseconds: 160),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.018),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>();
  final shellNavigatorKey = GlobalKey<NavigatorState>();
  final refreshNotifier = ValueNotifier<bool>(
    ref.read(settingsControllerProvider).onboardingCompleted,
  );

  ref.listen<bool>(
    settingsControllerProvider.select((s) => s.onboardingCompleted),
    (_, next) => refreshNotifier.value = next,
  );

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    refreshListenable: refreshNotifier,
    initialLocation: refreshNotifier.value ? '/dashboard' : '/onboarding',
    redirect: (context, state) {
      final onboardingDone = refreshNotifier.value;
      final atOnboarding = state.matchedLocation == '/onboarding';
      if (!onboardingDone && !atOnboarding) return '/onboarding';
      if (onboardingDone && atOnboarding) return '/dashboard';
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        pageBuilder: (context, state) =>
            _smoothPage(state.pageKey, const OnboardingScreen()),
      ),
      ShellRoute(
        navigatorKey: shellNavigatorKey,
        builder: (context, state, child) =>
            AdaptiveShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/dashboard',
            pageBuilder: (context, state) =>
                _smoothPage(state.pageKey, const DashboardScreen()),
          ),
          GoRoute(
            path: '/workspace',
            pageBuilder: (context, state) => _smoothPage(
              state.pageKey,
              WorkspaceScreen(initialTab: state.uri.queryParameters['tab']),
            ),
          ),
          GoRoute(
            path: '/devices',
            pageBuilder: (context, state) =>
                _smoothPage(state.pageKey, const DevicesScreen()),
          ),
          GoRoute(
            path: '/insights',
            pageBuilder: (context, state) =>
                _smoothPage(state.pageKey, const InsightsScreen()),
          ),
          GoRoute(
            path: '/history',
            pageBuilder: (context, state) =>
                _smoothPage(state.pageKey, const HistoryScreen()),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) =>
                _smoothPage(state.pageKey, const SettingsScreen()),
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });

  return router;
});

/// Unified frameless shell hosting the floating iPhone / Instagram-inspired
/// [LiquidGlassNavBar] dock across Linux, Android, and Windows, plus global
/// modal listeners for incoming pairing requests and transfer offers.
class AdaptiveShell extends ConsumerStatefulWidget {
  const AdaptiveShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  ConsumerState<AdaptiveShell> createState() => _AdaptiveShellState();
}

class _AdaptiveShellState extends ConsumerState<AdaptiveShell> {
  StreamSubscription<PairingPrompt>? _pairingSub;
  StreamSubscription<IncomingTransferOffer>? _offerSub;

  static const _navItems = <LiquidGlassNavItem>[
    LiquidGlassNavItem(
      route: '/dashboard',
      label: 'Home',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    LiquidGlassNavItem(
      route: '/workspace',
      label: 'Plan',
      icon: Icons.check_circle_outline_rounded,
      activeIcon: Icons.check_circle_rounded,
    ),
    LiquidGlassNavItem(
      route: '/devices',
      label: 'Devices',
      icon: Icons.devices_outlined,
      activeIcon: Icons.devices_rounded,
    ),
    LiquidGlassNavItem(
      route: '/insights',
      label: 'Insights',
      icon: Icons.insights_outlined,
      activeIcon: Icons.insights_rounded,
    ),
    LiquidGlassNavItem(
      route: '/settings',
      label: 'Settings',
      icon: Icons.tune_outlined,
      activeIcon: Icons.tune_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    final pairingService = ref.read(pairingServiceProvider);
    final transferEngine = ref.read(transferEngineProvider);

    _pairingSub = pairingService.pairingPromptsStream.listen((prompt) {
      if (!mounted) return;
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => PairingVerificationDialog(
            prompt: prompt,
            onDecision: (accept) {
              pairingService.respondToPairing(prompt.sessionId, accept: accept);
            },
          ),
        ),
      );
    });

    _offerSub = transferEngine.incomingOffersStream.listen((offer) {
      if (!mounted) return;
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => IncomingTransferDialog(
            offer: offer,
            onDecision: (accept) {
              transferEngine.respondToOffer(offer.transferId, accept: accept);
            },
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    unawaited(_pairingSub?.cancel());
    unawaited(_offerSub?.cancel());
    super.dispose();
  }

  int get _selectedIndex {
    final idx = _navItems.indexWhere(
      (d) => widget.location.startsWith(d.route),
    );
    return idx < 0 ? 0 : idx;
  }

  void _onSelect(int index) {
    final target = _navItems[index].route;
    if (widget.location != target) {
      context.go(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          Positioned.fill(child: widget.child),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 112,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isDark
                        ? [
                            const Color(0xFF000000).withValues(alpha: 0.0),
                            const Color(0xFF000000).withValues(alpha: 0.85),
                          ]
                        : [
                            const Color(0xFFFFFFFF).withValues(alpha: 0.0),
                            const Color(0xFFFFFFFF).withValues(alpha: 0.88),
                          ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: LiquidGlassNavBar(
              items: _navItems,
              selectedIndex: _selectedIndex,
              onSelected: _onSelect,
            ),
          ),
        ],
      ),
    );
  }
}
