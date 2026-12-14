import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meshdrop/app/providers.dart';
import 'package:meshdrop/core/ai/local_ai_service.dart';
import 'package:meshdrop/design_system/components/liquid_glass.dart';
import 'package:meshdrop/design_system/components/status_components.dart';
import 'package:meshdrop/shared/models/companion_models.dart';

/// Phase 7 Personal Productivity Hub (Tasks, Goals, Habits, Notes/Journal,
/// Local Reminders) + Phase 9 Privacy-First Local AI Assistant.
class WorkspaceScreen extends ConsumerStatefulWidget {
  const WorkspaceScreen({super.key, this.initialTab});

  final String? initialTab;

  @override
  ConsumerState<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends ConsumerState<WorkspaceScreen> {
  static const _tabs = <(String id, String label)>[
    ('tasks', 'Tasks'),
    ('goals', 'Goals'),
    ('habits', 'Habits'),
    ('notes', 'Notes'),
    ('reminders', 'Reminders'),
    ('assistant', 'Assistant'),
  ];

  late String _activeTab;
  String _searchQuery = '';
  String _taskFilter = 'all'; // all | today | upcoming | completed

  // Phase 9 Assistant chat session state
  final _aiInputCtrl = TextEditingController();
  final List<_ChatBubble> _chat = <_ChatBubble>[];
  bool _aiBusy = false;

  @override
  void initState() {
    super.initState();
    _activeTab = _tabs.any((t) => t.$1 == widget.initialTab)
        ? widget.initialTab!
        : 'tasks';
  }

  @override
  void didUpdateWidget(covariant WorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null &&
        _tabs.any((t) => t.$1 == widget.initialTab)) {
      _activeTab = widget.initialTab!;
    }
  }

