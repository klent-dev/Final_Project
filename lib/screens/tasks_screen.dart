import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../models/task.dart';
import '../providers/task_providers.dart';
import '../repositories/intelliplan_repository.dart';

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key, required this.repo});

  final IntelliPlanRepository repo;

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  static final _isoDate = DateFormat('yyyy-MM-dd');

  bool _initialLoading = true;
  String? _error;

  bool _showAddPanel = false;
  bool _savingAdd = false;
  final _addTitle = TextEditingController();
  final _addSubject = TextEditingController();
  final _addDueDate = TextEditingController();
  final _addDueTime = TextEditingController();
  final _addDetails = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final ok = await ref.read(tasksNotifierProvider.notifier).refresh();
      if (!mounted) return;
      setState(() {
        _initialLoading = false;
        _error = ok ? null : 'Failed to load tasks.';
      });
    });
  }

  @override
  void dispose() {
    _addTitle.dispose();
    _addSubject.dispose();
    _addDueDate.dispose();
    _addDueTime.dispose();
    _addDetails.dispose();
    super.dispose();
  }

  Future<void> _toggleDone(Task task) async {
    await ref.read(tasksNotifierProvider.notifier).toggleDone(task);
  }

  Future<void> _confirmDelete(Task task) async {
    const msg = 'Delete this task? This cannot be undone.';

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task'),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    _deleteWithUndo(task);
  }

  void _deleteWithUndo(Task task) {
    ref.read(tasksNotifierProvider.notifier).deleteOptimistic(task.id);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Task deleted.'),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'UNDO',
            onPressed: () {
              ref.read(tasksNotifierProvider.notifier).undoDelete(task.id);
            },
          ),
        ),
      );
  }

  Future<void> _pickDate(TextEditingController target) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      initialDate: now,
    );
    if (picked == null) return;
    target.text = _isoDate.format(picked);
  }

  Future<void> _pickTime(TextEditingController target) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked == null) return;
    target.text =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _submitAdd() async {
    if (_savingAdd) return;
    final title = _addTitle.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Title is required.')));
      return;
    }

    setState(() => _savingAdd = true);
    try {
      final created = await ref
          .read(tasksNotifierProvider.notifier)
          .addTask(
            title: title,
            subject: _addSubject.text.trim(),
            dueDate: _addDueDate.text.trim(),
            dueTime: _addDueTime.text.trim(),
            details: _addDetails.text.trim(),
          );

      _addTitle.clear();
      _addSubject.clear();
      _addDueDate.clear();
      _addDueTime.clear();
      _addDetails.clear();

      if (!mounted) return;
      setState(() => _showAddPanel = false);

      final msg = created.id <= 0
          ? 'Task saved locally (guest mode).'
          : 'Task saved.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiAuthRequiredException
          ? 'Backend requires login — saved locally instead.'
          : 'Failed to save task.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _savingAdd = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tasks = ref.watch(filteredTasksProvider);
    final filter = ref.watch(taskFilterStateProvider);

    Widget outlinedCard({required Widget child}) {
      return Card(
        color: cs.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: cs.outlineVariant),
        ),
        child: child,
      );
    }

    final header = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.checklist, color: cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Tasks', style: Theme.of(context).textTheme.titleLarge),
          ),
          FilledButton(
            onPressed: () => setState(() => _showAddPanel = !_showAddPanel),
            child: Text(_showAddPanel ? 'Close' : 'Add Task'),
          ),
        ],
      ),
    );

    return Container(
      color: cs.surfaceContainerLow,
      child: RefreshIndicator(
        onRefresh: () async {
          final ok = await ref.read(tasksNotifierProvider.notifier).refresh();
          if (!mounted) return;
          setState(() => _error = ok ? null : 'Failed to load tasks.');
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            header,
            const SizedBox(height: 12),
            outlinedCard(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SegmentedButton<TaskFilter>(
                      segments: const [
                        ButtonSegment(
                          value: TaskFilter.current,
                          label: Text('Current'),
                        ),
                        ButtonSegment(
                          value: TaskFilter.completed,
                          label: Text('Completed'),
                        ),
                        ButtonSegment(
                          value: TaskFilter.overdue,
                          label: Text('Overdue'),
                        ),
                      ],
                      selected: {filter},
                      onSelectionChanged: (s) =>
                          ref.read(taskFilterStateProvider.notifier).state =
                              s.first,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Tasks (${tasks.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),

            if (_showAddPanel) ...[
              outlinedCard(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Add task',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _addTitle,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: 'Title',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _addSubject,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: 'Subject (optional)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _addDueDate,
                              readOnly: true,
                              decoration: InputDecoration(
                                labelText: 'Due Date (optional)',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                isDense: true,
                              ),
                              onTap: () => _pickDate(_addDueDate),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _addDueTime,
                              readOnly: true,
                              decoration: InputDecoration(
                                labelText: 'Due Time (optional)',
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                isDense: true,
                              ),
                              onTap: () => _pickTime(_addDueTime),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _addDetails,
                        maxLines: 3,
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          labelText: 'Details (optional)',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          TextButton(
                            onPressed: _savingAdd
                                ? null
                                : () => setState(() => _showAddPanel = false),
                            child: const Text('Cancel'),
                          ),
                          const Spacer(),
                          FilledButton(
                            onPressed: _savingAdd ? null : _submitAdd,
                            child: _savingAdd
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Save'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            if (_initialLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null && tasks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(_error!, style: TextStyle(color: cs.error)),
              )
            else if (tasks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: outlinedCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'No tasks to display.',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        const Text('Add your first task to get started.'),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => setState(() => _showAddPanel = true),
                          child: const Text('Add Task'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              ...tasks.map((t) {
                final meta = <String>[];
                if ((t.subject ?? '').trim().isNotEmpty) {
                  meta.add(t.subject!.trim());
                }
                if ((t.dueDate ?? '').trim().isNotEmpty) {
                  meta.add(t.dueDate!.trim());
                }
                if ((t.dueTime ?? '').trim().isNotEmpty) {
                  meta.add(t.dueTime!.trim());
                }

                final details = (t.details ?? '').trim();
                final subtitleParts = <String>[];
                if (meta.isNotEmpty) subtitleParts.add(meta.join(' • '));
                if (details.isNotEmpty) subtitleParts.add(details);

                final leading = CircleAvatar(
                  radius: 18,
                  backgroundColor: t.isDone
                      ? cs.secondaryContainer
                      : cs.primaryContainer,
                  foregroundColor: t.isDone
                      ? cs.onSecondaryContainer
                      : cs.onPrimaryContainer,
                  child: Icon(
                    t.isDone ? Icons.check : Icons.radio_button_unchecked,
                    size: 18,
                  ),
                );

                return outlinedCard(
                  child: ListTile(
                    leading: leading,
                    title: Text(t.title.isEmpty ? 'Untitled' : t.title),
                    subtitle: subtitleParts.isEmpty
                        ? null
                        : Text(
                            subtitleParts.join('\n'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                    onTap: () => _toggleDone(t),
                    trailing: IconButton(
                      tooltip: 'Delete',
                      onPressed: () => _confirmDelete(t),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
