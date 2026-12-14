import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/home/home_widget_registry.dart';
import 'package:meshdrop/core/networking/ecosystem_sync_service.dart';
import 'package:meshdrop/core/utils/file_utils.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/components/status_components.dart';
import 'package:meshdrop/design_system/themes/meshdrop_theme.dart';
import 'package:meshdrop/features/insights/analytics_charts.dart';
import 'package:meshdrop/features/settings/settings_controller.dart';
import 'package:meshdrop/features/transfer/transfer_widgets.dart';
import 'package:meshdrop/shared/models/companion_models.dart';
import 'package:meshdrop/shared/models/ecosystem_models.dart';
import 'package:meshdrop/shared/models/peer_models.dart';

/// Renders any registered Phase 6 [HomeWidgetPlacement] using live local and
/// peer data with zero fake analytics.
class HomeWidgetCard extends ConsumerWidget {
  const HomeWidgetCard({
    super.key,
    required this.placement,
    required this.onSendFiles,
    required this.onSendText,
    required this.isDesktop,
    required this.dragging,
  });

  final HomeWidgetPlacement placement;
  final VoidCallback onSendFiles;
  final VoidCallback onSendText;
  final bool isDesktop;
  final bool dragging;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (placement.widgetType) {
      HomeWidgetRegistry.clock => _ClockHomeWidget(size: placement.size),
      HomeWidgetRegistry.calendar => _CalendarHomeWidget(size: placement.size),
      HomeWidgetRegistry.tasks => _TasksHomeWidget(size: placement.size),
      HomeWidgetRegistry.goals => _GoalsHomeWidget(size: placement.size),
      HomeWidgetRegistry.habits => _HabitsHomeWidget(size: placement.size),
      HomeWidgetRegistry.stepCount => _StepCountHomeWidget(
        size: placement.size,
      ),
      HomeWidgetRegistry.screenTime => _ScreenTimeHomeWidget(
        size: placement.size,
      ),
      HomeWidgetRegistry.deviceBattery => _DeviceBatteryHomeWidget(
        size: placement.size,
      ),
      HomeWidgetRegistry.deviceTelemetry => _DeviceTelemetryHomeWidget(
        size: placement.size,
      ),
      HomeWidgetRegistry.countdown => _CountdownHomeWidget(
        size: placement.size,
      ),
      HomeWidgetRegistry.quickNotes => _QuickNotesHomeWidget(
        size: placement.size,
      ),
      HomeWidgetRegistry.focusTimer => _FocusTimerHomeWidget(
        size: placement.size,
      ),
      HomeWidgetRegistry.recentTransfers => _RecentTransfersHomeWidget(
        size: placement.size,
      ),
      HomeWidgetRegistry.quickSharing => _QuickSharingHomeWidget(
        size: placement.size,
        onSendFiles: onSendFiles,
        onSendText: onSendText,
        isDesktop: isDesktop,
        dragging: dragging,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

EdgeInsets _cardPadding(HomeWidgetSize size) => switch (size) {
  HomeWidgetSize.compact => const EdgeInsets.symmetric(
    horizontal: 20,
    vertical: 16,
  ),
  HomeWidgetSize.standard => const EdgeInsets.all(22),
  HomeWidgetSize.expanded => const EdgeInsets.all(26),
};

// ---------------------------------------------------------------------------
// 1. Live Clock Widget
// ---------------------------------------------------------------------------

class _ClockHomeWidget extends StatefulWidget {
  const _ClockHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  State<_ClockHomeWidget> createState() => _ClockHomeWidgetState();
}

class _ClockHomeWidgetState extends State<_ClockHomeWidget> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timeStr = DateFormat('HH:mm').format(_now);
    final secStr = DateFormat(':ss').format(_now);
    final dateStr = DateFormat('EEEE, MMM d').format(_now);

    return Card(
      child: Padding(
        padding: _cardPadding(widget.size),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        timeStr,
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontSize: widget.size == HomeWidgetSize.expanded
                              ? 54
                              : 42,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        secStr,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(dateStr, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const LiquidGlassIconBadge(
              icon: Icons.schedule_rounded,
              size: 46,
              iconSize: 22,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Quick Sharing & Customizable Quick Actions Widget
// ---------------------------------------------------------------------------

class _QuickSharingHomeWidget extends ConsumerWidget {
  const _QuickSharingHomeWidget({
    required this.size,
    required this.onSendFiles,
    required this.onSendText,
    required this.isDesktop,
    required this.dragging,
  });

  final HomeWidgetSize size;
  final VoidCallback onSendFiles;
  final VoidCallback onSendText;
  final bool isDesktop;
  final bool dragging;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final profile =
        ref.watch(userProfileProvider).value ?? const UserProfileModel();

    return LiquidGlassSurface(
      padding: _cardPadding(size),
      borderRadius: 26,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (profile.quickActions.contains('send_files'))
                FilledButton.icon(
                  onPressed: onSendFiles,
                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                  label: const Text('Send Files'),
                ),
              if (profile.quickActions.contains('send_text'))
                OutlinedButton.icon(
                  onPressed: onSendText,
                  icon: const Icon(Icons.notes_rounded, size: 18),
                  label: const Text('Send Text'),
                ),
              if (profile.quickActions.contains('new_task'))
                OutlinedButton.icon(
                  onPressed: () => context.go('/workspace'),
                  icon: const Icon(Icons.add_task_rounded, size: 18),
                  label: const Text('Workspace'),
                ),
              if (profile.quickActions.contains('assistant'))
                OutlinedButton.icon(
                  onPressed: () => context.go('/workspace?tab=assistant'),
                  icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                  label: const Text('Assistant'),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    value: settings.receiveEnabled,
                    onChanged: (v) => ref
                        .read(settingsControllerProvider.notifier)
                        .setReceiveEnabled(v),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    settings.receiveEnabled ? 'Receive on' : 'Paused',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ],
          ),
          if (isDesktop && size != HomeWidgetSize.compact) ...[
            const SizedBox(height: 16),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: dragging
                    ? theme.colorScheme.primary.withValues(alpha: 0.12)
                    : theme.colorScheme.surface,
                border: Border.all(
                  color: dragging
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.file_upload_outlined, size: 19),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      dragging ? 'Release to send files over Wi-Fi' : 'Drop files anywhere here to send to a trusted device',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Device Battery Strip Widget
// ---------------------------------------------------------------------------

class _DeviceBatteryHomeWidget extends ConsumerWidget {
  const _DeviceBatteryHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final eco =
        ref.watch(ecosystemStateProvider).value ?? const EcosystemState();
    final all = <DeviceTelemetry>[
      if (eco.localTelemetry != null) eco.localTelemetry!,
      ...eco.remoteTelemetry.values,
    ];

    return Card(
      child: Padding(
        padding: _cardPadding(size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Battery', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            if (all.isEmpty)
              Text(
                'Collecting battery sensors...',
                style: theme.textTheme.bodySmall,
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: all.map((t) {
                  final color = t.isLowBattery
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant;
                  return StatusPill(
                    icon: t.isCharging == true
                        ? Icons.battery_charging_full_rounded
                        : Icons.battery_std_rounded,
                    label: '${t.displayName}  ${t.batteryPercent ?? '--'}%',
                    color: color,
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. Full Device Telemetry Widget
// ---------------------------------------------------------------------------

class _DeviceTelemetryHomeWidget extends ConsumerWidget {
  const _DeviceTelemetryHomeWidget({required this.size});
  final HomeWidgetSize size;

  String _formatUptime(int seconds) {
    if (seconds <= 0) return '--';
    final hours = seconds ~/ 3600;
    final mins = (seconds % 3600) ~/ 60;
    if (hours >= 24) return '${hours ~/ 24}d ${hours % 24}h';
    if (hours > 0) return '${hours}h ${mins}m';
    return '${mins}m';
  }

  Widget _metrics(BuildContext context, DeviceTelemetry tel) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (tel.batteryPercent != null)
          StatusPill(
            icon: tel.isCharging == true
                ? Icons.battery_charging_full_rounded
                : Icons.battery_std_rounded,
            label:
                '${tel.batteryPercent}%${tel.batteryStatus != null ? ' • ${tel.batteryStatus}' : ''}',
            color: tel.isLowBattery
                ? theme.colorScheme.error
                : theme.colorScheme.onSurfaceVariant,
          ),
        if (tel.cpuUsagePercent != null)
          StatusPill(
            icon: Icons.memory_rounded,
            label: 'CPU ${tel.cpuUsagePercent!.toStringAsFixed(0)}%',
            color: theme.colorScheme.onSurfaceVariant,
          ),
        if (tel.cpuTemperatureC != null)
          StatusPill(
            icon: Icons.thermostat_rounded,
            label: '${tel.cpuTemperatureC!.toStringAsFixed(0)}°C',
            color: tel.cpuTemperatureC! >= 85
                ? MeshDropColors.warning
                : theme.colorScheme.onSurfaceVariant,
          ),
        if (tel.totalMemoryBytes > 0)
          StatusPill(
            icon: Icons.dns_outlined,
            label:
                'RAM ${FileUtils.formatBytes(tel.usedMemoryBytes)} / ${FileUtils.formatBytes(tel.totalMemoryBytes)}',
            color: theme.colorScheme.onSurfaceVariant,
          ),
        if (tel.totalStorageBytes > 0 && size != HomeWidgetSize.compact)
          StatusPill(
            icon: Icons.storage_rounded,
            label: '${FileUtils.formatBytes(tel.availableStorageBytes)} free',
            color: theme.colorScheme.onSurfaceVariant,
          ),
        if (tel.uptimeSeconds > 0 && size == HomeWidgetSize.expanded)
          StatusPill(
            icon: Icons.schedule_rounded,
            label: 'Up ${_formatUptime(tel.uptimeSeconds)}',
            color: theme.colorScheme.onSurfaceVariant,
          ),
        if (tel.networkType != null)
          StatusPill(
            icon: Icons.wifi_rounded,
            label: tel.networkName != null
                ? '${tel.networkType} (${tel.networkName})'
                : tel.networkType!,
            color: theme.colorScheme.onSurfaceVariant,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final eco =
        ref.watch(ecosystemStateProvider).value ?? const EcosystemState();
    final timeFmt = DateFormat('HH:mm:ss');
    final devices = <DeviceTelemetry>[
      if (eco.localTelemetry != null) eco.localTelemetry!,
      ...eco.remoteTelemetry.values,
    ];

    return Card(
      child: Padding(
        padding: _cardPadding(size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Device Telemetry',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (eco.lastSyncedAt != null)
                  Text(
                    timeFmt.format(eco.lastSyncedAt!),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (devices.isEmpty)
              Text(
                'Telemetry will appear as devices come online.',
                style: theme.textTheme.bodySmall,
              )
            else
              for (var i = 0; i < devices.length; i++) ...[
                if (i > 0) ...[
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 16),
                ],
                Row(
                  children: [
                    DevicePlatformIcon(platform: devices[i].platform, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            devices[i].displayName,
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            devices[i].osVersion,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _metrics(context, devices[i]),
              ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. Step Count Live Widget
// ---------------------------------------------------------------------------

class _StepCountHomeWidget extends ConsumerWidget {
  const _StepCountHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final eco =
        ref.watch(ecosystemStateProvider).value ?? const EcosystemState();
    final health = eco.primaryHealth;

    return Card(
      child: Padding(
        padding: _cardPadding(size),
        child: health != null && health.permissionGranted
            ? Row(
                children: [
                  GoalProgressRing(
                    progress: health.goalProgress,
                    color: theme.colorScheme.primary,
                    centerValue: '${health.todaySteps}',
                    centerSubtitle: 'steps',
                    size: size == HomeWidgetSize.compact ? 92 : 112,
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Step Count', style: theme.textTheme.titleLarge),
                        const SizedBox(height: 4),
                        Text(
                          'Goal ${health.dailyStepGoal} • ${health.deviceName}',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (health.todayDistanceMeters != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${(health.todayDistanceMeters! / 1000).toStringAsFixed(2)} km today',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  const LiquidGlassIconBadge(
                    icon: Icons.directions_walk_rounded,
                    size: 46,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Step Count', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          'Grant Health / Activity permission on Insights to count steps live.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go('/insights'),
                    child: const Text('Setup'),
                  ),
                ],
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 6. Screen Time Live Widget
// ---------------------------------------------------------------------------

class _ScreenTimeHomeWidget extends ConsumerWidget {
  const _ScreenTimeHomeWidget({required this.size});
  final HomeWidgetSize size;

  String _fmt(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final m = seconds ~/ 60;
    final h = m ~/ 60;
    return h > 0 ? '${h}h ${m % 60}m' : '${m}m';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final eco =
        ref.watch(ecosystemStateProvider).value ?? const EcosystemState();
    final merged = eco.mergedActivity;

    return Card(
      child: Padding(
        padding: _cardPadding(size),
        child: Row(
          children: [
            const LiquidGlassIconBadge(
              icon: Icons.hourglass_bottom_rounded,
              size: 44,
              iconSize: 21,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Screen Time', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    'Goal ${_fmt(eco.dailyScreenGoalMinutes * 60)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Text(
              _fmt(merged.mergedTotalSeconds),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 7. Tasks Live Widget
// ---------------------------------------------------------------------------

class _TasksHomeWidget extends ConsumerWidget {
  const _TasksHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final open = tasks
        .where((t) => !t.completed && t.parentTaskId == null)
        .toList();
    final limit = switch (size) {
      HomeWidgetSize.compact => 3,
      HomeWidgetSize.standard => 5,
      HomeWidgetSize.expanded => 8,
    };

    return Card(
      child: Padding(
        padding: _cardPadding(size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tasks (${open.length})',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/workspace'),
                  child: const Text('All'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (open.isEmpty)
              Text(
                'No pending tasks. Add one from Workspace or Assistant.',
                style: theme.textTheme.bodySmall,
              )
            else
              for (final task in open.take(limit))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Checkbox(
                    value: task.completed,
                    onChanged: (_) => ref
                        .read(productivityServiceProvider)
                        .toggleTaskCompleted(task),
                  ),
                  title: Text(task.title, style: theme.textTheme.bodyLarge),
                  subtitle: Text(
                    '${task.project} • ${task.priorityLabel}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 8. Goals Live Widget
// ---------------------------------------------------------------------------

class _GoalsHomeWidget extends ConsumerWidget {
  const _GoalsHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final goals = ref.watch(goalsProvider).value ?? const <GoalItem>[];
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final eco = ref.watch(ecosystemStateProvider).value;
    final svc = ref.read(productivityServiceProvider);

    return Card(
      child: Padding(
        padding: _cardPadding(size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Goals', style: theme.textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () => context.go('/workspace?tab=goals'),
                  child: const Text('Manage'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (goals.isEmpty)
              Text(
                'Create numerical, duration, or auto-tracked goals in Workspace.',
                style: theme.textTheme.bodySmall,
              )
            else
              for (final g in goals.take(
                size == HomeWidgetSize.compact ? 2 : 4,
              )) ...[
                Builder(
                  builder: (_) {
                    final val = svc.resolveGoalCurrentValue(
                      g,
                      eco: eco,
                      tasks: tasks,
                    );
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  g.title,
                                  style: theme.textTheme.titleMedium,
                                ),
                              ),
                              Text(
                                '${val.toStringAsFixed(val == val.roundToDouble() ? 0 : 1)} / ${g.targetValue.toStringAsFixed(0)} ${g.unit}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: g.progressFor(val),
                            minHeight: 6,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 9. Habits Streak Widget
// ---------------------------------------------------------------------------

class _HabitsHomeWidget extends ConsumerWidget {
  const _HabitsHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final habits = ref.watch(habitsProvider).value ?? const <HabitItem>[];
    final today = DateTime.now();

    return Card(
      child: Padding(
        padding: _cardPadding(size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Habits', style: theme.textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () => context.go('/workspace?tab=habits'),
                  child: const Text('All'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (habits.isEmpty)
              Text(
                'Track daily or weekly habits and streaks from Workspace.',
                style: theme.textTheme.bodySmall,
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: habits.take(6).map((h) {
                  final done = h.isCompletedOn(today);
                  final streak = h.currentStreak(today);
                  return FilterChip(
                    selected: done,
                    label: Text('${h.title}  •  ${streak}d'),
                    onSelected: (_) => ref
                        .read(productivityServiceProvider)
                        .toggleHabitForDate(h, today),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 10. Calendar 7-Day Strip Widget
// ---------------------------------------------------------------------------

class _CalendarHomeWidget extends ConsumerWidget {
  const _CalendarHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);

    return Card(
      child: Padding(
        padding: _cardPadding(size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              DateFormat('MMMM yyyy').format(today),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            Row(
              children: List.generate(7, (i) {
                final day = start.add(Duration(days: i));
                final iso = HabitItem.dateIso(day);
                final count = tasks
                    .where(
                      (t) =>
                          !t.completed &&
                          t.dueAt != null &&
                          HabitItem.dateIso(t.dueAt!) == iso,
                    )
                    .length;
                final isToday = i == 0;
                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: isToday
                          ? theme.colorScheme.primary
                          : theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: theme.colorScheme.outline),
                    ),
                    child: Column(
                      children: [
                        Text(
                          DateFormat('E').format(day).substring(0, 2),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isToday
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${day.day}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: isToday
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                        if (count > 0) ...[
                          const SizedBox(height: 3),
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isToday
                                  ? theme.colorScheme.onPrimary
                                  : theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 11. Countdown Widget
// ---------------------------------------------------------------------------

class _CountdownHomeWidget extends ConsumerWidget {
  const _CountdownHomeWidget({required this.size});
  final HomeWidgetSize size;

  Future<void> _addCountdown(BuildContext context, WidgetRef ref) async {
    final titleCtrl = TextEditingController();
    var daysAhead = 7;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Countdown'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Event title'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Days from today:'),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: () => setState(
                      () => daysAhead = (daysAhead - 1).clamp(1, 3650),
                    ),
                  ),
                  Text('$daysAhead'),
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () => setState(
                      () => daysAhead = (daysAhead + 1).clamp(1, 3650),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await ref
          .read(productivityServiceProvider)
          .createCountdown(
            title: titleCtrl.text.trim(),
            targetAt: DateTime.now().add(Duration(days: daysAhead)),
          );
    }
    titleCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final items =
        ref.watch(countdownsProvider).value ?? const <CountdownModel>[];
    final now = DateTime.now();

    return Card(
      child: Padding(
        padding: _cardPadding(size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Countdowns', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  icon: const Icon(Icons.add_rounded),
                  onPressed: () => _addCountdown(context, ref),
                ),
              ],
            ),
            if (items.isEmpty)
              Text(
                'Add a target date countdown.',
                style: theme.textTheme.bodySmall,
              )
            else
              for (final item in items.take(3))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(item.title, style: theme.textTheme.titleMedium),
                  subtitle: Text(
                    DateFormat('MMM d, y').format(item.targetAt),
                    style: theme.textTheme.bodySmall,
                  ),
                  trailing: Text(
                    '${item.targetAt.difference(now).inDays.clamp(0, 9999)}d',
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 12. Quick Notes Widget
// ---------------------------------------------------------------------------

class _QuickNotesHomeWidget extends ConsumerStatefulWidget {
  const _QuickNotesHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  ConsumerState<_QuickNotesHomeWidget> createState() =>
      _QuickNotesHomeWidgetState();
}

class _QuickNotesHomeWidgetState extends ConsumerState<_QuickNotesHomeWidget> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _saveQuick() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    await ref
        .read(productivityServiceProvider)
        .createNote(
          title: text.length > 36 ? '${text.substring(0, 36)}...' : text,
          content: text,
          noteType: 'quick',
        );
    _ctrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final notes = ref.watch(notesProvider).value ?? const <NoteItem>[];

    return Card(
      child: Padding(
        padding: _cardPadding(widget.size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Quick Notes', style: theme.textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () => context.go('/workspace?tab=notes'),
                  child: const Text('All'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    decoration: const InputDecoration(
                      hintText: 'Capture a quick thought...',
                    ),
                    onSubmitted: (_) => _saveQuick(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _saveQuick, child: const Text('Save')),
              ],
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final n in notes.take(
                widget.size == HomeWidgetSize.compact ? 2 : 3,
              ))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    '• ${n.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 13. Focus Timer Widget (Real Pomodoro Timer)
// ---------------------------------------------------------------------------

class _FocusTimerHomeWidget extends StatefulWidget {
  const _FocusTimerHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  State<_FocusTimerHomeWidget> createState() => _FocusTimerHomeWidgetState();
}

class _FocusTimerHomeWidgetState extends State<_FocusTimerHomeWidget> {
  int _presetMinutes = 25;
  int _remainingSeconds = 25 * 60;
  bool _running = false;
  Timer? _timer;

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
    } else {
      setState(() => _running = true);
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_remainingSeconds <= 1) {
          _timer?.cancel();
          setState(() {
            _remainingSeconds = 0;
            _running = false;
          });
        } else {
          setState(() => _remainingSeconds--);
        }
      });
    }
  }

  void _selectPreset(int minutes) {
    _timer?.cancel();
    setState(() {
      _presetMinutes = minutes;
      _remainingSeconds = minutes * 60;
      _running = false;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mins = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (_remainingSeconds % 60).toString().padLeft(2, '0');

    return Card(
      child: Padding(
        padding: _cardPadding(widget.size),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Focus Timer', style: theme.textTheme.titleLarge),
                ),
                Text(
                  '$mins:$secs',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: _toggle,
                  child: Text(_running ? 'Pause' : 'Start'),
                ),
                OutlinedButton(
                  onPressed: () => _selectPreset(_presetMinutes),
                  child: const Text('Reset'),
                ),
                for (final m in const [15, 25, 50])
                  ChoiceChip(
                    selected: _presetMinutes == m,
                    label: Text('${m}m'),
                    onSelected: (_) => _selectPreset(m),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 14. Recent Transfers & Received Text Widget
// ---------------------------------------------------------------------------

class _RecentTransfersHomeWidget extends ConsumerWidget {
  const _RecentTransfersHomeWidget({required this.size});
  final HomeWidgetSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final active =
        ref.watch(activeTransfersProvider).value ?? const <TransferSession>[];
    final history =
        ref.watch(transferHistoryProvider).value ?? const <TransferSession>[];
    final receivedTexts = ref.watch(receivedTextsProvider);
    final combined = active.isNotEmpty ? active : history.take(3).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final msg in receivedTexts) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Received text from ${msg.senderDisplayName}',
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 19),
                        onPressed: () => ref
                            .read(receivedTextsProvider.notifier)
                            .dismiss(msg.messageId),
                      ),
                    ],
                  ),
                  SelectableText(msg.text, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: msg.text));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied to clipboard.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          child: Padding(
            padding: _cardPadding(size),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Recent Transfers',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go('/history'),
                      child: const Text('History'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (combined.isEmpty)
                  Text(
                    'No local transfers yet. Pair a device to send files over Wi-Fi.',
                    style: theme.textTheme.bodySmall,
                  )
                else
                  for (final s in combined.take(3))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TransferSessionCard(session: s),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// Phase 6: Customize Home Layout Dialog (Drag-and-Drop, Resize, Visibility,
// Widget Preview, Multiple Saved Layouts, Independent Phone/Desktop, Reset)
// ============================================================================

class CustomizeHomeLayoutDialog extends ConsumerStatefulWidget {
  const CustomizeHomeLayoutDialog({
    super.key,
    required this.formFactor,
    required this.layouts,
    required this.activeLayout,
  });

  final String formFactor;
  final List<HomeLayoutModel> layouts;
  final HomeLayoutModel activeLayout;

  @override
  ConsumerState<CustomizeHomeLayoutDialog> createState() =>
      _CustomizeHomeLayoutDialogState();
}

class _CustomizeHomeLayoutDialogState
    extends ConsumerState<CustomizeHomeLayoutDialog> {
  late HomeLayoutModel _editing;
  late List<HomeWidgetPlacement> _items;

  @override
  void initState() {
    super.initState();
    _editing = widget.activeLayout;
    _items = List<HomeWidgetPlacement>.from(widget.activeLayout.widgets);
    // Ensure any newly registered widgets appear in the list so user can preview & enable them.
    final present = _items.map((e) => e.widgetType).toSet();
    for (final def in HomeWidgetRegistry.all) {
      if (!present.contains(def.type)) {
        _items.add(
          HomeWidgetPlacement(
            instanceId: '${widget.formFactor}_${def.type}',
            widgetType: def.type,
            size: def.defaultSize,
            visible: false,
            order: _items.length,
          ),
        );
      }
    }
  }

  Future<void> _saveCurrent() async {
    final reordered = [
      for (var i = 0; i < _items.length; i++) _items[i].copyWith(order: i),
    ];
    await ref
        .read(productivityServiceProvider)
        .saveLayout(
          _editing.copyWith(
            isActive: true,
            widgets: reordered,
            updatedAt: DateTime.now(),
          ),
        );
  }

  Future<void> _saveAsNewLayout() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save New Layout'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Layout name'),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return;
    final reordered = [
      for (var i = 0; i < _items.length; i++) _items[i].copyWith(order: i),
    ];
    await ref
        .read(productivityServiceProvider)
        .createCustomLayout(
          name: name,
          formFactor: widget.formFactor,
          widgets: reordered,
        );
    if (mounted) Navigator.of(context).pop();
  }

  void _showPreview(HomeWidgetDefinition def) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            LiquidGlassIconBadge(icon: def.icon, size: 38, iconSize: 19),
            const SizedBox(width: 12),
            Expanded(child: Text(def.title)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(def.description),
            const SizedBox(height: 12),
            StatusPill(
              label: 'Category: ${def.category}',
              color: Theme.of(ctx).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            StatusPill(
              label: 'Default size: ${def.defaultSize.label}',
              color: Theme.of(ctx).colorScheme.onSurfaceVariant,
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close Preview'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: LiquidGlassSurface(
          padding: const EdgeInsets.all(22),
          borderRadius: 28,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Customize ${widget.formFactor == 'desktop' ? 'Desktop' : 'Phone'} Home',
                          style: theme.textTheme.titleLarge,
                        ),
                        Text(
                          'Drag handles to reorder, resize, preview, or switch layouts',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final l in widget.layouts) ...[
                      ChoiceChip(
                        selected: l.id == _editing.id,
                        label: Text(l.name),
                        onSelected: (_) {
                          setState(() {
                            _editing = l;
                            _items = List<HomeWidgetPlacement>.from(l.widgets);
                          });
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Save As'),
                      onPressed: _saveAsNewLayout,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ReorderableListView.builder(
                  itemCount: _items.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setState(() {
                      final item = _items.removeAt(oldIndex);
                      _items.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (ctx, i) {
                    final item = _items[i];
                    final def = HomeWidgetRegistry.byType(item.widgetType);
                    return Container(
                      key: ValueKey(item.instanceId),
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: theme.colorScheme.outline),
                      ),
                      child: Row(
                        children: [
                          Switch(
                            value: item.visible,
                            onChanged: (v) => setState(() {
                              _items[i] = item.copyWith(visible: v);
                            }),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  def?.title ?? item.widgetType,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontSize: 15.5,
                                  ),
                                ),
                                Text(
                                  item.size.label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (def != null)
                            IconButton(
                              tooltip: 'Preview widget',
                              icon: const Icon(
                                Icons.visibility_outlined,
                                size: 19,
                              ),
                              onPressed: () => _showPreview(def),
                            ),
                          IconButton(
                            tooltip:
                                'Cycle size (Compact / Standard / Expanded)',
                            icon: const Icon(
                              Icons.aspect_ratio_rounded,
                              size: 19,
                            ),
                            onPressed: () {
                              final nextIdx =
                                  (item.size.index + 1) %
                                  HomeWidgetSize.values.length;
                              setState(() {
                                _items[i] = item.copyWith(
                                  size: HomeWidgetSize.values[nextIdx],
                                );
                              });
                            },
                          ),
                          const SizedBox(
                            width: 24,
                          ), // space for reorder drag handle
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  TextButton(
                    onPressed: () async {
                      await ref
                          .read(productivityServiceProvider)
                          .resetLayoutToDefault(widget.formFactor);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    child: const Text('Reset Default'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () async {
                      await _saveCurrent();
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    child: const Text('Apply Layout'),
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
