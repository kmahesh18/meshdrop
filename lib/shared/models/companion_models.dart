import 'dart:convert';

/// Phase 6: Local user profile & visual personalization preferences.
class UserProfileModel {
  const UserProfileModel({
    this.displayName = 'You',
    this.avatarText = 'M',
    this.avatarImagePath,
    this.customGreeting,
    this.accentColorValue = 0xFFFFFFFF, // Pure monochrome white default
    this.fontScale = 1.0,
    this.wallpaperPath,
    this.wallpaperOpacity = 0.22,
    this.pureOledBlack = true,
    this.quickActions = const <String>[
      'send_files',
      'send_text',
      'new_task',
      'new_note',
      'focus_timer',
      'assistant',
    ],
    this.quietHoursEnabled = false,
    this.quietStartHour = 22,
    this.quietEndHour = 7,
  });

  final String displayName;
  final String avatarText;
  final String? avatarImagePath;
  final String? customGreeting;
  final int accentColorValue;
  final double fontScale;
  final String? wallpaperPath;
  final double wallpaperOpacity;
  final bool pureOledBlack;
  final List<String> quickActions;
  final bool quietHoursEnabled;
  final int quietStartHour;
  final int quietEndHour;

  String resolvedGreeting(DateTime now) {
    final override = customGreeting?.trim();
    if (override != null && override.isNotEmpty) return override;
    final h = now.hour;
    if (h < 5) return 'Late night, $displayName';
    if (h < 12) return 'Good morning, $displayName';
    if (h < 17) return 'Good afternoon, $displayName';
    if (h < 22) return 'Good evening, $displayName';
    return 'Good night, $displayName';
  }

  UserProfileModel copyWith({
    String? displayName,
    String? avatarText,
    String? avatarImagePath,
    bool clearAvatarImage = false,
    String? customGreeting,
    bool clearCustomGreeting = false,
    int? accentColorValue,
    double? fontScale,
    String? wallpaperPath,
    bool clearWallpaper = false,
    double? wallpaperOpacity,
    bool? pureOledBlack,
    List<String>? quickActions,
    bool? quietHoursEnabled,
    int? quietStartHour,
    int? quietEndHour,
  }) {
    return UserProfileModel(
      displayName: displayName ?? this.displayName,
      avatarText: avatarText ?? this.avatarText,
      avatarImagePath: clearAvatarImage
          ? null
          : (avatarImagePath ?? this.avatarImagePath),
      customGreeting: clearCustomGreeting
          ? null
          : (customGreeting ?? this.customGreeting),
      accentColorValue: accentColorValue ?? this.accentColorValue,
      fontScale: fontScale ?? this.fontScale,
      wallpaperPath: clearWallpaper
          ? null
          : (wallpaperPath ?? this.wallpaperPath),
      wallpaperOpacity: wallpaperOpacity ?? this.wallpaperOpacity,
      pureOledBlack: pureOledBlack ?? this.pureOledBlack,
      quickActions: quickActions ?? this.quickActions,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietStartHour: quietStartHour ?? this.quietStartHour,
      quietEndHour: quietEndHour ?? this.quietEndHour,
    );
  }

