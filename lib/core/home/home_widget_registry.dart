import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/shared/models/companion_models.dart';

/// Metadata definition for an extensible homepage widget in [HomeWidgetRegistry].
class HomeWidgetDefinition {
  const HomeWidgetDefinition({
    required this.type,
    required this.title,
    required this.description,
    required this.icon,
    required this.category,
    this.defaultSize = HomeWidgetSize.standard,
  });

  final String type;
  final String title;
  final String description;
  final IconData icon;
  final String category;
  final HomeWidgetSize defaultSize;
}

/// Extensible registry of all Phase 6 functional homepage widgets and default
/// phone/desktop layouts.
class HomeWidgetRegistry {
  HomeWidgetRegistry._();

  static const String clock = 'clock';
  static const String calendar = 'calendar';
  static const String tasks = 'tasks';
  static const String goals = 'goals';
  static const String habits = 'habits';
  static const String stepCount = 'step_count';
  static const String screenTime = 'screen_time';
  static const String deviceBattery = 'device_battery';
  static const String deviceTelemetry = 'device_telemetry';
  static const String countdown = 'countdown';
  static const String quickNotes = 'quick_notes';
  static const String focusTimer = 'focus_timer';
  static const String recentTransfers = 'recent_transfers';
  static const String quickSharing = 'quick_sharing';

  static final List<HomeWidgetDefinition> _definitions = <HomeWidgetDefinition>[
    const HomeWidgetDefinition(
      type: clock,
      title: 'Clock',
      description: 'Live digital time, date, and localized day indicator',
      icon: Icons.schedule_rounded,
      category: 'Essentials',
      defaultSize: HomeWidgetSize.compact,
    ),
    const HomeWidgetDefinition(
      type: quickSharing,
      title: 'Quick Sharing & Actions',
      description: 'Customizable quick actions for sending files/text, tasks, notes, and drop target',
      icon: Icons.bolt_rounded,
      category: 'Connectivity',
      defaultSize: HomeWidgetSize.standard,
    ),
    const HomeWidgetDefinition(
      type: deviceBattery,
      title: 'Device Battery',
      description:
          'Live battery and charging status across this and paired devices',
      icon: Icons.battery_std_rounded,
      category: 'Devices',
      defaultSize: HomeWidgetSize.compact,
    ),
    const HomeWidgetDefinition(
      type: deviceTelemetry,
      title: 'Device Telemetry',
      description:
          'Real CPU, temperature, RAM, storage, uptime, and Wi-Fi metrics',
      icon: Icons.memory_rounded,
      category: 'Devices',
      defaultSize: HomeWidgetSize.expanded,
    ),
    const HomeWidgetDefinition(
      type: tasks,
      title: 'Tasks',
      description:
          'Today and upcoming tasks with one-tap completion and quick add',
      icon: Icons.check_circle_outline_rounded,
      category: 'Productivity',
      defaultSize: HomeWidgetSize.standard,
    ),
    const HomeWidgetDefinition(
      type: goals,
      title: 'Goals',
      description:
          'Active numeric, duration, and auto-tracked goals with progress bars',
      icon: Icons.flag_outlined,
      category: 'Productivity',
      defaultSize: HomeWidgetSize.standard,
    ),
    const HomeWidgetDefinition(
      type: habits,
      title: 'Habits',
      description: 'Daily and weekly habit streaks with instant today check-in',
      icon: Icons.local_fire_department_outlined,
      category: 'Productivity',
      defaultSize: HomeWidgetSize.standard,
    ),
    const HomeWidgetDefinition(
      type: stepCount,
      title: 'Step Count',
      description: 'Real-time live step counter, distance, and daily goal ring',
      icon: Icons.directions_walk_rounded,
      category: 'Health & Wellbeing',
      defaultSize: HomeWidgetSize.standard,
    ),
    const HomeWidgetDefinition(
      type: screenTime,
      title: 'Screen Time',
      description:
          'Overlap-aware combined active screen time across authorized devices',
      icon: Icons.hourglass_bottom_rounded,
      category: 'Health & Wellbeing',
      defaultSize: HomeWidgetSize.compact,
    ),
    const HomeWidgetDefinition(
      type: calendar,
      title: 'Calendar',
      description:
          'Interactive 7-day calendar strip showing due tasks and reminders',
      icon: Icons.calendar_today_rounded,
      category: 'Productivity',
      defaultSize: HomeWidgetSize.standard,
    ),
    const HomeWidgetDefinition(
      type: countdown,
      title: 'Countdown',
      description:
          'Live countdowns to upcoming exams, launches, or personal events',
      icon: Icons.timer_outlined,
      category: 'Essentials',
      defaultSize: HomeWidgetSize.compact,
    ),
    const HomeWidgetDefinition(
      type: quickNotes,
      title: 'Quick Notes',
      description:
          'Pinned notes and one-line quick capture straight to local storage',
      icon: Icons.sticky_note_2_outlined,
      category: 'Productivity',
      defaultSize: HomeWidgetSize.standard,
    ),
    const HomeWidgetDefinition(
      type: focusTimer,
      title: 'Focus Timer',
      description: 'Distraction-free Pomodoro focus timer (15m / 25m / 50m)',
      icon: Icons.center_focus_strong_outlined,
      category: 'Productivity',
      defaultSize: HomeWidgetSize.compact,
    ),
    const HomeWidgetDefinition(
      type: recentTransfers,
      title: 'Recent Transfers',
      description:
          'Live file transfers, received text snippets, and quick open',
      icon: Icons.swap_horiz_rounded,
      category: 'Connectivity',
      defaultSize: HomeWidgetSize.standard,
    ),
  ];

