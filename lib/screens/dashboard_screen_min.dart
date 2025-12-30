import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/class_item.dart';
import '../models/exam.dart';
import '../models/task.dart';
import '../repositories/intelliplan_repository.dart';
import '../services/pomodoro_controller.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.repo,
    required this.pomodoro,
    required this.onOpenTimerSettings,
  });

  final IntelliPlanRepository repo;
  final PomodoroController pomodoro;
  final VoidCallback onOpenTimerSettings;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static final _isoDate = DateFormat('yyyy-MM-dd');
  static final _dateLabel = DateFormat('EEEE, MMMM d');

  Timer? _clock;
  DateTime _now = DateTime.now();

  bool _loading = true;

  List<Task> _tasks = const [];
  List<ClassItem> _classes = const [];
  List<Exam> _exams = const [];

  @override
  void initState() {
    super.initState();
    widget.pomodoro.addListener(_onPomodoroChanged);
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
    _refresh();
  }

  @override
  void dispose() {
    widget.pomodoro.removeListener(_onPomodoroChanged);
    _clock?.cancel();
    super.dispose();
  }

  void _onPomodoroChanged() {
    if (!mounted) return;
    setState(() {});
  }

  String get _todayIso => _isoDate.format(DateTime.now());

  String get _greeting {
    final h = _now.hour;
    if (h >= 18) return 'Good evening';
    if (h >= 12) return 'Good afternoon';
    return 'Good morning';
  }

  bool _isDone(Task t) => t.isDone;

  bool _isDueToday(Task t) {
    final due = (t.dueDate ?? '').trim();
    return !_isDone(t) && due.isNotEmpty && due == _todayIso;
  }

  bool _isOverdue(Task t) {
    final due = (t.dueDate ?? '').trim();
    return !_isDone(t) && due.isNotEmpty && due.compareTo(_todayIso) < 0;
  }

  int get _dueTodayCount => _tasks.where(_isDueToday).length;
  int get _overdueCount => _tasks.where(_isOverdue).length;
  int get _completedCount => _tasks.where(_isDone).length;
  int get _currentCount => _tasks.length - _completedCount;

  Future<void> _refresh() async {
    setState(() => _loading = true);

    List<Task> tasks = const [];
    List<ClassItem> classes = const [];
    List<Exam> exams = const [];

    try {
      tasks = await widget.repo.getTasks();
    } catch (_) {
      tasks = const [];
    }

    try {
      classes = await widget.repo.getClasses(view: 'all');
    } catch (_) {
      classes = const [];
    }

    try {
      exams = await widget.repo.getExams();
    } catch (_) {
      exams = const [];
    }

    if (!mounted) return;
    setState(() {
      _tasks = tasks;
      _classes = classes;
      _exams = exams;
      _loading = false;
    });
  }

  String _dayAbbrev(DateTime d) =>
      ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1];

  bool _classMatchesToday(ClassItem c) {
    if (c.isArchived) return false;

    final startsAt = c.startsAt;
    if (startsAt != null && _isoDate.format(startsAt.toLocal()) == _todayIso) {
      return true;
    }

    final daysRaw = (c.days ?? '').trim();
    if (daysRaw.isEmpty) return false;

    final today = _dayAbbrev(DateTime.now());
    return daysRaw
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .contains(today);
  }

  List<Task> get _todayTasks {
    final list = _tasks.where(_isDueToday).toList();
    list.sort((a, b) => (a.dueTime ?? '').compareTo(b.dueTime ?? ''));
    return list;
  }

  List<ClassItem> get _todayClasses {
    final list = _classes.where(_classMatchesToday).toList();
    list.sort((a, b) => (a.startTime ?? '').compareTo(b.startTime ?? ''));
    return list;
  }

  List<Exam> get _upcomingExams {
    final nowIso = _todayIso;
    final list = _exams.where((e) {
      final d = e.examDate.trim();
      return d.isNotEmpty && d.compareTo(nowIso) >= 0;
    }).toList();
    list.sort((a, b) => a.examDate.compareTo(b.examDate));
    return list;
  }

  String _formatTimeAmerican(String? timeStr) {
    final t = (timeStr ?? '').trim();
    if (t.isEmpty) return '';
    final parts = t.split(':');
    final hh = int.tryParse(parts[0]) ?? -1;
    final mm = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    if (hh < 0 || hh > 23 || mm < 0 || mm > 59) return t;

    final ampm = hh >= 12 ? 'PM' : 'AM';
    final display = (hh % 12) == 0 ? 12 : (hh % 12);
    return '$display:${mm.toString().padLeft(2, '0')} $ampm';
  }

  Widget _card({required Widget child}) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: cs.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (_loading) {
      return Container(
        color: cs.surfaceContainerLow,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(),
      );
    }

    final todayTasks = _todayTasks;
    final todayClasses = _todayClasses;
    final upcomingExams = _upcomingExams;

    return Container(
      color: cs.surfaceContainerLow,
      child: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _card(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _greeting,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _dateLabel.format(_now),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: widget.onOpenTimerSettings,
                    icon: const Icon(Icons.timer_outlined),
                    label: const Text('Timer'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.checklist,
                        size: 18,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Tasks',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _Stat(label: 'Current', value: _currentCount),
                      _Stat(label: 'Due Today', value: _dueTodayCount),
                      _Stat(label: 'Overdue', value: _overdueCount),
                      _Stat(label: 'Done', value: _completedCount),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.class_, size: 18, color: cs.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Text(
                        'Today\'s Classes',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (todayClasses.isEmpty)
                    Text(
                      'No classes today.',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    )
                  else
                    for (final c in todayClasses.take(5))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            const Icon(Icons.class_, size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                ((c.subject ?? c.name).trim()).isEmpty
                                    ? 'Untitled class'
                                    : (c.subject ?? c.name).trim(),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              (c.startTime ?? '').trim().isNotEmpty &&
                                      (c.endTime ?? '').trim().isNotEmpty
                                  ? '${_formatTimeAmerican(c.startTime)} - ${_formatTimeAmerican(c.endTime)}'
                                  : (c.time ?? '').trim(),
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.today, size: 18, color: cs.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Text(
                        'Tasks Due Today',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (todayTasks.isEmpty)
                    Text(
                      'No tasks due today.',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    )
                  else
                    for (final t in todayTasks.take(5))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Icon(
                              t.isDone
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(t.title)),
                            const SizedBox(width: 10),
                            Text(
                              _formatTimeAmerican(t.dueTime),
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.event_note,
                        size: 18,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Upcoming Exams',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (upcomingExams.isEmpty)
                    Text(
                      'No upcoming exams.',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    )
                  else
                    for (final x in upcomingExams.take(5))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            const Icon(Icons.event_note, size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                x.title.trim().isEmpty
                                    ? 'Exam'
                                    : x.title.trim(),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              [
                                x.examDate.trim(),
                                _formatTimeAmerican(x.examTime),
                              ].where((s) => s.isNotEmpty).join('  '),
                              style: TextStyle(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(value.toString(), style: style.titleLarge),
        const SizedBox(height: 2),
        Text(label, style: style.labelMedium),
      ],
    );
  }
}