  Map<String, dynamic> toJson() => {
    'displayName': displayName,
    'avatarText': avatarText,
    'avatarImagePath': avatarImagePath,
    'customGreeting': customGreeting,
    'accentColorValue': accentColorValue,
    'fontScale': fontScale,
    'wallpaperPath': wallpaperPath,
    'wallpaperOpacity': wallpaperOpacity,
    'pureOledBlack': pureOledBlack,
    'quickActions': quickActions,
    'quietHoursEnabled': quietHoursEnabled,
    'quietStartHour': quietStartHour,
    'quietEndHour': quietEndHour,
  };

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    return UserProfileModel(
      displayName: json['displayName']?.toString() ?? 'You',
      avatarText: json['avatarText']?.toString() ?? 'M',
      avatarImagePath: json['avatarImagePath'] as String?,
      customGreeting: json['customGreeting'] as String?,
      accentColorValue:
          (json['accentColorValue'] as num?)?.toInt() ?? 0xFFFFFFFF,
      fontScale: ((json['fontScale'] as num?)?.toDouble() ?? 1.0).clamp(
        0.88,
        1.22,
      ),
      wallpaperPath: json['wallpaperPath'] as String?,
      wallpaperOpacity: ((json['wallpaperOpacity'] as num?)?.toDouble() ?? 0.22)
          .clamp(0.05, 0.65),
      pureOledBlack: json['pureOledBlack'] as bool? ?? true,
      quickActions:
          ((json['quickActions'] as List?) ?? const [])
              .map((e) => e.toString())
              .toList()
              .isEmpty
          ? const [
              'send_files',
              'send_text',
              'new_task',
              'new_note',
              'focus_timer',
              'assistant',
            ]
          : ((json['quickActions'] as List?) ?? const [])
                .map((e) => e.toString())
                .toList(),
      quietHoursEnabled: json['quietHoursEnabled'] as bool? ?? false,
      quietStartHour: (json['quietStartHour'] as num?)?.toInt() ?? 22,
      quietEndHour: (json['quietEndHour'] as num?)?.toInt() ?? 7,
    );
  }
}

/// Phase 6: Widget sizing classes for personalized Home layouts.
enum HomeWidgetSize {
  compact,
  standard,
  expanded;

  String get label => switch (this) {
    HomeWidgetSize.compact => 'Compact',
    HomeWidgetSize.standard => 'Standard',
    HomeWidgetSize.expanded => 'Expanded',
  };

  static HomeWidgetSize fromString(String? raw) => HomeWidgetSize.values
      .firstWhere((e) => e.name == raw, orElse: () => HomeWidgetSize.standard);
}

/// Phase 6: Single widget placement inside a saved homepage layout.
class HomeWidgetPlacement {
  const HomeWidgetPlacement({
    required this.instanceId,
    required this.widgetType,
    this.size = HomeWidgetSize.standard,
    this.visible = true,
    this.order = 0,
  });

  final String instanceId;
  final String widgetType;
  final HomeWidgetSize size;
  final bool visible;
  final int order;

  HomeWidgetPlacement copyWith({
    HomeWidgetSize? size,
    bool? visible,
    int? order,
  }) {
    return HomeWidgetPlacement(
      instanceId: instanceId,
      widgetType: widgetType,
      size: size ?? this.size,
      visible: visible ?? this.visible,
      order: order ?? this.order,
    );
  }

  Map<String, dynamic> toJson() => {
    'instanceId': instanceId,
    'widgetType': widgetType,
    'size': size.name,
    'visible': visible,
    'order': order,
  };

