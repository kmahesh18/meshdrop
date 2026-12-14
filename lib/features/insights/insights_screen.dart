import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/capabilities/capability_registry.dart';
import 'package:meshdrop/core/networking/ecosystem_sync_service.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/components/status_components.dart';
import 'package:meshdrop/features/insights/analytics_charts.dart';
import 'package:meshdrop/shared/models/ecosystem_models.dart';

class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  static const _categories = <String>[
    'Work',
    'Learning',
    'Communication',
    'Utilities',
    'Entertainment',
    'Uncategorized',
  ];

  String _formatDuration(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final mins = seconds ~/ 60;
    final hours = mins ~/ 60;
    final remMins = mins % 60;
    if (hours == 0) return '${remMins}m';
    return '${hours}h ${remMins}m';
  }

  String _shortDay(String dateIso) {
    final dt = DateTime.tryParse(dateIso);
    if (dt == null) return dateIso;
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[dt.weekday - 1];
  }

  Future<void> _editGoals(
    BuildContext context,
    WidgetRef ref,
    EcosystemState state,
  ) async {
    final stepCtrl = TextEditingController(
      text: state.dailyStepGoal.toString(),
    );
    final screenCtrl = TextEditingController(
      text: state.dailyScreenGoalMinutes.toString(),
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Daily Goals'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: stepCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Daily step goal'),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: screenCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Daily screen time target (minutes)',
              ),
            ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      final eco = ref.read(ecosystemServiceProvider);
      final steps = int.tryParse(stepCtrl.text.trim());
      final mins = int.tryParse(screenCtrl.text.trim());
      if (steps != null) await eco.setDailyStepGoal(steps);
      if (mins != null) await eco.setDailyScreenGoalMinutes(mins);
    }
    stepCtrl.dispose();
    screenCtrl.dispose();
  }

  Future<void> _pickCategory(
    BuildContext context,
    WidgetRef ref,
    AppUsageEntry app,
  ) async {
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Category for ${app.displayName}'),
        children: _categories
            .map(
              (cat) => SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(cat),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(cat),
                ),
              ),
            )
            .toList(),
      ),
    );
    if (selected != null) {
      await ref
          .read(appDatabaseProvider)
          .setAppCategory(app.packageName, selected);
      await ref.read(ecosystemServiceProvider).refreshAll();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final ecoAsync = ref.watch(ecosystemStateProvider);
    final eco = ecoAsync.value ?? const EcosystemState();
    final platform = ref.read(platformServiceProvider);
    final merged = eco.mergedActivity;
    final localWb = eco.localWellbeing;
    final remoteWbs = eco.remoteWellbeing.values.toList();
    final primaryHealth = eco.primaryHealth;

    final detailedWb = (localWb != null && localWb.topApps.isNotEmpty)
        ? localWb
        : remoteWbs.where((w) => w.topApps.isNotEmpty).firstOrNull ??
              localWb ??
              remoteWbs.firstOrNull;

    final anyDeniedWellbeing = eco.remotePermissionDenied.values.any(
      (s) => s.contains(CapabilityRegistry.digitalWellbeingV1),
    );
    final anyDeniedHealth = eco.remotePermissionDenied.values.any(
      (s) => s.contains(CapabilityRegistry.healthStepsV1),
    );

    return Scaffold(
      body: VercelScrollBody(
        children: [
          FlowingPageHeader(
            title: 'Insights',
            subtitle: 'Digital wellbeing, cross-device activity, and health',
            actions: [
              LiquidGlassActionButton(
                icon: Icons.flag_outlined,
                tooltip: 'Edit daily goals',
                onPressed: () => _editGoals(context, ref, eco),
              ),
              LiquidGlassActionButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh analytics',
                onPressed: () =>
                    ref.read(ecosystemServiceProvider).refreshAll(),
              ),
            ],
          ),

          // 1. Combined Overlap-Aware Cross-Device Screen Time
          LiquidGlassSurface(
            padding: const EdgeInsets.all(26),
            borderRadius: 28,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const LiquidGlassIconBadge(
                      icon: Icons.hourglass_bottom_rounded,
                      size: 48,
                      iconSize: 24,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cross-Device Active Time',
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Overlap-aware total across authorized devices',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      _formatDuration(merged.mergedTotalSeconds),
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      'Goal ${_formatDuration(eco.dailyScreenGoalMinutes * 60)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                LinearProgressIndicator(
                  value: eco.dailyScreenGoalMinutes > 0
                      ? (merged.mergedTotalSeconds /
                                (eco.dailyScreenGoalMinutes * 60))
                            .clamp(0.0, 1.0)
                      : 0.0,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(999),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    for (final entry in merged.perDeviceSeconds.entries)
                      StatusPill(
                        label: '${entry.key}: ${_formatDuration(entry.value)}',
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    if (merged.overlapSeconds > 0)
                      StatusPill(
                        label:
                            'Overlap removed: -${_formatDuration(merged.overlapSeconds)}',
                        color: theme.colorScheme.tertiary,
                      ),
                  ],
                ),
                if (anyDeniedWellbeing) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Note: One or more paired devices have Digital Wellbeing sharing disabled (opt-in per device under Devices → Permissions).',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 28),

          // 2. Android Usage Access Permission Gate
          if (Platform.isAndroid &&
              (localWb == null || !localWb.permissionGranted)) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const LiquidGlassIconBadge(
                          icon: Icons.lock_open_rounded,
                          size: 46,
                          iconSize: 22,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Grant Usage Access',
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Android requires explicit Usage Access permission to read real screen time, per-app usage, and unlock counts. MeshDrop stores this locally and never shares it without your per-device opt-in.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: () async {
                        await platform.openAndroidUsageAccessSettings();
                      },
                      icon: const Icon(Icons.settings_rounded, size: 18),
                      label: const Text('Open Usage Access Settings'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 28),
          ],

          // 3. Weekly Screen Time Chart & App Breakdown
          if (detailedWb != null && detailedWb.permissionGranted) ...[
            SectionHeader(
              title: 'Digital Wellbeing (${detailedWb.deviceName})',
              subtitle:
                  'Source: ${detailedWb.source}  •  ${detailedWb.unlockCount} unlocks today',
            ),
            const SizedBox(height: 14),
            if (detailedWb.weeklyTotals.isNotEmpty) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '7-Day Screen Time',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 18),
                      WeeklyBarChart(
                        barColor: theme.colorScheme.primary,
                        data: detailedWb.weeklyTotals
                            .map(
                              (d) => BarChartDatum(
                                label: _shortDay(d.dateIso),
                                value: d.totalSeconds.toDouble(),
                                valueLabel: _formatDuration(d.totalSeconds),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (detailedWb.topApps.isNotEmpty) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Top Applications Today',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap any app to assign a custom category',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 14),
                      for (var i = 0; i < detailedWb.topApps.length; i++) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 4,
                          ),
                          onTap: () => _pickCategory(
                            context,
                            ref,
                            detailedWb.topApps[i],
                          ),
                          title: Text(
                            detailedWb.topApps[i].displayName,
                            style: theme.textTheme.titleMedium,
                          ),
                          subtitle: Text(
                            detailedWb.topApps[i].category,
                            style: theme.textTheme.bodySmall,
                          ),
                          trailing: Text(
                            _formatDuration(
                              detailedWb.topApps[i].durationSeconds,
                            ),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
            ],
          ],

          // 4. Health & Steps Section
          const SectionHeader(
            title: 'Health & Steps',
            subtitle:
                'Android Health Connect with hardware step-counter fallback',
          ),
          const SizedBox(height: 14),
          if (Platform.isAndroid &&
              (primaryHealth == null || !primaryHealth.permissionGranted))
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const LiquidGlassIconBadge(
                          icon: Icons.directions_walk_rounded,
                          size: 46,
                          iconSize: 22,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Connect Health & Step Counter',
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Grant Health Connect (Steps & Distance) or Activity Recognition so MeshDrop can track real steps locally. Sharing to paired devices stays OFF until you enable it per device.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: () async {
                        await platform.requestAndroidHealthPermissions();
                        await ref.read(ecosystemServiceProvider).refreshAll();
                      },
                      icon: const Icon(
                        Icons.favorite_outline_rounded,
                        size: 18,
                      ),
                      label: const Text('Grant Health Permissions'),
                    ),
                  ],
                ),
              ),
            )
          else if (primaryHealth != null && primaryHealth.permissionGranted)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GoalProgressRing(
                          progress: primaryHealth.goalProgress,
                          color: theme.colorScheme.primary,
                          centerValue: '${primaryHealth.todaySteps}',
                          centerSubtitle: 'steps',
                        ),
                        const SizedBox(width: 22),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                primaryHealth.deviceName,
                                style: theme.textTheme.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Daily goal: ${primaryHealth.dailyStepGoal} steps',
                                style: theme.textTheme.bodyMedium,
                              ),
                              if (primaryHealth.todayDistanceMeters !=
                                  null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  'Distance: ${(primaryHealth.todayDistanceMeters! / 1000).toStringAsFixed(2)} km',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                              const SizedBox(height: 10),
                              StatusPill(
                                label: primaryHealth.source == 'health_connect'
                                    ? 'Health Connect'
                                    : 'Step Counter Sensor',
                                color: theme.colorScheme.tertiary,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (primaryHealth.weeklySteps.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      Text('7-Day Steps', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 16),
                      WeeklyBarChart(
                        barColor: theme.colorScheme.primary,
                        data: primaryHealth.weeklySteps
                            .map(
                              (d) => BarChartDatum(
                                label: _shortDay(d.dateIso),
                                value: d.steps.toDouble(),
                                valueLabel: '${d.steps}',
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            EmptyStateView(
              icon: Icons.directions_walk_rounded,
              title: anyDeniedHealth
                  ? 'Health sharing is disabled on phone'
                  : 'No health data synced yet',
              message: anyDeniedHealth
                  ? 'Enable "Health & Steps" for this laptop under Devices → Permissions on your Android phone to view real step data here.'
                  : 'Pair your Android phone and enable Health Connect or Step Counter permission on Android.',
            ),
        ],
      ),
    );
  }
}
