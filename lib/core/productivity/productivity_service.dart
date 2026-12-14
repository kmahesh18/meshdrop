import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meshdrop/core/logging/app_logger.dart';
import 'package:meshdrop/core/networking/ecosystem_sync_service.dart';
import 'package:meshdrop/core/platform/platform_service.dart';
import 'package:meshdrop/core/storage/app_database.dart';
import 'package:meshdrop/shared/models/companion_models.dart';
import 'package:uuid/uuid.dart';

/// Phase 6 & 7 local-first personal companion & productivity engine.
///
/// Manages user profile, homepage layouts, tasks/subtasks, goals (with real
/// auto-sources), habits & streaks, Markdown notes & journal, countdowns, and
/// native Android/Linux local scheduled notifications.
class ProductivityService {
  ProductivityService({
    required AppDatabase database,
    required PlatformService platformService,
    required EcosystemSyncService ecosystemService,
  }) : _db = database,
       _platform = platformService,
       _ecosystem = ecosystemService;

  static final _log = AppLogger.of('Productivity');
  static const _uuid = Uuid();
  static const String _prefUserProfile = 'user_profile_v1';

  final AppDatabase _db;
  final PlatformService _platform;
  final EcosystemSyncService _ecosystem;

  final StreamController<UserProfileModel> _profileController =
      StreamController<UserProfileModel>.broadcast();

  UserProfileModel _profile = const UserProfileModel();
  Timer? _linuxReminderTimer;
  bool _running = false;

  UserProfileModel get currentProfile => _profile;
  Stream<UserProfileModel> get profileStream => _profileController.stream;

