import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meshdrop/app/app.dart';
import 'package:meshdrop/app/bootstrap.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/config/app_config.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromArgs(args);
  final container = await bootstrapMeshDrop(config: config);

  runApp(
    ProviderScope(
      overrides: [meshDropContainerProvider.overrideWithValue(container)],
      child: const MeshDropApp(),
    ),
  );
}
