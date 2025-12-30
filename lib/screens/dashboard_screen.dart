import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/calendar_item.dart';
import '../models/class_item.dart';
import '../models/exam.dart';
import '../models/task.dart';
import '../repositories/intelliplan_repository.dart';
import '../services/pomodoro_controller.dart';

enum DashboardCalendarView { day, month }

enum DashboardTasksView { current, past, overdue }

enum DashboardSimpleView { current, past }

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
  String? _error;

  List<Task> _tasks = const [];
  List<ClassItem> _classes = const [];
  List<Exam> _exams = const [];

  DashboardCalendarView _calendarView = DashboardCalendarView.day;
  DateTime _selected = DateTime.now();
  late Future<List<_ScheduleItem>> _scheduleFuture;

  DashboardTasksView _dashTasksView = DashboardTasksView.current;
  DashboardSimpleView _dashExamsView = DashboardSimpleView.current;

  @override
  void initState() {
    super.initState();
    widget.pomodoro.addListener(_onPomodoroChanged);
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _now = DateTime.now());
    });
    _scheduleFuture = _buildSchedule();
    _refreshAll();
  }

  @override
  void dispose() {
    widget.pomodoro.removeListener(_onPomodoroChanged);
    _clock?.cancel();
    _clock = null;
    super.dispose();
  }

  void _onPomodoroChanged() {
    if (!mounted) return;
    setState(() {});
  }

  String get _todayIso => _isoDate.format(DateTime.now());

  String get _selectedIso => _isoDate.format(_selected);

  String get _greeting {
    final h = _now.hour;
    if (h >= 18) return 'Good evening';
    if (h >= 12) return 'Good afternoon';
    return 'Good morning';
  }

  Future<void> _refreshAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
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

    setState(() {
      _tasks = tasks;
      _classes = classes;
      _exams = exams;
      _error = null;
      _loading = false;
      _scheduleFuture = _buildSchedule();
    });
  }

  void _setSelected(DateTime next, {bool switchToDayView = false}) {
    setState(() {
      _selected = next;
      if (switchToDayView) {
        _calendarView = DashboardCalendarView.day;
      }
      _scheduleFuture = _buildSchedule();
    });
  }

  bool _isDone(Task t) => t.isDone;

  bool _isOverdue(Task t) {
    final due = (t.dueDate ?? '').trim();
    if (due.isEmpty) return false;
    return !_isDone(t) && due.compareTo(_todayIso) < 0;
  }

  bool _isPending(Task t) {
    if (_isDone(t)) return false;
    final due = (t.dueDate ?? '').trim();
    return due.isEmpty || due.compareTo(_todayIso) >= 0;
  }

  bool _isDueToday(Task t) {
    final due = (t.dueDate ?? '').trim();
    return !_isDone(t) && due.isNotEmpty && due == _todayIso;
  }

  int get _pendingCount => _tasks.where(_isPending).length;
  int get _overdueCount => _tasks.where(_isOverdue).length;
  int get _completedCount => _tasks.where(_isDone).length;
  int get _dueTodayCount => _tasks.where(_isDueToday).length;

  String _formatTime12(int hh, int mm) {
    final ampm = hh >= 12 ? 'PM' : 'AM';
    final display = (hh % 12) == 0 ? 12 : (hh % 12);
    return '$display:${mm.toString().padLeft(2, '0')} $ampm';
  }

  ({int hh, int mm})? _parseTimeParts(String? raw) {
    if (raw == null) return null;
    final t = raw.trim();
    if (t.isEmpty) return null;
    final parts = t.split(':');
    if (parts.isEmpty) return null;
    final hh = int.tryParse(parts[0]) ?? -1;
    final mm = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    if (hh < 0 || hh > 23 || mm < 0 || mm > 59) return null;
    return (hh: hh, mm: mm);
  }

  DateTime _startOfWeekMonday(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    final day = (d.weekday + 6) % 7;
    return d.subtract(Duration(days: day));
  }

  String _dayAbbrev(DateTime d) =>
      ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1];

  bool _classMatchesDate(ClassItem c, DateTime date) {
    if (c.isArchived) return false;

    final startsAt = c.startsAt;
    if (startsAt != null) {
      final iso = _isoDate.format(startsAt.toLocal());
      if (iso == _isoDate.format(date)) return true;
    }

    final daysRaw = (c.days ?? '').trim();
    if (daysRaw.isEmpty) return false;
    final day = _dayAbbrev(date);
    final days = daysRaw
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    return days.contains(day);
  }

  Widget _timerPanel() {
    final cs = Theme.of(context).colorScheme;

    String mmss(int seconds) {
      final m = (seconds ~/ 60).toString().padLeft(2, '0');
      final s = (seconds % 60).toString().padLeft(2, '0');
      return '$m:$s';
    }

    return Card(
      color: cs.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$_dueTodayCount ${_dueTodayCount == 1 ? 'Task' : 'Tasks'} due today.',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _greeting,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 140,
              height: 140,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: widget.pomodoro.progress.clamp(0, 1),
                    strokeWidth: 10,
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.pomodoro.modeLabel),
                      Text(
                        mmss(widget.pomodoro.remainingSeconds),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              children: [
                IconButton(
                  tooltip: 'Timer settings',
                  onPressed: widget.onOpenTimerSettings,
                  icon: const Icon(Icons.settings),
                ),
                IconButton(
                  tooltip: widget.pomodoro.state.running ? 'Pause' : 'Start',
                  onPressed: widget.pomodoro.toggleRunning,
                  icon: Icon(
                    widget.pomodoro.state.running
                        ? Icons.pause
                        : Icons.play_arrow,
                  ),
                ),
                IconButton(
                  tooltip: 'Reset',
                  onPressed: widget.pomodoro.reset,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statsRow() {
    final cs = Theme.of(context).colorScheme;

    Widget stat({
      required String title,
      required String value,
      required IconData icon,
      required Color background,
      required Color foreground,
    }) {
      return Card(
        color: background,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: cs.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: foreground.withValues(alpha: 0.9),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(
                        context,
                      ).textTheme.labelLarge?.copyWith(color: foreground),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: Theme.of(
                    context,
                  ).textTheme.headlineSmall?.copyWith(color: foreground),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Right now',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: foreground.withValues(alpha: 0.85),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
    }

    final tiles = <Widget>[
      stat(
        title: 'Pending Tasks',
        value: '$_pendingCount',
        icon: Icons.schedule,
        background: cs.primaryContainer,
        foreground: cs.onPrimaryContainer,
      ),
      stat(
        title: 'Overdue Tasks',
        value: '$_overdueCount',
        icon: Icons.warning_amber_rounded,
        background: cs.errorContainer,
        foreground: cs.onErrorContainer,
      ),
      stat(
        title: 'Tasks Completed',
        value: '$_completedCount',
        icon: Icons.check_circle_outline,
        background: cs.tertiaryContainer,
        foreground: cs.onTertiaryContainer,
      ),
      stat(
        title: 'Your Streak',
        value: '0',
        icon: Icons.local_fire_department_outlined,
        background: cs.secondaryContainer,
        foreground: cs.onSecondaryContainer,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 700 ? 2 : 4;
        final ratio = switch (columns) {
          2 => 2.1,
          _ => constraints.maxWidth < 900 ? 1.5 : 2.0,
        };

        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: ratio,
          children: tiles,
        );
      },
    );
  }

  Widget _weekCalendar() {
    final weekStart = _startOfWeekMonday(_selected);
    const dayCount = 14;
    final days = List.generate(
      dayCount,
      (i) => weekStart.add(Duration(days: i)),
    );

    return SizedBox(
      height: 64,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final d in days)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 86,
                  child: OutlinedButton(
                    onPressed: () => _setSelected(d),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      backgroundColor: _isoDate.format(d) == _selectedIso
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_dayAbbrev(d)),
                        Text('${d.day}'),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 6,
                          child: _classes.any((c) => _classMatchesDate(c, d))
                              ? DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _monthCalendar() {
    final base = DateTime(_selected.year, _selected.month, 1);
    final gridStart = _startOfWeekMonday(base);
    final days = List.generate(42, (i) => gridStart.add(Duration(days: i)));

    return Column(
      children: [
        Row(
          children: const [
            Expanded(child: Center(child: Text('Mon'))),
            Expanded(child: Center(child: Text('Tue'))),
            Expanded(child: Center(child: Text('Wed'))),
            Expanded(child: Center(child: Text('Thu'))),
            Expanded(child: Center(child: Text('Fri'))),
            Expanded(child: Center(child: Text('Sat'))),
            Expanded(child: Center(child: Text('Sun'))),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: 1.2,
          ),
          itemCount: days.length,
          itemBuilder: (context, i) {
            final d = days[i];
            final isSelected = _isoDate.format(d) == _selectedIso;
            final isMuted = d.month != _selected.month;
            return OutlinedButton(
              onPressed: () => _setSelected(d, switchToDayView: true),
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: isSelected
                    ? Theme.of(context).colorScheme.primaryContainer
                    : null,
              ),
              child: Text(
                '${d.day}',
                style: TextStyle(
                  color: isMuted
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : null,
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _dayChip() {
    final dayName = [
      'SUN',
      'MON',
      'TUE',
      'WED',
      'THU',
      'FRI',
      'SAT',
    ][_selected.weekday % 7];
    return Row(
      children: [
        Chip(label: Text('$dayName ${_selected.day}')),
        const Spacer(),
      ],
    );
  }

  Future<List<_ScheduleItem>> _buildSchedule() async {
    final iso = _selectedIso;

    List<CalendarItem> calEvents = const [];
    List<Exam> exams = const [];
    try {
      calEvents = await widget.repo.getCalendarEventsForDay(day: _selected);
    } catch (_) {
      calEvents = const [];
    }
    try {
      exams = await widget.repo.getExams(date: iso);
    } catch (_) {
      exams = const [];
    }

    final tasks = _tasks;
    final classes = _classes.where((c) => !c.isArchived).toList();

    final buckets = List.generate(24, (_) => <_ScheduleItem>[]);

    int? hourIndex(int hh) {
      if (hh < 0 || hh > 23) return null;
      return hh;
    }

    void add(int bucketIndex, _ScheduleItem item) {
      buckets[bucketIndex].add(item);
    }

    for (final ev in calEvents) {
      final title = ev.title.trim();
      if (title.isEmpty) continue;

      if (ev.allDay) {
        add(
          0,
          _ScheduleItem(
            sort: 0,
            type: _ScheduleType.event,
            text: 'All day — $title',
          ),
        );
        continue;
      }

      final hh = ev.start.toLocal().hour;
      final mm = ev.start.toLocal().minute;
      final idx = hourIndex(hh);
      if (idx == null) continue;
      add(
        idx,
        _ScheduleItem(
          sort: hh * 60 + mm,
          type: _ScheduleType.event,
          text: '${_formatTime12(hh, mm)} — $title',
        ),
      );
    }

    for (final t in tasks.where((t) => (t.dueDate ?? '') == iso && !t.isDone)) {
      final title = t.title.trim().isEmpty ? 'Untitled' : t.title.trim();
      final parts = _parseTimeParts(t.dueTime);
      if (parts == null) {
        add(
          0,
          _ScheduleItem(
            sort: 1,
            type: _ScheduleType.task,
            text: 'All day — $title',
          ),
        );
        continue;
      }
      final idx = hourIndex(parts.hh);
      if (idx == null) continue;
      add(
        idx,
        _ScheduleItem(
          sort: parts.hh * 60 + parts.mm,
          type: _ScheduleType.task,
          text: '${_formatTime12(parts.hh, parts.mm)} — $title',
        ),
      );
    }

    for (final c in classes.where((c) => _classMatchesDate(c, _selected))) {
      final name = ((c.subject ?? c.name).trim());
      if (name.isEmpty) continue;
      final start = _parseTimeParts(c.startTime);
      if (start == null) {
        add(
          0,
          _ScheduleItem(
            sort: 2,
            type: _ScheduleType.clazz,
            text: 'All day — $name',
          ),
        );
        continue;
      }
      final idx = hourIndex(start.hh);
      if (idx == null) continue;

      var label = _formatTime12(start.hh, start.mm);
      final end = _parseTimeParts(c.endTime);
      if (end != null) {
        label = '$label–${_formatTime12(end.hh, end.mm)}';
      }

      add(
        idx,
        _ScheduleItem(
          sort: start.hh * 60 + start.mm,
          type: _ScheduleType.clazz,
          text: '$label — $name',
        ),
      );
    }

    for (final ex in exams.where(
      (e) => (e.status ?? 'scheduled').toLowerCase() != 'done',
    )) {
      final title = ex.title.trim();
      if (title.isEmpty) continue;
      final time = _parseTimeParts(ex.examTime);
      if (time == null) {
        add(
          0,
          _ScheduleItem(
            sort: 3,
            type: _ScheduleType.exam,
            text: 'All day — Exam: $title',
          ),
        );
        continue;
      }
      final idx = hourIndex(time.hh);
      if (idx == null) continue;
      add(
        idx,
        _ScheduleItem(
          sort: time.hh * 60 + time.mm,
          type: _ScheduleType.exam,
          text: '${_formatTime12(time.hh, time.mm)} — Exam: $title',
        ),
      );
    }

    final out = <_ScheduleItem>[];
    for (var i = 0; i < buckets.length; i++) {
      buckets[i].sort((a, b) => a.sort.compareTo(b.sort));
      out.addAll(buckets[i]);
    }
    return out;
  }

  Widget _calendarCard() {
    final cs = Theme.of(context).colorScheme;

    return Card(
      color: cs.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.calendar_month,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  'Calendar',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                DropdownButton<DashboardCalendarView>(
                  value: _calendarView,
                  items: const [
                    DropdownMenuItem(
                      value: DashboardCalendarView.day,
                      child: Text('Day'),
                    ),
                    DropdownMenuItem(
                      value: DashboardCalendarView.month,
                      child: Text('Month'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setState(() {
                      _calendarView = v;
                      if (v == DashboardCalendarView.day) {
                        _scheduleFuture = _buildSchedule();
                      }
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_calendarView == DashboardCalendarView.month) ...[
              _monthCalendar(),
            ] else ...[
              _weekCalendar(),
              const SizedBox(height: 8),
              _dayChip(),
              const SizedBox(height: 8),
              FutureBuilder<List<_ScheduleItem>>(
                future: _scheduleFuture,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final items = snap.data ?? const [];
                  if (items.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.notifications_none,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'No reminders for this day.',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final rows = List.generate(24, (i) => <_ScheduleItem>[]);

                  for (final it in items) {
                    final hour = (it.sort ~/ 60).clamp(0, 23);
                    rows[hour].add(it);
                  }

                  return Column(
                    children: [
                      for (var h = 0; h <= 23; h++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 64,
                                child: Text(
                                  _formatTime12(h, 0).replaceAll(':00', ''),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final it in rows[h])
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        child: _SchedulePill(item: it),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Task> _dashTasksFiltered() {
    final view = _dashTasksView;

    final list = _tasks.where((t) {
      return switch (view) {
        DashboardTasksView.past => t.isDone,
        DashboardTasksView.overdue => _isOverdue(t),
        DashboardTasksView.current => _isPending(t),
      };
    }).toList();

    list.sort((a, b) {
      final ad = (a.dueDate ?? '').trim();
      final bd = (b.dueDate ?? '').trim();
      if (ad.isEmpty && bd.isNotEmpty) return 1;
      if (ad.isNotEmpty && bd.isEmpty) return -1;
      if (ad != bd) return ad.compareTo(bd);
      return b.id.compareTo(a.id);
    });

    return list;
  }

  List<ClassItem> _dashClassesFiltered() {
    final list = _classes.where((c) => !c.isArchived).toList();

    list.sort((a, b) {
      final as = (a.startTime ?? '').trim();
      final bs = (b.startTime ?? '').trim();
      if (as.isNotEmpty && bs.isNotEmpty && as != bs) return as.compareTo(bs);
      if (as.isNotEmpty && bs.isEmpty) return -1;
      if (as.isEmpty && bs.isNotEmpty) return 1;
      return (a.subject ?? a.name).compareTo(b.subject ?? b.name);
    });

    return list;
  }

  List<Exam> _dashExamsFiltered() {
    final view = _dashExamsView;
    final today = _todayIso;

    final list = _exams.where((x) {
      final d = x.examDate.trim();
      if (d.isEmpty) return view != DashboardSimpleView.past;
      if (view == DashboardSimpleView.past) return d.compareTo(today) < 0;
      return d.compareTo(today) >= 0;
    }).toList();

    list.sort((a, b) {
      if (a.examDate != b.examDate) return a.examDate.compareTo(b.examDate);
      final at = (a.examTime ?? '').trim();
      final bt = (b.examTime ?? '').trim();
      if (at.isNotEmpty && bt.isNotEmpty && at != bt) return at.compareTo(bt);
      if (at.isNotEmpty && bt.isEmpty) return -1;
      if (at.isEmpty && bt.isNotEmpty) return 1;
      return b.id.compareTo(a.id);
    });

    return list;
  }

  Widget _bottomPanels() {
    final cs = Theme.of(context).colorScheme;

    final tasksFiltered = _dashTasksFiltered();
    final classesFiltered = _dashClassesFiltered();
    final examsFiltered = _dashExamsFiltered();

    String formatTimeAmerican(String? timeStr) {
      if (timeStr == null || timeStr.trim().isEmpty) return '';
      final parts = timeStr.split(':');
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
      final ampm = h >= 12 ? 'PM' : 'AM';
      final displayHour = (h % 12) == 0 ? 12 : (h % 12);
      return '$displayHour:${m.toString().padLeft(2, '0')} $ampm';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: cs.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.school_outlined,
                      size: 18,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Classes',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (classesFiltered.isEmpty)
                  const Text('No classes to display.')
                else
                  ...classesFiltered.take(5).map((c) {
                    final meta = <String>[];
                    if ((c.days ?? '').trim().isNotEmpty) {
                      meta.add(
                        c.days!
                            .split(',')
                            .map((s) => s.trim())
                            .where((s) => s.isNotEmpty)
                            .join(', '),
                      );
                    }
                    if ((c.startTime ?? '').trim().isNotEmpty &&
                        (c.endTime ?? '').trim().isNotEmpty) {
                      meta.add(
                        '${formatTimeAmerican(c.startTime)} - ${formatTimeAmerican(c.endTime)}',
                      );
                    } else if ((c.time ?? '').trim().isNotEmpty) {
                      meta.add(c.time!.trim());
                    }
                    if ((c.professor ?? '').trim().isNotEmpty) {
                      meta.add(c.professor!.trim());
                    }
                    return ListTile(
                      dense: true,
                      title: Text(
                        ((c.subject ?? c.name).trim()).isEmpty
                            ? 'Untitled'
                            : (c.subject ?? c.name).trim(),
                      ),
                      subtitle: meta.isEmpty ? null : Text(meta.join(' • ')),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: cs.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.checklist, size: 18, color: cs.onSurfaceVariant),
                    const SizedBox(width: 8),
                    Text(
                      'Tasks (${tasksFiltered.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 140,
                      child: DropdownButtonFormField<DashboardTasksView>(
                        key: ValueKey(_dashTasksView),
                        initialValue: _dashTasksView,
                        items: const [
                          DropdownMenuItem(
                            value: DashboardTasksView.current,
                            child: Text('Current'),
                          ),
                          DropdownMenuItem(
                            value: DashboardTasksView.past,
                            child: Text('Past'),
                          ),
                          DropdownMenuItem(
                            value: DashboardTasksView.overdue,
                            child: Text('Overdue'),
                          ),
                        ],
                        onChanged: (v) => setState(
                          () =>
                              _dashTasksView = v ?? DashboardTasksView.current,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (tasksFiltered.isEmpty)
                  const Text('No tasks to display.')
                else
                  ...tasksFiltered.take(5).map((t) {
                    final meta = <String>[];
                    if ((t.subject ?? '').trim().isNotEmpty) {
                      meta.add(t.subject!.trim());
                    }
                    if ((t.dueDate ?? '').trim().isNotEmpty) {
                      meta.add(t.dueDate!.trim());
                    }
                    return ListTile(
                      dense: true,
                      title: Text(
                        t.title.trim().isEmpty ? 'Untitled' : t.title.trim(),
                      ),
                      subtitle: meta.isEmpty ? null : Text(meta.join(' • ')),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: cs.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.assignment_outlined,
                      size: 18,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Exams',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 120,
                      child: DropdownButtonFormField<DashboardSimpleView>(
                        key: ValueKey(_dashExamsView),
                        initialValue: _dashExamsView,
                        items: const [
                          DropdownMenuItem(
                            value: DashboardSimpleView.current,
                            child: Text('Current'),
                          ),
                          DropdownMenuItem(
                            value: DashboardSimpleView.past,
                            child: Text('Past'),
                          ),
                        ],
                        onChanged: (v) => setState(
                          () =>
                              _dashExamsView = v ?? DashboardSimpleView.current,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (examsFiltered.isEmpty)
                  const Text('No exams to display.')
                else
                  ...examsFiltered.take(5).map((x) {
                    final meta = <String>[];
                    if ((x.subject ?? '').trim().isNotEmpty) {
                      meta.add(x.subject!.trim());
                    }
                    if (x.examDate.trim().isNotEmpty) {
                      meta.add(x.examDate.trim());
                    }
                    if ((x.examTime ?? '').trim().isNotEmpty) {
                      meta.add(formatTimeAmerican(x.examTime));
                    }
                    if ((x.location ?? '').trim().isNotEmpty) {
                      meta.add(x.location!.trim());
                    }
                    return ListTile(
                      dense: true,
                      title: Text(
                        x.title.trim().isEmpty ? 'Untitled' : x.title.trim(),
                      ),
                      subtitle: meta.isEmpty ? null : Text(meta.join(' • ')),
                    );
                  }),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final cs = Theme.of(context).colorScheme;

    final header = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _greeting,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: cs.onSurfaceVariant,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            DateFormat('h:mm a').format(_now),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          Text(
            _dateLabel.format(_now),
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: cs.outlineVariant),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                avatar: Icon(Icons.today, size: 16, color: cs.onSurfaceVariant),
                label: Text(
                  'Due today: $_dueTodayCount',
                  style: TextStyle(color: cs.onSurface),
                ),
                backgroundColor: cs.surfaceContainerLow,
                side: BorderSide(color: cs.outlineVariant),
              ),
              Chip(
                avatar: Icon(
                  Icons.schedule,
                  size: 16,
                  color: cs.onSurfaceVariant,
                ),
                label: Text(
                  'Pending: $_pendingCount',
                  style: TextStyle(color: cs.onSurface),
                ),
                backgroundColor: cs.surfaceContainerLow,
                side: BorderSide(color: cs.outlineVariant),
              ),
              Chip(
                avatar: Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: cs.onSurfaceVariant,
                ),
                label: Text(
                  'Overdue: $_overdueCount',
                  style: TextStyle(color: cs.onSurface),
                ),
                backgroundColor: cs.surfaceContainerLow,
                side: BorderSide(color: cs.outlineVariant),
              ),
            ],
          ),
        ],
      ),
    );

    return Container(
      color: cs.surfaceContainerLow,
      child: RefreshIndicator(
        onRefresh: _refreshAll,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            header,
            const SizedBox(height: 12),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: TextStyle(color: cs.error)),
              ),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 1000;

                if (!wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _timerPanel(),
                      const SizedBox(height: 12),
                      _statsRow(),
                      const SizedBox(height: 12),
                      _calendarCard(),
                      const SizedBox(height: 12),
                      _bottomPanels(),
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _timerPanel(),
                          const SizedBox(height: 12),
                          _statsRow(),
                          const SizedBox(height: 12),
                          _calendarCard(),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: _bottomPanels()),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

enum _ScheduleType { event, task, clazz, exam }

class _ScheduleItem {
  const _ScheduleItem({
    required this.sort,
    required this.type,
    required this.text,
  });

  final int sort;
  final _ScheduleType type;
  final String text;
}

class _SchedulePill extends StatelessWidget {
  const _SchedulePill({required this.item});

  final _ScheduleItem item;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = switch (item.type) {
      _ScheduleType.event => Theme.of(context).colorScheme.primaryContainer,
      _ScheduleType.task => Theme.of(context).colorScheme.secondaryContainer,
      _ScheduleType.clazz => Theme.of(context).colorScheme.tertiaryContainer,
      _ScheduleType.exam => Theme.of(context).colorScheme.errorContainer,
    };

    final icon = switch (item.type) {
      _ScheduleType.event => Icons.event,
      _ScheduleType.task => Icons.checklist,
      _ScheduleType.clazz => Icons.school,
      _ScheduleType.exam => Icons.edit_note,
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: cs.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(child: Text(item.text)),
        ],
      ),
    );
  }
}
