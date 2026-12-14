import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/app/router.dart';
import 'package:meshdrop/design_system/themes/meshdrop_theme.dart';
import 'package:meshdrop/features/settings/settings_controller.dart';
import 'package:meshdrop/shared/models/companion_models.dart';

class MeshDropApp extends ConsumerStatefulWidget {
  const MeshDropApp({super.key});

  @override
  ConsumerState<MeshDropApp> createState() => _MeshDropAppState();
}

class _MeshDropAppState extends ConsumerState<MeshDropApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final discovery = ref.read(discoveryServiceProvider);
    final ecosystem = ref.read(ecosystemServiceProvider);
    final sync = ref.read(offlineSyncServiceProvider);
    if (state == AppLifecycleState.resumed) {
      unawaited(discovery.start());
      unawaited(discovery.refresh());
      unawaited(ecosystem.refreshAll());
      unawaited(sync.syncAllPeers(respectBackoff: false));
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(discovery.stop());
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(
      settingsControllerProvider.select((s) => s.themeMode),
    );
    final profile =
        ref.watch(userProfileProvider).value ?? const UserProfileModel();
    final router = ref.watch(routerProvider);
    final accent = Color(profile.accentColorValue);

    return MaterialApp.router(
      title: 'MeshDrop',
      debugShowCheckedModeBanner: false,
      theme: MeshDropTheme.light(accentColor: accent),
      darkTheme: MeshDropTheme.dark(
        accentColor: accent,
        pureOledBlack: profile.pureOledBlack,
      ),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(profile.fontScale)),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