  factory HomeWidgetPlacement.fromJson(Map<String, dynamic> json) {
    return HomeWidgetPlacement(
      instanceId: json['instanceId']?.toString() ?? '',
      widgetType: json['widgetType']?.toString() ?? 'clock',
      size: HomeWidgetSize.fromString(json['size']?.toString()),
      visible: json['visible'] as bool? ?? true,
      order: (json['order'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Phase 6: Named homepage layout persisted independently for `phone` and `desktop`.
class HomeLayoutModel {
  const HomeLayoutModel({
    required this.id,
    required this.name,
    required this.formFactor,
    required this.isActive,
    required this.widgets,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String formFactor; // 'phone' | 'desktop'
  final bool isActive;
  final List<HomeWidgetPlacement> widgets;
  final DateTime updatedAt;

  HomeLayoutModel copyWith({
    String? name,
    bool? isActive,
    List<HomeWidgetPlacement>? widgets,
    DateTime? updatedAt,
  }) {
    return HomeLayoutModel(
      id: id,
      name: name ?? this.name,
      formFactor: formFactor,
      isActive: isActive ?? this.isActive,
      widgets: widgets ?? this.widgets,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  String encodeWidgets() => jsonEncode(widgets.map((w) => w.toJson()).toList());

  static List<HomeWidgetPlacement> decodeWidgets(String raw) {
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(HomeWidgetPlacement.fromJson)
          .toList()
        ..sort((a, b) => a.order.compareTo(b.order));
    } catch (_) {
      return const [];
    }
  }
}

// ============================================================================
// Phase 7: Local Personal Productivity Domain Models (UUID + Version + Tombstone)
// ============================================================================

class TaskItem {
  const TaskItem({
    required this.id,
    this.parentTaskId,
    required this.title,
    this.notes = '',
    this.project = 'Personal',
    this.category = 'General',
    this.priority = 1, // 0=Low, 1=Medium, 2=High, 3=Urgent
    this.labels = const <String>[],
    this.dueAt,
    this.recurrenceRule = 'none', // none|daily|weekly|monthly
    this.reminderAt,
    this.completed = false,
    this.completedAt,
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
    this.deletedAt,
  });

  final String id;
  final String? parentTaskId;
  final String title;
  final String notes;
  final String project;
  final String category;
  final int priority;
  final List<String> labels;
  final DateTime? dueAt;
  final String recurrenceRule;
  final DateTime? reminderAt;
  final bool completed;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  String get priorityLabel => switch (priority) {
    0 => 'Low',
    2 => 'High',
    3 => 'Urgent',
    _ => 'Normal',
  };

  TaskItem copyWith({
    String? title,
    String? notes,
    String? project,
    String? category,
    int? priority,
    List<String>? labels,
    DateTime? dueAt,
    bool clearDueAt = false,
    String? recurrenceRule,
    DateTime? reminderAt,
    bool clearReminderAt = false,
    bool? completed,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? updatedAt,
    int? version,
    DateTime? deletedAt,
  }) {
    return TaskItem(
      id: id,
      parentTaskId: parentTaskId,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      project: project ?? this.project,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      labels: labels ?? this.labels,
      dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
      recurrenceRule: recurrenceRule ?? this.recurrenceRule,
      reminderAt: clearReminderAt ? null : (reminderAt ?? this.reminderAt),
      completed: completed ?? this.completed,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'parentTaskId': parentTaskId,
    'title': title,
    'notes': notes,
    'project': project,
    'category': category,
    'priority': priority,
    'labels': labels,
    'dueAt': dueAt?.toUtc().toIso8601String(),
    'recurrenceRule': recurrenceRule,
    'reminderAt': reminderAt?.toUtc().toIso8601String(),
    'completed': completed,
    'completedAt': completedAt?.toUtc().toIso8601String(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'version': version,
    'deletedAt': deletedAt?.toUtc().toIso8601String(),
  };

  factory TaskItem.fromJson(Map<String, dynamic> json) {
    return TaskItem(
      id: json['id']?.toString() ?? '',
      parentTaskId: json['parentTaskId'] as String?,
      title: json['title']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      project: json['project']?.toString() ?? 'Personal',
      category: json['category']?.toString() ?? 'General',
      priority: (json['priority'] as num?)?.toInt() ?? 1,
      labels: ((json['labels'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      dueAt: json['dueAt'] != null
          ? DateTime.tryParse(json['dueAt'].toString())?.toLocal()
          : null,
      recurrenceRule: json['recurrenceRule']?.toString() ?? 'none',
      reminderAt: json['reminderAt'] != null
          ? DateTime.tryParse(json['reminderAt'].toString())?.toLocal()
          : null,
      completed: json['completed'] == true,
      completedAt: json['completedAt'] != null
          ? DateTime.tryParse(json['completedAt'].toString())?.toLocal()
          : null,
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())?.toLocal()
          : null,
    );
  }
}

class GoalItem {
  const GoalItem({
    required this.id,
    required this.title,
    this.goalType = 'numeric', // numeric|duration|boolean
    this.limitMode = 'minimum', // minimum|maximum
    required this.targetValue,
    this.currentValue = 0,
    this.unit = '',
    this.recurrence = 'daily', // daily|weekly|monthly|once
    this.deadlineAt,
    this.autoSource = 'manual', // manual|steps|screen_time|tasks_completed
    this.milestones = const <double>[],
    this.history = const <String, double>{},
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String goalType;
  final String limitMode;
  final double targetValue;
  final double currentValue;
  final String unit;
  final String recurrence;
  final DateTime? deadlineAt;
  final String autoSource;
  final List<double> milestones;
  final Map<String, double> history;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  double progressFor(double effectiveValue) {
    if (targetValue <= 0) return 0;
    return (effectiveValue / targetValue).clamp(0.0, 1.0);
  }

  bool isMetFor(double effectiveValue) {
    if (limitMode == 'maximum') return effectiveValue <= targetValue;
    return effectiveValue >= targetValue;
  }

  GoalItem copyWith({
    String? title,
    String? goalType,
    String? limitMode,
    double? targetValue,
    double? currentValue,
    String? unit,
    String? recurrence,
    DateTime? deadlineAt,
    String? autoSource,
    List<double>? milestones,
    Map<String, double>? history,
    DateTime? updatedAt,
    int? version,
    DateTime? deletedAt,
  }) {
    return GoalItem(
      id: id,
      title: title ?? this.title,
      goalType: goalType ?? this.goalType,
      limitMode: limitMode ?? this.limitMode,
      targetValue: targetValue ?? this.targetValue,
      currentValue: currentValue ?? this.currentValue,
      unit: unit ?? this.unit,
      recurrence: recurrence ?? this.recurrence,
      deadlineAt: deadlineAt ?? this.deadlineAt,
      autoSource: autoSource ?? this.autoSource,
      milestones: milestones ?? this.milestones,
      history: history ?? this.history,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'goalType': goalType,
    'limitMode': limitMode,
    'targetValue': targetValue,
    'currentValue': currentValue,
    'unit': unit,
    'recurrence': recurrence,
    'deadlineAt': deadlineAt?.toUtc().toIso8601String(),
    'autoSource': autoSource,
    'milestones': milestones,
    'history': history,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'version': version,
    'deletedAt': deletedAt?.toUtc().toIso8601String(),
  };

  factory GoalItem.fromJson(Map<String, dynamic> json) {
    final histMap = <String, double>{};
    if (json['history'] is Map) {
      for (final e in (json['history'] as Map).entries) {
        final v = (e.value as num?)?.toDouble();
        if (v != null) histMap[e.key.toString()] = v;
      }
    }
    return GoalItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      goalType: json['goalType']?.toString() ?? 'numeric',
      limitMode: json['limitMode']?.toString() ?? 'minimum',
      targetValue: (json['targetValue'] as num?)?.toDouble() ?? 1,
      currentValue: (json['currentValue'] as num?)?.toDouble() ?? 0,
      unit: json['unit']?.toString() ?? '',
      recurrence: json['recurrence']?.toString() ?? 'daily',
      deadlineAt: json['deadlineAt'] != null
          ? DateTime.tryParse(json['deadlineAt'].toString())?.toLocal()
          : null,
      autoSource: json['autoSource']?.toString() ?? 'manual',
      milestones: ((json['milestones'] as List?) ?? const [])
          .whereType<num>()
          .map((n) => n.toDouble())
          .toList(),
      history: histMap,
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())?.toLocal()
          : null,
    );
  }
}

class HabitItem {
  const HabitItem({
    required this.id,
    required this.title,
    this.scheduleType = 'daily', // daily|weekly
    this.weekdays = const <int>[1, 2, 3, 4, 5, 6, 7],
    this.reminderTime, // "HH:mm"
    this.completedDatesIso = const <String>[],
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String scheduleType;
  final List<int> weekdays;
  final String? reminderTime;
  final List<String> completedDatesIso;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  static String dateIso(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';

  bool isCompletedOn(DateTime date) =>
      completedDatesIso.contains(dateIso(date));

  int currentStreak([DateTime? reference]) {
    final set = completedDatesIso.toSet();
    if (set.isEmpty) return 0;
    final now = reference ?? DateTime.now();
    var cursor = DateTime(now.year, now.month, now.day);
    if (!set.contains(dateIso(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (set.contains(dateIso(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  HabitItem copyWith({
    String? title,
    String? scheduleType,
    List<int>? weekdays,
    String? reminderTime,
    List<String>? completedDatesIso,
    DateTime? updatedAt,
    int? version,
    DateTime? deletedAt,
  }) {
    return HabitItem(
      id: id,
      title: title ?? this.title,
      scheduleType: scheduleType ?? this.scheduleType,
      weekdays: weekdays ?? this.weekdays,
      reminderTime: reminderTime ?? this.reminderTime,
      completedDatesIso: completedDatesIso ?? this.completedDatesIso,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'scheduleType': scheduleType,
    'weekdays': weekdays,
    'reminderTime': reminderTime,
    'completedDatesIso': completedDatesIso,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'version': version,
    'deletedAt': deletedAt?.toUtc().toIso8601String(),
  };

  factory HabitItem.fromJson(Map<String, dynamic> json) {
    return HabitItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      scheduleType: json['scheduleType']?.toString() ?? 'daily',
      weekdays: ((json['weekdays'] as List?) ?? const [1, 2, 3, 4, 5, 6, 7])
          .whereType<num>()
          .map((n) => n.toInt())
          .toList(),
      reminderTime: json['reminderTime'] as String?,
      completedDatesIso: ((json['completedDatesIso'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())?.toLocal()
          : null,
    );
  }
}

class NoteItem {
  const NoteItem({
    required this.id,
    required this.title,
    this.content = '',
    this.noteType = 'note', // note|quick|journal
    this.pinned = false,
    this.tags = const <String>[],
    this.journalDateIso,
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String content;
  final String noteType;
  final bool pinned;
  final List<String> tags;
  final String? journalDateIso;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  NoteItem copyWith({
    String? title,
    String? content,
    String? noteType,
    bool? pinned,
    List<String>? tags,
    String? journalDateIso,
    DateTime? updatedAt,
    int? version,
    DateTime? deletedAt,
  }) {
    return NoteItem(
      id: id,
      title: title ?? this.title,
      content: content ?? this.content,
      noteType: noteType ?? this.noteType,
      pinned: pinned ?? this.pinned,
      tags: tags ?? this.tags,
      journalDateIso: journalDateIso ?? this.journalDateIso,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'content': content,
    'noteType': noteType,
    'pinned': pinned,
    'tags': tags,
    'journalDateIso': journalDateIso,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'version': version,
    'deletedAt': deletedAt?.toUtc().toIso8601String(),
  };

  factory NoteItem.fromJson(Map<String, dynamic> json) {
    return NoteItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      noteType: json['noteType']?.toString() ?? 'note',
      pinned: json['pinned'] == true,
      tags: ((json['tags'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      journalDateIso: json['journalDateIso'] as String?,
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())?.toLocal()
          : null,
    );
  }
}

class CountdownModel {
  const CountdownModel({
    required this.id,
    required this.title,
    required this.targetAt,
    required this.updatedAt,
    this.version = 1,
    this.deletedAt,
  });

  final String id;
  final String title;
  final DateTime targetAt;
  final DateTime updatedAt;
  final int version;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'targetAt': targetAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'version': version,
    'deletedAt': deletedAt?.toUtc().toIso8601String(),
  };

  factory CountdownModel.fromJson(Map<String, dynamic> json) {
    return CountdownModel(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      targetAt:
          DateTime.tryParse(json['targetAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())?.toLocal()
          : null,
    );
  }
}

class ReminderItem {
  const ReminderItem({
    required this.id,
    required this.title,
    this.body = '',
    this.category = 'general', // task|habit|goal|general
    required this.scheduledAt,
    this.timezoneName = 'local',
    this.snoozedUntil,
    this.recurrenceRule = 'none', // none|daily|weekly
    this.enabled = true,
    this.deviceOnly = false,
    this.lastFiredAt,
    required this.updatedAt,
    this.version = 1,
    this.deletedAt,
  });

  final String id;
  final String title;
  final String body;
  final String category;
  final DateTime scheduledAt;
  final String timezoneName;
  final DateTime? snoozedUntil;
  final String recurrenceRule;
  final bool enabled;
  final bool deviceOnly;
  final DateTime? lastFiredAt;
  final DateTime updatedAt;
  final int version;
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;
  DateTime get effectiveTriggerAt => snoozedUntil ?? scheduledAt;

  ReminderItem copyWith({
    String? title,
    String? body,
    String? category,
    DateTime? scheduledAt,
    DateTime? snoozedUntil,
    bool clearSnooze = false,
    String? recurrenceRule,
    bool? enabled,
    bool? deviceOnly,
    DateTime? lastFiredAt,
    DateTime? updatedAt,
    int? version,
    DateTime? deletedAt,
  }) {
    return ReminderItem(
      id: id,
      title: title ?? this.title,
      body: body ?? this.body,
      category: category ?? this.category,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      timezoneName: timezoneName,
      snoozedUntil: clearSnooze ? null : (snoozedUntil ?? this.snoozedUntil),
      recurrenceRule: recurrenceRule ?? this.recurrenceRule,
      enabled: enabled ?? this.enabled,
      deviceOnly: deviceOnly ?? this.deviceOnly,
      lastFiredAt: lastFiredAt ?? this.lastFiredAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'category': category,
    'scheduledAt': scheduledAt.toUtc().toIso8601String(),
    'timezoneName': timezoneName,
    'snoozedUntil': snoozedUntil?.toUtc().toIso8601String(),
    'recurrenceRule': recurrenceRule,
    'enabled': enabled,
    'deviceOnly': deviceOnly,
    'lastFiredAt': lastFiredAt?.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'version': version,
    'deletedAt': deletedAt?.toUtc().toIso8601String(),
  };

  factory ReminderItem.fromJson(Map<String, dynamic> json) {
    return ReminderItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      category: json['category']?.toString() ?? 'general',
      scheduledAt:
          DateTime.tryParse(json['scheduledAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      timezoneName: json['timezoneName']?.toString() ?? 'local',
      snoozedUntil: json['snoozedUntil'] != null
          ? DateTime.tryParse(json['snoozedUntil'].toString())?.toLocal()
          : null,
      recurrenceRule: json['recurrenceRule']?.toString() ?? 'none',
      enabled: json['enabled'] != false,
      deviceOnly: json['deviceOnly'] == true,
      lastFiredAt: json['lastFiredAt'] != null
          ? DateTime.tryParse(json['lastFiredAt'].toString())?.toLocal()
          : null,
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      version: (json['version'] as num?)?.toInt() ?? 1,
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())?.toLocal()
          : null,
    );
  }
}

/// Phase 8: Sync conflict surfaced for optional user review.
class SyncConflictItem {
  const SyncConflictItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.peerDeviceId,
    required this.localJson,
    required this.remoteJson,
    required this.detectedAt,
    required this.resolved,
  });

  final String id;
  final String entityType;
  final String entityId;
  final String peerDeviceId;
  final String localJson;
  final String remoteJson;
  final DateTime detectedAt;
  final bool resolved;
}
