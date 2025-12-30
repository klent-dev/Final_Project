import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/class_item.dart';
import '../providers/class_providers.dart';
import '../repositories/intelliplan_repository.dart';

class ClassesScreen extends ConsumerStatefulWidget {
  const ClassesScreen({super.key, required this.repo});

  final IntelliPlanRepository repo;

  @override
  ConsumerState<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends ConsumerState<ClassesScreen> {
  bool _initialLoading = true;
  String? _error;

  bool _showAddPanel = false;
  final _subjectCtrl = TextEditingController();
  final _profCtrl = TextEditingController();
  TimeOfDay? _start;
  TimeOfDay? _end;
  final Set<String> _days = <String>{};

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final ok = await ref.read(classesNotifierProvider.notifier).refresh();
      if (!mounted) return;
      setState(() {
        _initialLoading = false;
        _error = ok ? null : 'Failed to load classes.';
      });
    });
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _profCtrl.dispose();
    super.dispose();
  }

  String _formatTime(TimeOfDay t) {
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  String _formatTimeAmerican(String? timeStr) {
    if (timeStr == null || timeStr.trim().isEmpty) return '';
    final parts = timeStr.split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    final ampm = h >= 12 ? 'PM' : 'AM';
    final displayHour = (h % 12) == 0 ? 12 : (h % 12);
    return '$displayHour:${m.toString().padLeft(2, '0')} $ampm';
  }

  Future<void> _toggleArchive(ClassItem c) async {
    final wasArchived = c.isArchived;
    final ok = await ref
        .read(classesNotifierProvider.notifier)
        .toggleArchive(c);
    if (!mounted) return;

    if (!ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to update class.')));
      return;
    }

    if (!wasArchived) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This class is now completed and will be put in the past.',
          ),
        ),
      );
    }
  }

  Future<void> _deleteClass(ClassItem c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete class'),
        content: const Text('Delete this class?'),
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
    _deleteWithUndo(c);
  }

  void _deleteWithUndo(ClassItem cls) {
    ref.read(classesNotifierProvider.notifier).deleteOptimistic(cls.id);

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Class deleted.'),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'UNDO',
            onPressed: () {
              ref.read(classesNotifierProvider.notifier).undoDelete(cls.id);
            },
          ),
        ),
      );
  }

  Future<void> _pickStart() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _start ?? TimeOfDay.now(),
    );
    if (picked == null) return;
    setState(() => _start = picked);
  }

  Future<void> _pickEnd() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _end ?? TimeOfDay.now(),
    );
    if (picked == null) return;
    setState(() => _end = picked);
  }

  Future<void> _submitAdd() async {
    final subject = _subjectCtrl.text.trim();
    if (subject.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Subject is required.')));
      return;
    }
    if (_start == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Start time is required.')));
      return;
    }
    if (_end == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('End time is required.')));
      return;
    }
    if (_days.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('At least one day must be selected.')),
      );
      return;
    }

    final professor = _profCtrl.text.trim();
    final startStr = _formatTime(_start!);
    final endStr = _formatTime(_end!);
    final daysList = _days.toList();

    setState(() {
      _showAddPanel = false;
      _subjectCtrl.clear();
      _profCtrl.clear();
      _start = null;
      _end = null;
      _days.clear();
    });

    try {
      await ref
          .read(classesNotifierProvider.notifier)
          .addClass(
            subject: subject,
            startTime: startStr,
            endTime: endStr,
            days: daysList,
            professor: professor,
          );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Failed to save class.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final classes = ref.watch(filteredClassesProvider);
    final filter = ref.watch(classFilterStateProvider);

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
          Icon(Icons.school_outlined, color: cs.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Classes',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          FilledButton(
            onPressed: () => setState(() => _showAddPanel = !_showAddPanel),
            child: Text(_showAddPanel ? 'Close' : 'Add Class'),
          ),
        ],
      ),
    );

    return Container(
      color: cs.surfaceContainerLow,
      child: RefreshIndicator(
        onRefresh: () async {
          final ok = await ref.read(classesNotifierProvider.notifier).refresh();
          if (!mounted) return;
          setState(() => _error = ok ? null : 'Failed to load classes.');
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
                    SegmentedButton<ClassFilter>(
                      segments: const [
                        ButtonSegment(
                          value: ClassFilter.current,
                          label: Text('Current'),
                        ),
                        ButtonSegment(
                          value: ClassFilter.past,
                          label: Text('Past'),
                        ),
                      ],
                      selected: {
                        filter == ClassFilter.past
                            ? ClassFilter.past
                            : ClassFilter.current,
                      },
                      onSelectionChanged: (s) {
                        ref.read(classFilterStateProvider.notifier).state =
                            s.first;
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Classes (${classes.length})',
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
                        'Add class',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _subjectCtrl,
                        decoration: InputDecoration(
                          labelText: 'Subject',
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
                            child: OutlinedButton(
                              onPressed: _pickStart,
                              child: Text(
                                _start == null
                                    ? 'Start time'
                                    : _start!.format(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _pickEnd,
                              child: Text(
                                _end == null
                                    ? 'End time'
                                    : _end!.format(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Days',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children:
                            const [
                              'Mon',
                              'Tue',
                              'Wed',
                              'Thu',
                              'Fri',
                              'Sat',
                              'Sun',
                            ].map((d) {
                              final selected = _days.contains(d);
                              return FilterChip(
                                label: Text(d),
                                selected: selected,
                                onSelected: (v) {
                                  setState(() {
                                    if (v) {
                                      _days.add(d);
                                    } else {
                                      _days.remove(d);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _profCtrl,
                        decoration: InputDecoration(
                          labelText: 'Professor (optional)',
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
                            onPressed: () =>
                                setState(() => _showAddPanel = false),
                            child: const Text('Cancel'),
                          ),
                          const Spacer(),
                          FilledButton(
                            onPressed: _submitAdd,
                            child: const Text('Save'),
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
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(_error!, style: TextStyle(color: cs.error)),
              )
            else if (classes.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text('No classes to display.'),
              )
            else
              ...classes.map((c) {
                final parts = <String>[];
                if ((c.days ?? '').trim().isNotEmpty) parts.add(c.days!.trim());
                if ((c.startTime ?? '').trim().isNotEmpty &&
                    (c.endTime ?? '').trim().isNotEmpty) {
                  parts.add(
                    '${_formatTimeAmerican(c.startTime)} - ${_formatTimeAmerican(c.endTime)}',
                  );
                } else if ((c.time ?? '').trim().isNotEmpty) {
                  parts.add(c.time!.trim());
                }
                if ((c.professor ?? '').trim().isNotEmpty) {
                  parts.add(c.professor!.trim());
                }

                final title = ((c.subject ?? c.name).trim());

                final leading = CircleAvatar(
                  radius: 18,
                  backgroundColor: cs.primaryContainer,
                  foregroundColor: cs.onPrimaryContainer,
                  child: const Icon(Icons.school, size: 18),
                );

                return outlinedCard(
                  child: ListTile(
                    leading: leading,
                    title: Text(title.isEmpty ? 'Untitled Class' : title),
                    subtitle: parts.isEmpty ? null : Text(parts.join(' • ')),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: c.isArchived
                              ? 'Mark as current'
                              : 'Mark as past',
                          onPressed: () => _toggleArchive(c),
                          icon: Icon(
                            c.isArchived ? Icons.refresh : Icons.check,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete class',
                          onPressed: () => _deleteClass(c),
                          icon: const Icon(Icons.close),
                        ),
                      ],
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