  @override
  void dispose() {
    _aiInputCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Creation Dialogs
  // ---------------------------------------------------------------------------

  Future<void> _showCreateTaskDialog({String? parentTaskId}) async {
    final titleCtrl = TextEditingController();
    final projectCtrl = TextEditingController(text: 'Personal');
    final labelsCtrl = TextEditingController();
    var priority = 1;
    var recurrence = 'none';
    DateTime? dueAt;
    var addReminder = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(parentTaskId == null ? 'New Task' : 'New Subtask'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Task title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: projectCtrl,
                  decoration: const InputDecoration(labelText: 'Project'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: labelsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Labels (comma separated)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: priority,
                  decoration: const InputDecoration(labelText: 'Priority'),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Low')),
                    DropdownMenuItem(value: 1, child: Text('Normal')),
                    DropdownMenuItem(value: 2, child: Text('High')),
                    DropdownMenuItem(value: 3, child: Text('Urgent')),
                  ],
                  onChanged: (v) => setState(() => priority = v ?? 1),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: recurrence,
                  decoration: const InputDecoration(labelText: 'Repeat'),
                  items: const [
                    DropdownMenuItem(
                      value: 'none',
                      child: Text('Does not repeat'),
                    ),
                    DropdownMenuItem(value: 'daily', child: Text('Daily')),
                    DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                    DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                  ],
                  onChanged: (v) => setState(() => recurrence = v ?? 'none'),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    dueAt == null
                        ? 'Set due date'
                        : 'Due ${DateFormat('MMM d, HH:mm').format(dueAt!)}',
                  ),
                  trailing: OutlinedButton(
                    onPressed: () async {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                        context: ctx,
                        firstDate: now.subtract(const Duration(days: 1)),
                        lastDate: now.add(const Duration(days: 3650)),
                        initialDate: dueAt ?? now,
                      );
                      if (d != null) {
                        setState(() {
                          dueAt = DateTime(d.year, d.month, d.day, 18, 0);
                        });
                      }
                    },
                    child: const Text('Pick'),
                  ),
                ),
                if (dueAt != null)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: addReminder,
                    title: const Text('Schedule local reminder'),
                    onChanged: (v) => setState(() => addReminder = v ?? false),
                  ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && titleCtrl.text.trim().isNotEmpty) {
      final labels = labelsCtrl.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      await ref
          .read(productivityServiceProvider)
          .createTask(
            title: titleCtrl.text.trim(),
            parentTaskId: parentTaskId,
            project: projectCtrl.text.trim(),
            priority: priority,
            labels: labels,
            dueAt: dueAt,
            recurrenceRule: recurrence,
            reminderAt: addReminder ? dueAt : null,
          );
    }
    titleCtrl.dispose();
    projectCtrl.dispose();
    labelsCtrl.dispose();
  }

  Future<void> _showCreateGoalDialog() async {
    final titleCtrl = TextEditingController();
    final targetCtrl = TextEditingController(text: '8000');
    final unitCtrl = TextEditingController(text: 'steps');
    var goalType = 'numeric';
    var limitMode = 'minimum';
    var recurrence = 'daily';
    var autoSource = 'manual';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Goal'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Goal title'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: autoSource,
                  decoration: const InputDecoration(labelText: 'Data Source'),
                  items: const [
                    DropdownMenuItem(
                      value: 'manual',
                      child: Text('Manual tracking'),
                    ),
                    DropdownMenuItem(
                      value: 'steps',
                      child: Text('Auto: Live Step Count'),
                    ),
                    DropdownMenuItem(
                      value: 'screen_time',
                      child: Text('Auto: Screen Time (min)'),
                    ),
                    DropdownMenuItem(
                      value: 'tasks_completed',
                      child: Text('Auto: Tasks Done Today'),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() {
                      autoSource = v ?? 'manual';
                      if (autoSource == 'steps') {
                        unitCtrl.text = 'steps';
                        targetCtrl.text = '8000';
                      } else if (autoSource == 'screen_time') {
                        unitCtrl.text = 'min';
                        targetCtrl.text = '180';
                        limitMode = 'maximum';
                      } else if (autoSource == 'tasks_completed') {
                        unitCtrl.text = 'tasks';
                        targetCtrl.text = '5';
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: targetCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Target'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: unitCtrl,
                        decoration: const InputDecoration(labelText: 'Unit'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: limitMode,
                  decoration: const InputDecoration(labelText: 'Target Mode'),
                  items: const [
                    DropdownMenuItem(
                      value: 'minimum',
                      child: Text('Reach at least (Min)'),
                    ),
                    DropdownMenuItem(
                      value: 'maximum',
                      child: Text('Stay under (Max)'),
                    ),
                  ],
                  onChanged: (v) => setState(() => limitMode = v ?? 'minimum'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: goalType,
                  decoration: const InputDecoration(labelText: 'Goal Type'),
                  items: const [
                    DropdownMenuItem(
                      value: 'numeric',
                      child: Text('Numerical'),
                    ),
                    DropdownMenuItem(
                      value: 'duration',
                      child: Text('Duration'),
                    ),
                    DropdownMenuItem(
                      value: 'boolean',
                      child: Text('Done / Not Done'),
                    ),
                  ],
                  onChanged: (v) => setState(() => goalType = v ?? 'numeric'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: recurrence,
                  decoration: const InputDecoration(labelText: 'Recurrence'),
                  items: const [
                    DropdownMenuItem(value: 'daily', child: Text('Daily')),
                    DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                    DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                    DropdownMenuItem(value: 'once', child: Text('One-time')),
                  ],
                  onChanged: (v) => setState(() => recurrence = v ?? 'daily'),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await ref
          .read(productivityServiceProvider)
          .createGoal(
            title: titleCtrl.text.trim(),
            goalType: goalType,
            limitMode: limitMode,
            targetValue: double.tryParse(targetCtrl.text.trim()) ?? 1,
            unit: unitCtrl.text.trim(),
            recurrence: recurrence,
            autoSource: autoSource,
          );
    }
    titleCtrl.dispose();
    targetCtrl.dispose();
    unitCtrl.dispose();
  }

  Future<void> _showCreateHabitDialog() async {
    final titleCtrl = TextEditingController();
    var schedule = 'daily';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Habit'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Habit title'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: schedule,
                decoration: const InputDecoration(labelText: 'Schedule'),
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('Daily')),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                ],
                onChanged: (v) => setState(() => schedule = v ?? 'daily'),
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
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await ref
          .read(productivityServiceProvider)
          .createHabit(title: titleCtrl.text.trim(), scheduleType: schedule);
    }
    titleCtrl.dispose();
  }

  Future<void> _showEditNoteDialog({NoteItem? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final contentCtrl = TextEditingController(text: existing?.content ?? '');
    var noteType = existing?.noteType ?? 'note';
    var pinned = existing?.pinned ?? false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(existing == null ? 'New Note' : 'Edit Note'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentCtrl,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    labelText: 'Markdown / Journal content',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: noteType,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(
                      value: 'note',
                      child: Text('Markdown Note'),
                    ),
                    DropdownMenuItem(value: 'quick', child: Text('Quick Note')),
                    DropdownMenuItem(
                      value: 'journal',
                      child: Text('Personal Journal'),
                    ),
                  ],
                  onChanged: (v) => setState(() => noteType = v ?? 'note'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: pinned,
                  title: const Text('Pin to top'),
                  onChanged: (v) => setState(() => pinned = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final svc = ref.read(productivityServiceProvider);
      if (existing == null) {
        await svc.createNote(
          title: titleCtrl.text.trim(),
          content: contentCtrl.text,
          noteType: noteType,
          pinned: pinned,
        );
      } else {
        await svc.updateNote(
          existing.copyWith(
            title: titleCtrl.text.trim().isEmpty
                ? existing.title
                : titleCtrl.text.trim(),
            content: contentCtrl.text,
            noteType: noteType,
            pinned: pinned,
          ),
        );
      }
    }
    titleCtrl.dispose();
    contentCtrl.dispose();
  }

  Future<void> _showCreateReminderDialog() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    var category = 'general';
    var recurrence = 'none';
    var delayMinutes = 15;
    var deviceOnly = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('New Local Reminder'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Reminder title',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bodyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: delayMinutes,
                  decoration: const InputDecoration(labelText: 'Fire in'),
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('1 minute (test)')),
                    DropdownMenuItem(value: 5, child: Text('5 minutes')),
                    DropdownMenuItem(value: 15, child: Text('15 minutes')),
                    DropdownMenuItem(value: 30, child: Text('30 minutes')),
                    DropdownMenuItem(value: 60, child: Text('1 hour')),
                    DropdownMenuItem(value: 180, child: Text('3 hours')),
                  ],
                  onChanged: (v) => setState(() => delayMinutes = v ?? 15),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(value: 'general', child: Text('General')),
                    DropdownMenuItem(value: 'task', child: Text('Task')),
                    DropdownMenuItem(value: 'habit', child: Text('Habit')),
                    DropdownMenuItem(value: 'goal', child: Text('Goal')),
                  ],
                  onChanged: (v) => setState(() => category = v ?? 'general'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: recurrence,
                  decoration: const InputDecoration(labelText: 'Repeat'),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('Once')),
                    DropdownMenuItem(value: 'daily', child: Text('Daily')),
                    DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                  ],
                  onChanged: (v) => setState(() => recurrence = v ?? 'none'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: deviceOnly,
                  title: const Text('This device only (do not sync)'),
                  onChanged: (v) => setState(() => deviceOnly = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Schedule'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await ref
          .read(productivityServiceProvider)
          .createReminder(
            title: titleCtrl.text.trim(),
            body: bodyCtrl.text.trim(),
            category: category,
            scheduledAt: DateTime.now().add(Duration(minutes: delayMinutes)),
            recurrenceRule: recurrence,
            deviceOnly: deviceOnly,
          );
    }
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _sendAiPrompt() async {
    final text = _aiInputCtrl.text.trim();
    if (text.isEmpty || _aiBusy) return;
    _aiInputCtrl.clear();
    setState(() {
      _chat.add(_ChatBubble(isUser: true, text: text));
      _aiBusy = true;
    });
    final reply = await ref.read(localAiServiceProvider).respond(text);
    if (!mounted) return;
    setState(() {
      _chat.add(
        _ChatBubble(
          isUser: false,
          text: reply.text,
          provider: reply.providerName,
          proposedAction: reply.proposedAction,
        ),
      );
      _aiBusy = false;
    });
  }

  Future<void> _showAiPrivacySettings() async {
    final ai = ref.read(localAiServiceProvider);
    var cfg = ai.config;
    final nameCtrl = TextEditingController(text: cfg.assistantName);
    final personalityCtrl = TextEditingController(text: cfg.personality);
    final modelCtrl = TextEditingController(text: cfg.ollamaModel);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Assistant Persona & Privacy'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Assistant name',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: personalityCtrl,
                  decoration: const InputDecoration(labelText: 'Personality'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Local Ollama model (127.0.0.1 only)',
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow Health Context'),
                  subtitle: const Text(
                    'Default OFF — opt-in to share step counts',
                  ),
                  value: cfg.allowHealthContext,
                  onChanged: (v) =>
                      setState(() => cfg = cfg.copyWith(allowHealthContext: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow Personal Notes Context'),
                  subtitle: const Text('Default OFF — opt-in to include notes'),
                  value: cfg.allowNotesContext,
                  onChanged: (v) =>
                      setState(() => cfg = cfg.copyWith(allowNotesContext: v)),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await ai.updateConfig(
        cfg.copyWith(
          assistantName: nameCtrl.text.trim().isEmpty
              ? 'Mesh'
              : nameCtrl.text.trim(),
          personality: personalityCtrl.text.trim(),
          ollamaModel: modelCtrl.text.trim().isEmpty
              ? 'qwen2.5:1.5b'
              : modelCtrl.text.trim(),
        ),
      );
      if (mounted) setState(() {});
    }
    nameCtrl.dispose();
    personalityCtrl.dispose();
    modelCtrl.dispose();
  }

  // ---------------------------------------------------------------------------
  // Tab Body Builders
  // ---------------------------------------------------------------------------

  Widget _buildTasksTab(BuildContext context) {
    final theme = Theme.of(context);
    final all = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final todayIso = HabitItem.dateIso(DateTime.now());
    final query = _searchQuery.toLowerCase();

    final topLevel = all.where((t) {
      if (t.parentTaskId != null) return false;
      if (query.isNotEmpty &&
          !t.title.toLowerCase().contains(query) &&
          !t.project.toLowerCase().contains(query)) {
        return false;
      }
      return switch (_taskFilter) {
        'today' =>
          !t.completed &&
              (t.dueAt == null || HabitItem.dateIso(t.dueAt!) == todayIso),
        'upcoming' => !t.completed && t.dueAt != null,
        'completed' => t.completed,
        _ => !t.completed,
      };
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'Search tasks or projects...',
          ),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in const [
                ('all', 'Open'),
                ('today', 'Today'),
                ('upcoming', 'Upcoming'),
                ('completed', 'Completed'),
              ]) ...[
                ChoiceChip(
                  selected: _taskFilter == f.$1,
                  label: Text(f.$2),
                  onSelected: (_) => setState(() => _taskFilter = f.$1),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (topLevel.isEmpty)
          EmptyStateView(
            icon: Icons.check_circle_outline_rounded,
            title: 'No tasks in this view',
            message: 'Create tasks with projects, subtasks, priorities, and recurring schedules.',
            action: FilledButton.icon(
              onPressed: () => _showCreateTaskDialog(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Task'),
            ),
          )
        else
          for (final task in topLevel) ...[
            Builder(
              builder: (_) {
                final subtasks = all
                    .where((s) => s.parentTaskId == task.id)
                    .toList();
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Checkbox(
                              value: task.completed,
                              onChanged: (_) => ref
                                  .read(productivityServiceProvider)
                                  .toggleTaskCompleted(task),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    task.title,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          decoration: task.completed
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${task.project} • ${task.priorityLabel}'
                                    '${task.dueAt != null ? ' • Due ${DateFormat('MMM d').format(task.dueAt!)}' : ''}'
                                    '${task.recurrenceRule != 'none' ? ' • ${task.recurrenceRule}' : ''}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Add subtask',
                              icon: const Icon(
                                Icons.subdirectory_arrow_right_rounded,
                                size: 19,
                              ),
                              onPressed: () =>
                                  _showCreateTaskDialog(parentTaskId: task.id),
                            ),
                            IconButton(
                              tooltip: 'Delete task',
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 19,
                              ),
                              onPressed: () => ref
                                  .read(productivityServiceProvider)
                                  .deleteTask(task),
                            ),
                          ],
                        ),
                        if (task.labels.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children: task.labels
                                .map((l) => Chip(label: Text('#$l')))
                                .toList(),
                          ),
                        ],
                        for (final sub in subtasks)
                          Padding(
                            padding: const EdgeInsets.only(left: 28, top: 4),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: sub.completed,
                                  onChanged: (_) => ref
                                      .read(productivityServiceProvider)
                                      .toggleTaskCompleted(sub),
                                ),
                                Expanded(
                                  child: Text(
                                    sub.title,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      decoration: sub.completed
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _buildGoalsTab(BuildContext context) {
    final theme = Theme.of(context);
    final goals = ref.watch(goalsProvider).value ?? const <GoalItem>[];
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final eco = ref.watch(ecosystemStateProvider).value;
    final svc = ref.read(productivityServiceProvider);

    if (goals.isEmpty) {
      return EmptyStateView(
        icon: Icons.flag_outlined,
        title: 'No goals yet',
        message:
            'Track numerical, duration, or auto-synced step/screen-time goals.',
        action: FilledButton.icon(
          onPressed: _showCreateGoalDialog,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add Goal'),
        ),
      );
    }

    return Column(
      children: goals.map((g) {
        final current = svc.resolveGoalCurrentValue(g, eco: eco, tasks: tasks);
        final met = g.isMetFor(current);
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(g.title, style: theme.textTheme.titleLarge),
                            Text(
                              '${g.recurrence} • ${g.limitMode} • ${g.autoSource}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      StatusPill(
                        label: met ? 'On Target' : 'In Progress',
                        color: met
                            ? theme.colorScheme.tertiary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${current.toStringAsFixed(current == current.roundToDouble() ? 0 : 1)} / ${g.targetValue.toStringAsFixed(0)} ${g.unit}',
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: g.progressFor(current),
                    minHeight: 7,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (g.autoSource == 'manual') ...[
                        OutlinedButton(
                          onPressed: () => svc.incrementGoalProgress(g, 1),
                          child: const Text('+1'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () => svc.incrementGoalProgress(g, 10),
                          child: const Text('+10'),
                        ),
                      ],
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => svc.deleteGoal(g),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildHabitsTab(BuildContext context) {
    final theme = Theme.of(context);
    final habits = ref.watch(habitsProvider).value ?? const <HabitItem>[];
    final today = DateTime.now();

    if (habits.isEmpty) {
      return EmptyStateView(
        icon: Icons.local_fire_department_outlined,
        title: 'No habits tracked yet',
        message: 'Build daily or weekly habits with streaks and a 7-day completion strip.',
        action: FilledButton.icon(
          onPressed: _showCreateHabitDialog,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add Habit'),
        ),
      );
    }

    return Column(
      children: habits.map((h) {
        final doneToday = h.isCompletedOn(today);
        final streak = h.currentStreak(today);
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(h.title, style: theme.textTheme.titleLarge),
                            Text(
                              '${h.scheduleType} • Streak: $streak day${streak == 1 ? '' : 's'}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      FilledButton(
                        onPressed: () => ref
                            .read(productivityServiceProvider)
                            .toggleHabitForDate(h, today),
                        child: Text(doneToday ? 'Done' : 'Check In'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(7, (idx) {
                      final day = today.subtract(Duration(days: 6 - idx));
                      final hit = h.isCompletedOn(day);
                      return Column(
                        children: [
                          Text(
                            DateFormat('E').format(day).substring(0, 2),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: () => ref
                                .read(productivityServiceProvider)
                                .toggleHabitForDate(h, day),
                            child: Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: hit
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.surface,
                                border: Border.all(
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                              child: hit
                                  ? Icon(
                                      Icons.check_rounded,
                                      size: 16,
                                      color: theme.colorScheme.onPrimary,
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildNotesTab(BuildContext context) {
    final theme = Theme.of(context);
    final all = ref.watch(notesProvider).value ?? const <NoteItem>[];
    final q = _searchQuery.toLowerCase();
    final notes = q.isEmpty
        ? all
        : all
              .where(
                (n) =>
                    n.title.toLowerCase().contains(q) ||
                    n.content.toLowerCase().contains(q),
              )
              .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search_rounded),
            hintText: 'Search notes and journal...',
          ),
          onChanged: (v) => setState(() => _searchQuery = v),
        ),
        const SizedBox(height: 16),
        if (notes.isEmpty)
          EmptyStateView(
            icon: Icons.sticky_note_2_outlined,
            title: 'No notes yet',
            message: 'Capture Markdown notes, quick ideas, or daily personal journal entries locally.',
            action: FilledButton.icon(
              onPressed: () => _showEditNoteDialog(),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New Note'),
            ),
          )
        else
          for (final n in notes) ...[
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                onTap: () => _showEditNoteDialog(existing: n),
                leading: LiquidGlassIconBadge(
                  icon: n.pinned
                      ? Icons.push_pin_rounded
                      : (n.noteType == 'journal'
                            ? Icons.menu_book_rounded
                            : Icons.sticky_note_2_outlined),
                  size: 42,
                  iconSize: 20,
                ),
                title: Text(n.title, style: theme.textTheme.titleMedium),
                subtitle: Text(
                  n.content.isEmpty ? n.noteType : n.content,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () =>
                      ref.read(productivityServiceProvider).deleteNote(n),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _buildRemindersTab(BuildContext context) {
    final theme = Theme.of(context);
    final reminders =
        ref.watch(remindersProvider).value ?? const <ReminderItem>[];
    final fmt = DateFormat('MMM d, HH:mm');

    if (reminders.isEmpty) {
      return EmptyStateView(
        icon: Icons.notifications_none_rounded,
        title: 'No scheduled reminders',
        message: 'Schedule native offline Android AlarmManager / Linux desktop notifications with Quiet Hours and Snooze.',
        action: FilledButton.icon(
          onPressed: _showCreateReminderDialog,
          icon: const Icon(Icons.add_alarm_rounded, size: 18),
          label: const Text('Schedule Reminder'),
        ),
      );
    }

    return Column(
      children: reminders.map((r) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.title, style: theme.textTheme.titleMedium),
                            Text(
                              '${fmt.format(r.effectiveTriggerAt)} • ${r.category}'
                              '${r.recurrenceRule != 'none' ? ' • ${r.recurrenceRule}' : ''}'
                              '${r.deviceOnly ? ' • Local only' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: r.enabled,
                        onChanged: (v) => ref
                            .read(productivityServiceProvider)
                            .updateReminder(r.copyWith(enabled: v)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: () => ref
                            .read(productivityServiceProvider)
                            .snoozeReminder(r, const Duration(minutes: 10)),
                        child: const Text('Snooze 10m'),
                      ),
                      TextButton(
                        onPressed: () => ref
                            .read(productivityServiceProvider)
                            .deleteReminder(r),
                        child: Text(
                          'Delete',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAssistantTab(BuildContext context) {
    final theme = Theme.of(context);
    final ai = ref.read(localAiServiceProvider);
    final memories = ref.watch(aiMemoriesProvider).value ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const LiquidGlassIconBadge(
                      icon: Icons.auto_awesome_outlined,
                      size: 44,
                      iconSize: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ai.config.assistantName,
                            style: theme.textTheme.titleLarge,
                          ),
                          Text(
                            'Offline Deterministic + Optional Local Ollama / Authorized Laptop Assist',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Assistant persona & privacy',
                      icon: const Icon(Icons.tune_rounded),
                      onPressed: _showAiPrivacySettings,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final sample in const [
                      'Summarize my day',
                      'Device status',
                      'Add task Review notes',
                      'Remind me stretch in 15m',
                    ])
                      ActionChip(
                        label: Text(sample),
                        onPressed: () {
                          _aiInputCtrl.text = sample;
                          _sendAiPrompt();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (final msg in _chat) ...[
          Align(
            alignment: msg.isUser
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Card(
                color: msg.isUser
                    ? theme.colorScheme.primary
                    : theme.colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        msg.text,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: msg.isUser
                              ? theme.colorScheme.onPrimary
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      if (msg.provider != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          msg.provider!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (msg.proposedAction != null && !msg.actionDone) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () async {
                            final outcome = await ai.executeConfirmedAction(
                              msg.proposedAction!,
                            );
                            if (mounted) {
                              setState(() {
                                msg.actionDone = true;
                                _chat.add(
                                  _ChatBubble(
                                    isUser: false,
                                    text: outcome,
                                    provider: 'Confirmed Action',
                                  ),
                                );
                              });
                            }
                          },
                          icon: const Icon(Icons.check_rounded, size: 17),
                          label: Text(
                            'Confirm: ${msg.proposedAction!.summary}',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _aiInputCtrl,
                decoration: const InputDecoration(
                  hintText: 'Ask in English or Telugu, or run a command...',
                ),
                onSubmitted: (_) => _sendAiPrompt(),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: _aiBusy ? null : _sendAiPrompt,
              child: Text(_aiBusy ? '...' : 'Send'),
            ),
          ],
        ),
        const SizedBox(height: 22),
        SectionHeader(
          title: 'Personal Memory (${memories.length})',
          subtitle: 'User-controlled facts stored strictly on this device',
          trailing: TextButton(
            onPressed: () async {
              final ctrl = TextEditingController();
              final val = await showDialog<String>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Add Personal Memory'),
                  content: TextField(
                    controller: ctrl,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Prefer morning workouts at 7 AM',
                    ),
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
              if (val != null && val.isNotEmpty) {
                await ref.read(appDatabaseProvider).addAiMemory(val);
              }
            },
            child: const Text('Add'),
          ),
        ),
        const SizedBox(height: 8),
        for (final m in memories)
          Card(
            child: ListTile(
              title: Text(m.content),
              trailing: IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () =>
                    ref.read(appDatabaseProvider).deleteAiMemory(m.id),
              ),
            ),
          ),
      ],
    );
  }

  VoidCallback? _primaryAddHandler() => switch (_activeTab) {
    'tasks' => () => _showCreateTaskDialog(),
    'goals' => _showCreateGoalDialog,
    'habits' => _showCreateHabitDialog,
    'notes' => () => _showEditNoteDialog(),
    'reminders' => _showCreateReminderDialog,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final addAction = _primaryAddHandler();
    return Scaffold(
      body: VercelScrollBody(
        children: [
          FlowingPageHeader(
            title: 'Workspace',
            subtitle: 'Local-first tasks, goals, habits, notes, reminders & AI',
            actions: [
              if (addAction != null)
                FilledButton.icon(
                  onPressed: addAction,
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: const Text('New'),
                ),
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in _tabs) ...[
                  ChoiceChip(
                    selected: _activeTab == t.$1,
                    label: Text(t.$2),
                    onSelected: (_) => setState(() {
                      _activeTab = t.$1;
                      _searchQuery = '';
                    }),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          switch (_activeTab) {
            'goals' => _buildGoalsTab(context),
            'habits' => _buildHabitsTab(context),
            'notes' => _buildNotesTab(context),
            'reminders' => _buildRemindersTab(context),
            'assistant' => _buildAssistantTab(context),
            _ => _buildTasksTab(context),
          },
        ],
      ),
    );
  }
}

class _ChatBubble {
  _ChatBubble({
    required this.isUser,
    required this.text,
    this.provider,
    this.proposedAction,
  });

  final bool isUser;
  final String text;
  final String? provider;
  final ProposedAssistantAction? proposedAction;
  bool actionDone = false;
}
