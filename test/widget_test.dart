import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/app.dart';
import 'package:meshdrop/app/bootstrap.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/config/app_config.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/themes/meshdrop_theme.dart';
import 'package:meshdrop/features/pairing/pairing_dialog.dart';
import 'package:meshdrop/features/transfer/transfer_widgets.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

void main() {
  testWidgets(
    'Onboarding completes and transitions to unified LiquidGlassNavBar shell',
    (WidgetTester tester) async {
      late Directory tempDir;
      late MeshDropContainer container;

      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('meshdrop_ui_test_');
        container = await bootstrapMeshDrop(
          config: AppConfig(customDataDir: tempDir.path, customPort: 0),
          startNetworking: false,
          databaseOverride: AppDatabase.inMemory(),
        );
      });

      Future<void> settleRealStreams() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump();
      }

      // Desktop viewport (1280x800) -> Onboarding first, then floating LiquidGlassNavBar (no static side rail).
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [meshDropContainerProvider.overrideWithValue(container)],
          child: const MeshDropApp(),
        ),
      );
      await settleRealStreams();

      expect(find.text('Name this device'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Test Workstation');
      await tester.tap(find.text('Continue'));
      await settleRealStreams();

      expect(find.byType(LiquidGlassNavBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.textContaining('Test Workstation'), findsOneWidget);

      await tester.tap(find.text('Plan'));
      await settleRealStreams();
      expect(find.text('Workspace'), findsOneWidget);

      await tester.tap(find.text('Devices'));
      await settleRealStreams();
      expect(find.text('Trusted Devices'), findsOneWidget);

      await tester.tap(find.text('Insights'));
      await settleRealStreams();
      expect(find.text('Cross-Device Active Time'), findsOneWidget);

      await tester.tap(find.text('Settings'));
      await settleRealStreams();
      expect(find.text('Personal Profile & Home'), findsOneWidget);

      // Resize to Mobile viewport (390x844) -> keeps unified floating LiquidGlassNavBar.
      tester.view.physicalSize = const Size(390, 844);
      await settleRealStreams();
      expect(find.byType(LiquidGlassNavBar), findsOneWidget);

      // Unmount ProviderScope so Riverpod cancels Drift stream subscriptions
      // before closing the database.
      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      await tester.runAsync(() async {
        await container.dispose();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
    },
  );

  testWidgets(
    'IncomingTransferDialog renders files and Accept/Reject actions without layout error',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      bool? decision;
      const offer = IncomingTransferOffer(
        transferId: 'tr-ui-1',
        senderDeviceId: 'peer-1',
        senderDisplayName: 'Mahesh Vivobook',
        saveDirectory: '/home/mahi/Downloads/MeshDrop',
        files: [
          TransferFileItem(
            fileId: 'f1',
            name: 'sample_1kb.txt',
            sizeBytes: 1050,
          ),
          TransferFileItem(
            fileId: 'f2',
            name: 'binary_50mb.bin',
            sizeBytes: 52428800,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: MeshDropTheme.dark(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => IncomingTransferDialog(
                        offer: offer,
                        onDecision: (accept) => decision = accept,
                      ),
                    );
                  },
                  child: const Text('Show Offer'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Offer'));
      await tester.pumpAndSettle();

      expect(find.text('Incoming Transfer'), findsOneWidget);
      expect(find.text('sample_1kb.txt'), findsOneWidget);
      expect(find.text('binary_50mb.bin'), findsOneWidget);
      expect(find.text('Accept Files'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);

      await tester.tap(find.text('Accept Files'));
      await tester.pumpAndSettle();
      expect(decision, isTrue);
    },
  );

  testWidgets(
    'PairingVerificationDialog displays 6-digit SAS and handles decision',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      bool? decision;
      const prompt = PairingPrompt(
        sessionId: 's-1',
        peerDeviceId: 'peer-1',
        peerDisplayName: 'Pixel',
        peerPlatform: DevicePlatform.android,
        peerFingerprint:
            '3227773ebc116ca4cf0bced2dfaa798ef7b12a9f5d57433950fc4cf488d2ff09',
        sasCode: '783253',
        isIncoming: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: MeshDropTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => PairingVerificationDialog(
                        prompt: prompt,
                        onDecision: (accept) => decision = accept,
                      ),
                    );
                  },
                  child: const Text('Show Pair'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Pair'));
      await tester.pumpAndSettle();

      expect(find.text('783 253'), findsOneWidget);
      await tester.tap(find.text('Codes Match — Trust'));
      await tester.pumpAndSettle();
      expect(decision, isTrue);
    },
  );
}