  static List<HomeWidgetDefinition> get all => List.unmodifiable(_definitions);

  /// Allows future modules/plugins to register additional widgets dynamically.
  static void register(HomeWidgetDefinition def) {
    _definitions.removeWhere((d) => d.type == def.type);
    _definitions.add(def);
  }

  static HomeWidgetDefinition? byType(String type) {
    for (final d in _definitions) {
      if (d.type == type) return d;
    }
    return null;
  }

  static List<HomeWidgetPlacement> defaultWidgetsFor(String formFactor) {
    final orderedTypes = formFactor == 'desktop'
        ? const <String>[
            clock,
            quickSharing,
            deviceTelemetry,
            tasks,
            habits,
            goals,
            quickNotes,
            focusTimer,
            stepCount,
            screenTime,
            recentTransfers,
            calendar,
            countdown,
            deviceBattery,
          ]
        : const <String>[
            clock,
            quickSharing,
            deviceBattery,
            stepCount,
            tasks,
            habits,
            deviceTelemetry,
            screenTime,
            quickNotes,
            goals,
            recentTransfers,
            focusTimer,
            calendar,
            countdown,
          ];

    // Keep default visible list crisp and uncluttered (user can toggle more on!)
    final initiallyVisible = formFactor == 'desktop'
        ? const <String>{
            clock,
            quickSharing,
            deviceTelemetry,
            tasks,
            habits,
            quickNotes,
            stepCount,
            recentTransfers,
          }
        : const <String>{
            clock,
            quickSharing,
            deviceBattery,
            stepCount,
            tasks,
            deviceTelemetry,
            recentTransfers,
          };

    return [
      for (var i = 0; i < orderedTypes.length; i++)
        HomeWidgetPlacement(
          instanceId: '${formFactor}_${orderedTypes[i]}',
          widgetType: orderedTypes[i],
          size: byType(orderedTypes[i])?.defaultSize ?? HomeWidgetSize.standard,
          visible: initiallyVisible.contains(orderedTypes[i]),
          order: i,
        ),
    ];
  }

  static HomeLayoutModel defaultLayoutFor(String formFactor) {
    return HomeLayoutModel(
      id: 'default_$formFactor',
      name: 'Default',
      formFactor: formFactor,
      isActive: true,
      widgets: defaultWidgetsFor(formFactor),
      updatedAt: DateTime.now(),
    );
  }

  static HomeLayoutModel focusLayoutFor(String formFactor) {
    const focusVisible = <String>{
      clock,
      focusTimer,
      tasks,
      habits,
      quickNotes,
      screenTime,
    };
    final base = defaultWidgetsFor(formFactor);
    return HomeLayoutModel(
      id: 'focus_$formFactor',
      name: 'Focus',
      formFactor: formFactor,
      isActive: false,
      widgets: [
        for (var i = 0; i < base.length; i++)
          base[i].copyWith(visible: focusVisible.contains(base[i].widgetType)),
      ],
      updatedAt: DateTime.now(),
    );
  }
}