  Future<void> start({String? fallbackDisplayName}) async {
    if (_running) return;
    _running = true;

    final rawProfile = await _db.getPreference(_prefUserProfile);
    if (rawProfile != null && rawProfile.isNotEmpty) {
      try {
        _profile = UserProfileModel.fromJson(
          jsonDecode(rawProfile) as Map<String, dynamic>,
        );
      } catch (_) {}
    } else if (fallbackDisplayName != null && fallbackDisplayName.isNotEmpty) {
      _profile = _profile.copyWith(
        displayName: fallbackDisplayName,
        avatarText: fallbackDisplayName.substring(0, 1).toUpperCase(),
      );
      await _db.setPreference(_prefUserProfile, jsonEncode(_profile.toJson()));
    }
    _profileController.add(_profile);

    // Ensure independent phone & desktop layouts exist without overwriting user edits.
    await ensureDefaultLayouts('phone');
    await ensureDefaultLayouts('desktop');

    // Reschedule enabled reminders on startup (Android alarms + Linux local daemon loop).
    await rescheduleAllEnabledReminders();

    if (Platform.isLinux) {
      _linuxReminderTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        unawaited(_checkLinuxDueReminders());
      });
    }
  }

  Future<void> stop() async {
    _running = false;
    _linuxReminderTimer?.cancel();
    _linuxReminderTimer = null;
  }

  Future<void> dispose() async {
    await stop();
    await _profileController.close();
  }

  // ---------------------------------------------------------------------------
  // Phase 6: Local User Profile & Layouts
  // ---------------------------------------------------------------------------

  Future<void> updateProfile(UserProfileModel next) async {
    _profile = next;
    await _db.setPreference(_prefUserProfile, jsonEncode(next.toJson()));
    _profileController.add(next);
    // Re-apply Quiet Hours to scheduled Android alarms.
    await rescheduleAllEnabledReminders();
  }

  Future<void> ensureDefaultLayouts(String formFactor) async {
    final existing = await _db.getHomeLayouts(formFactor);
    if (existing.isEmpty) {
      await _db.saveHomeLayout(_defaultLayout(formFactor));
      await _db.saveHomeLayout(_focusLayout(formFactor));
    }
  }

  HomeLayoutModel _defaultLayout(String formFactor) =>
      // Deferred to HomeWidgetRegistry via constructor-free helper in UI or direct import
      HomeLayoutModel(
        id: 'default_$formFactor',
        name: 'Default',
        formFactor: formFactor,
        isActive: true,
        widgets: _initialWidgets(formFactor, focusOnly: false),
        updatedAt: DateTime.now(),
      );

  HomeLayoutModel _focusLayout(String formFactor) => HomeLayoutModel(
    id: 'focus_$formFactor',
    name: 'Focus',
    formFactor: formFactor,
    isActive: false,
    widgets: _initialWidgets(formFactor, focusOnly: true),
    updatedAt: DateTime.now(),
  );

  List<HomeWidgetPlacement> _initialWidgets(
    String formFactor, {
    required bool focusOnly,
  }) {
    final ordered = formFactor == 'desktop'
        ? const <String>[
            'clock',
            'quick_sharing',
            'device_telemetry',
            'tasks',
            'habits',
            'goals',
            'quick_notes',
            'focus_timer',
            'step_count',
            'screen_time',
            'recent_transfers',
            'calendar',
            'countdown',
            'device_battery',
          ]
        : const <String>[
            'clock',
            'quick_sharing',
            'device_battery',
            'step_count',
            'tasks',
            'habits',
            'device_telemetry',
            'screen_time',
            'quick_notes',
            'goals',
            'recent_transfers',
            'focus_timer',
            'calendar',
            'countdown',
          ];

    final visibleSet = focusOnly
        ? const <String>{
            'clock',
            'focus_timer',
            'tasks',
            'habits',
            'quick_notes',
            'screen_time',
          }
        : (formFactor == 'desktop'
              ? const <String>{
                  'clock',
                  'quick_sharing',
                  'device_telemetry',
                  'tasks',
                  'habits',
                  'quick_notes',
                  'step_count',
                  'recent_transfers',
                }
              : const <String>{
                  'clock',
                  'quick_sharing',
                  'device_battery',
                  'step_count',
                  'tasks',
                  'device_telemetry',
                  'recent_transfers',
                });

    return [
      for (var i = 0; i < ordered.length; i++)
        HomeWidgetPlacement(
          instanceId: '${formFactor}_${ordered[i]}',
          widgetType: ordered[i],
          size: ordered[i] == 'device_telemetry'
              ? HomeWidgetSize.expanded
              : (ordered[i] == 'clock' ||
                        ordered[i] == 'device_battery' ||
                        ordered[i] == 'screen_time' ||
                        ordered[i] == 'countdown' ||
                        ordered[i] == 'focus_timer'
                    ? HomeWidgetSize.compact
                    : HomeWidgetSize.standard),
          visible: visibleSet.contains(ordered[i]),
          order: i,
        ),
    ];
  }

  Future<void> saveLayout(HomeLayoutModel layout) => _db.saveHomeLayout(layout);

  Future<HomeLayoutModel> createCustomLayout({
    required String name,
    required String formFactor,
    required List<HomeWidgetPlacement> widgets,
  }) async {
    final layout = HomeLayoutModel(
      id: _uuid.v4(),
      name: name.trim().isEmpty ? 'Custom Layout' : name.trim(),
      formFactor: formFactor,
      isActive: true,
      widgets: widgets,
      updatedAt: DateTime.now(),
    );
    await _db.saveHomeLayout(layout);
    return layout;
  }

  Future<void> resetLayoutToDefault(String formFactor) async {
    await _db.saveHomeLayout(_defaultLayout(formFactor));
  }

  // ---------------------------------------------------------------------------
  // Phase 7: Tasks & Subtasks
  // ---------------------------------------------------------------------------

  Future<TaskItem> createTask({
    required String title,
    String? parentTaskId,
    String notes = '',
    String project = 'Personal',
    String category = 'General',
    int priority = 1,
    List<String> labels = const <String>[],
    DateTime? dueAt,
    String recurrenceRule = 'none',
    DateTime? reminderAt,
  }) async {
    final now = DateTime.now();
    final task = TaskItem(
      id: _uuid.v4(),
      parentTaskId: parentTaskId,
      title: title.trim(),
      notes: notes.trim(),
      project: project.trim().isEmpty ? 'Personal' : project.trim(),
      category: category.trim().isEmpty ? 'General' : category.trim(),
      priority: priority.clamp(0, 3),
      labels: labels,
      dueAt: dueAt,
      recurrenceRule: recurrenceRule,
      reminderAt: reminderAt,
      createdAt: now,
      updatedAt: now,
      version: 1,
    );
    await _db.upsertTask(task);
    if (reminderAt != null && reminderAt.isAfter(now)) {
      await createReminder(
        title: task.title,
        body: 'Task reminder (${task.project})',
        category: 'task',
        scheduledAt: reminderAt,
        recurrenceRule: recurrenceRule == 'monthly' ? 'none' : recurrenceRule,
      );
    }
    return task;
  }

  Future<void> updateTask(TaskItem task) async {
    final next = task.copyWith(
      updatedAt: DateTime.now(),
      version: task.version + 1,
    );
    await _db.upsertTask(next);
  }

  Future<void> toggleTaskCompleted(TaskItem task) async {
    final now = DateTime.now();
    final nowCompleted = !task.completed;
    final updated = task.copyWith(
      completed: nowCompleted,
      completedAt: nowCompleted ? now : null,
      clearCompletedAt: !nowCompleted,
      updatedAt: now,
      version: task.version + 1,
    );
    await _db.upsertTask(updated);

    // Spawn next occurrence when completing a recurring task.
    if (nowCompleted && task.recurrenceRule != 'none') {
      final base = task.dueAt ?? now;
      final nextDue = switch (task.recurrenceRule) {
        'daily' => base.add(const Duration(days: 1)),
        'weekly' => base.add(const Duration(days: 7)),
        'monthly' => DateTime(
          base.year,
          base.month + 1,
          base.day,
          base.hour,
          base.minute,
        ),
        _ => null,
      };
      if (nextDue != null) {
        await createTask(
          title: task.title,
          notes: task.notes,
          project: task.project,
          category: task.category,
          priority: task.priority,
          labels: task.labels,
          dueAt: nextDue,
          recurrenceRule: task.recurrenceRule,
        );
      }
    }
  }

  Future<void> deleteTask(TaskItem task) async {
    final now = DateTime.now();
    await _db.upsertTask(
      task.copyWith(updatedAt: now, version: task.version + 1, deletedAt: now),
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 7: Goals (Manual + Automatic Data Sources)
  // ---------------------------------------------------------------------------

  Future<GoalItem> createGoal({
    required String title,
    String goalType = 'numeric',
    String limitMode = 'minimum',
    required double targetValue,
    double currentValue = 0,
    String unit = '',
    String recurrence = 'daily',
    DateTime? deadlineAt,
    String autoSource = 'manual',
    List<double> milestones = const <double>[],
  }) async {
    final now = DateTime.now();
    final goal = GoalItem(
      id: _uuid.v4(),
      title: title.trim(),
      goalType: goalType,
      limitMode: limitMode,
      targetValue: targetValue <= 0 ? 1 : targetValue,
      currentValue: currentValue,
      unit: unit.trim(),
      recurrence: recurrence,
      deadlineAt: deadlineAt,
      autoSource: autoSource,
      milestones: milestones,
      history: {HabitItem.dateIso(now): currentValue},
      createdAt: now,
      updatedAt: now,
      version: 1,
    );
    await _db.upsertGoal(goal);
    return goal;
  }

  Future<void> incrementGoalProgress(GoalItem goal, double delta) async {
    final now = DateTime.now();
    final today = HabitItem.dateIso(now);
    final nextVal = (goal.currentValue + delta).clamp(0.0, 1e9);
    final nextHist = Map<String, double>.from(goal.history)..[today] = nextVal;
    await _db.upsertGoal(
      goal.copyWith(
        currentValue: nextVal,
        history: nextHist,
        updatedAt: now,
        version: goal.version + 1,
      ),
    );
  }

  Future<void> deleteGoal(GoalItem goal) async {
    final now = DateTime.now();
    await _db.upsertGoal(
      goal.copyWith(updatedAt: now, version: goal.version + 1, deletedAt: now),
    );
  }

  /// Resolves live value for a [GoalItem], binding automatic sources directly
  /// to real hardware step count, real screen time, or real completed tasks.
  double resolveGoalCurrentValue(
    GoalItem goal, {
    EcosystemState? eco,
    List<TaskItem> tasks = const <TaskItem>[],
  }) {
    final state = eco ?? _ecosystem.currentState;
    return switch (goal.autoSource) {
      'steps' => (state.primaryHealth?.todaySteps ?? 0).toDouble(),
      'screen_time' => state.mergedActivity.mergedTotalSeconds / 60.0,
      'tasks_completed' =>
        tasks
            .where((t) {
              if (!t.completed || t.completedAt == null) return false;
              return HabitItem.dateIso(t.completedAt!) ==
                  HabitItem.dateIso(DateTime.now());
            })
            .length
            .toDouble(),
      _ => goal.currentValue,
    };
  }

  // ---------------------------------------------------------------------------
  // Phase 7: Habits & Streaks
  // ---------------------------------------------------------------------------

  Future<HabitItem> createHabit({
    required String title,
    String scheduleType = 'daily',
    List<int> weekdays = const <int>[1, 2, 3, 4, 5, 6, 7],
    String? reminderTime,
  }) async {
    final now = DateTime.now();
    final habit = HabitItem(
      id: _uuid.v4(),
      title: title.trim(),
      scheduleType: scheduleType,
      weekdays: weekdays,
      reminderTime: reminderTime,
      createdAt: now,
      updatedAt: now,
      version: 1,
    );
    await _db.upsertHabit(habit);
    return habit;
  }

  Future<void> toggleHabitForDate(HabitItem habit, DateTime date) async {
    final iso = HabitItem.dateIso(date);
    final set = habit.completedDatesIso.toSet();
    if (set.contains(iso)) {
      set.remove(iso);
    } else {
      set.add(iso);
    }
    final sorted = set.toList()..sort();
    await _db.upsertHabit(
      habit.copyWith(
        completedDatesIso: sorted,
        updatedAt: DateTime.now(),
        version: habit.version + 1,
      ),
    );
  }

  Future<void> deleteHabit(HabitItem habit) async {
    final now = DateTime.now();
    await _db.upsertHabit(
      habit.copyWith(
        updatedAt: now,
        version: habit.version + 1,
        deletedAt: now,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 7: Notes & Personal Journal
  // ---------------------------------------------------------------------------

  Future<NoteItem> createNote({
    required String title,
    String content = '',
    String noteType = 'note',
    bool pinned = false,
    List<String> tags = const <String>[],
    String? journalDateIso,
  }) async {
    final now = DateTime.now();
    final note = NoteItem(
      id: _uuid.v4(),
      title: title.trim().isEmpty ? 'Untitled Note' : title.trim(),
      content: content,
      noteType: noteType,
      pinned: pinned,
      tags: tags,
      journalDateIso:
          journalDateIso ??
          (noteType == 'journal' ? HabitItem.dateIso(now) : null),
      createdAt: now,
      updatedAt: now,
      version: 1,
    );
    await _db.upsertNote(note);
    return note;
  }

  Future<void> updateNote(NoteItem note) async {
    await _db.upsertNote(
      note.copyWith(updatedAt: DateTime.now(), version: note.version + 1),
    );
  }

  Future<void> deleteNote(NoteItem note) async {
    final now = DateTime.now();
    await _db.upsertNote(
      note.copyWith(updatedAt: now, version: note.version + 1, deletedAt: now),
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 6/7: Countdowns
  // ---------------------------------------------------------------------------

  Future<CountdownModel> createCountdown({
    required String title,
    required DateTime targetAt,
  }) async {
    final item = CountdownModel(
      id: _uuid.v4(),
      title: title.trim(),
      targetAt: targetAt,
      updatedAt: DateTime.now(),
      version: 1,
    );
    await _db.upsertCountdown(item);
    return item;
  }

  Future<void> deleteCountdown(CountdownModel item) async {
    final now = DateTime.now();
    await _db.upsertCountdown(
      CountdownModel(
        id: item.id,
        title: item.title,
        targetAt: item.targetAt,
        updatedAt: now,
        version: item.version + 1,
        deletedAt: now,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Phase 7: Local Scheduled Notifications (Android AlarmManager + Linux D-Bus)
  // ---------------------------------------------------------------------------

  Future<ReminderItem> createReminder({
    required String title,
    String body = '',
    String category = 'general',
    required DateTime scheduledAt,
    String recurrenceRule = 'none',
    bool deviceOnly = false,
  }) async {
    await _platform.requestNotificationPermission();
    final now = DateTime.now();
    final item = ReminderItem(
      id: _uuid.v4(),
      title: title.trim(),
      body: body.trim(),
      category: category,
      scheduledAt: scheduledAt,
      timezoneName: now.timeZoneName,
      recurrenceRule: recurrenceRule,
      enabled: true,
      deviceOnly: deviceOnly,
      updatedAt: now,
      version: 1,
    );
    await _db.upsertReminder(item);
    await _scheduleNative(item);
    return item;
  }

  Future<void> updateReminder(ReminderItem item) async {
    final next = item.copyWith(
      updatedAt: DateTime.now(),
      version: item.version + 1,
    );
    await _db.upsertReminder(next);
    if (next.enabled && !next.isDeleted) {
      await _scheduleNative(next);
    } else {
      await _platform.cancelAndroidReminder(next.id);
    }
  }

  Future<void> snoozeReminder(ReminderItem item, Duration duration) async {
    final until = DateTime.now().add(duration);
    final next = item.copyWith(
      snoozedUntil: until,
      enabled: true,
      updatedAt: DateTime.now(),
      version: item.version + 1,
    );
    await _db.upsertReminder(next);
    await _scheduleNative(next);
  }

  Future<void> deleteReminder(ReminderItem item) async {
    final now = DateTime.now();
    await _platform.cancelAndroidReminder(item.id);
    await _db.upsertReminder(
      item.copyWith(
        enabled: false,
        updatedAt: now,
        version: item.version + 1,
        deletedAt: now,
      ),
    );
  }

  Future<void> rescheduleAllEnabledReminders() async {
    final all = await _db.getAllReminders(includeDeleted: false);
    final now = DateTime.now();
    for (final r in all) {
      if (r.enabled && r.effectiveTriggerAt.isAfter(now)) {
        await _scheduleNative(r);
      } else {
        await _platform.cancelAndroidReminder(r.id);
      }
    }
  }

  Future<void> _scheduleNative(ReminderItem item) async {
    if (!item.enabled || item.isDeleted) return;
    if (Platform.isAndroid) {
      await _platform.scheduleAndroidReminder(
        id: item.id,
        title: item.title,
        body: item.body,
        category: item.category,
        triggerAt: item.effectiveTriggerAt,
        quietStartHour: _profile.quietHoursEnabled
            ? _profile.quietStartHour
            : -1,
        quietEndHour: _profile.quietHoursEnabled ? _profile.quietEndHour : -1,
      );
    }
  }

  bool _isInQuietHours(DateTime now) {
    if (!_profile.quietHoursEnabled) return false;
    final s = _profile.quietStartHour;
    final e = _profile.quietEndHour;
    if (s == e) return false;
    final h = now.hour;
    return s < e ? (h >= s && h < e) : (h >= s || h < e);
  }

  Future<void> _checkLinuxDueReminders() async {
    if (!Platform.isLinux) return;
    final now = DateTime.now();
    if (_isInQuietHours(now)) return;
    final all = await _db.getAllReminders(includeDeleted: false);
    for (final r in all) {
      if (!r.enabled) continue;
      final trigger = r.effectiveTriggerAt;
      if (trigger.isAfter(now)) continue;
      // Duplicate prevention: never fire twice within 60 seconds
      if (r.lastFiredAt != null &&
          now.difference(r.lastFiredAt!).inSeconds < 60) {
        continue;
      }
      final shown = await _platform.showLinuxNotification(
        title: r.title,
        body: r.body,
        category: r.category,
      );
      if (shown) {
        _log.fine('Fired Linux desktop reminder: ${r.id}');
      }
      DateTime? nextScheduled;
      if (r.recurrenceRule == 'daily') {
        nextScheduled = r.scheduledAt.add(const Duration(days: 1));
      } else if (r.recurrenceRule == 'weekly') {
        nextScheduled = r.scheduledAt.add(const Duration(days: 7));
      }
      await _db.upsertReminder(
        r.copyWith(
          scheduledAt: nextScheduled ?? r.scheduledAt,
          clearSnooze: true,
          enabled: nextScheduled != null,
          lastFiredAt: now,
          updatedAt: now,
          version: r.version + 1,
        ),
        recordOutbox: false,
      );
    }
  }
}
