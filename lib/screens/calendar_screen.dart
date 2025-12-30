import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/calendar_item.dart';
import '../models/user.dart';
import '../repositories/intelliplan_repository.dart';

enum CalendarMode { week, month }

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.repo});

  final IntelliPlanRepository repo;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  CalendarMode _mode = CalendarMode.week;
  DateTime _currentDate = DateTime.now();
  bool _loading = true;
  String? _error;
  User? _user;
  List<CalendarItem> _items = const [];
  Timer? _refreshTimer;

  static final DateFormat _monthLabel = DateFormat('MMMM yyyy');
  static final DateFormat _dayLabel = DateFormat('EEE');
  static final DateFormat _rangeShort = DateFormat('MMM d');
  static final DateFormat _timeFmt = DateFormat('hh:mm a');

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _loadItemsOnly();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      User? user;
      try {
        user = await widget.repo.getSessionUser();
      } catch (_) {
        user = null;
      }
      final items = await _fetchItemsForCurrentRange();
      if (!mounted) return;
      setState(() {
        _user = user;
        _items = items;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadItemsOnly() async {
    try {
      final items = await _fetchItemsForCurrentRange();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    }
  }

  DateTime _startOfWeek(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    final weekday = d.weekday;
    return d.subtract(Duration(days: weekday - DateTime.monday));
  }

  DateTime _endOfWeek(DateTime weekStart) {
    return weekStart.add(const Duration(days: 6));
  }

  Future<List<CalendarItem>> _fetchItemsForCurrentRange() async {
    if (_mode == CalendarMode.week) {
      final start = _startOfWeek(_currentDate);
      final end = _endOfWeek(start);
      return widget.repo.getCalendarItemsForRange(start: start, end: end);
    }
    final first = DateTime(_currentDate.year, _currentDate.month, 1);
    final last = DateTime(_currentDate.year, _currentDate.month + 1, 0);
    return widget.repo.getCalendarItemsForRange(start: first, end: last);
  }

  String _rangeLabel() {
    if (_mode == CalendarMode.week) {
      final start = _startOfWeek(_currentDate);
      final end = _endOfWeek(start);
      return '${_rangeShort.format(start)} – ${_rangeShort.format(end)}';
    }
    return _monthLabel.format(
      DateTime(_currentDate.year, _currentDate.month, 1),
    );
  }

  void _shift(int delta) {
    setState(() {
      if (_mode == CalendarMode.week) {
        _currentDate = _currentDate.add(Duration(days: 7 * delta));
      } else {
        _currentDate = DateTime(
          _currentDate.year,
          _currentDate.month + delta,
          1,
        );
      }
      _loading = true;
    });
    _loadItemsOnly().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  void _goToday() {
    setState(() {
      _currentDate = DateTime.now();
      _loading = true;
    });
    _loadItemsOnly().whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  List<CalendarItem> _itemsForDay(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return _items
        .where(
          (e) =>
              e.start.year == d.year &&
              e.start.month == d.month &&
              e.start.day == d.day,
        )
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  String _timeLabel(CalendarItem item) {
    if (item.source == CalendarItemSource.task) {
      return item.dueTime != null ? 'Due ${item.dueTime}' : 'Due';
    }
    if (item.source == CalendarItemSource.classItem) {
      if (item.end == null) return _timeFmt.format(item.start.toLocal());
      return '${_timeFmt.format(item.start.toLocal())} – ${_timeFmt.format(item.end!.toLocal())}';
    }
    if (item.allDay) return 'All day';
    final start = _timeFmt.format(item.start.toLocal());
    if (item.end == null) return start;
    return '$start – ${_timeFmt.format(item.end!.toLocal())}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          if (_user != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text(
                      _user!.email,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Calendar',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          _rangeLabel(),
                          style: TextStyle(color: Theme.of(context).hintColor),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => _shift(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  TextButton(onPressed: _goToday, child: const Text('Today')),
                  IconButton(
                    onPressed: () => _shift(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedButton<CalendarMode>(
                segments: const [
                  ButtonSegment(value: CalendarMode.week, label: Text('Week')),
                  ButtonSegment(
                    value: CalendarMode.month,
                    label: Text('Month'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (v) {
                  final next = v.first;
                  setState(() {
                    _mode = next;
                    _loading = true;
                  });
                  _loadItemsOnly().whenComplete(() {
                    if (mounted) setState(() => _loading = false);
                  });
                },
              ),
            ),
            const SizedBox(height: 8),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: _mode == CalendarMode.week
                  ? _buildWeekView()
                  : _buildMonthView(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeekView() {
    final start = _startOfWeek(_currentDate);
    final today = DateTime.now();
    final days = List.generate(7, (i) => start.add(Duration(days: i)));

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      itemCount: days.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final day = days[index];
        final isToday =
            day.year == today.year &&
            day.month == today.month &&
            day.day == today.day;
        final items = _itemsForDay(day);
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _dayLabel.format(day),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 8),
                    Text('${day.day}'),
                    if (isToday)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Today',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (items.isEmpty)
                  Opacity(
                    opacity: 0.6,
                    child: Text(
                      'No events',
                      style: TextStyle(color: Theme.of(context).hintColor),
                    ),
                  )
                else
                  ...items.map(
                    (e) => _EventTile(item: e, timeLabel: _timeLabel(e)),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMonthView() {
    final first = DateTime(_currentDate.year, _currentDate.month, 1);
    final daysInMonth = DateTime(
      _currentDate.year,
      _currentDate.month + 1,
      0,
    ).day;
    final offset = (first.weekday + 6) % 7;
    final totalCells = offset + daysInMonth;
    final today = DateTime.now();

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
        childAspectRatio: 0.85,
      ),
      itemCount: totalCells,
      itemBuilder: (context, index) {
        if (index < offset) {
          return const SizedBox.shrink();
        }
        final dayNum = index - offset + 1;
        final day = DateTime(_currentDate.year, _currentDate.month, dayNum);
        final isToday =
            day.year == today.year &&
            day.month == today.month &&
            day.day == today.day;
        final items = _itemsForDay(day);
        final shown = items.take(3).toList();
        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).dividerColor),
            borderRadius: BorderRadius.circular(10),
            color: isToday
                ? Theme.of(
                    context,
                  ).colorScheme.primaryContainer.withValues(alpha: 0.35)
                : null,
          ),
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$dayNum',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 4),
              ...shown.map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    children: [
                      Icon(
                        e.source == CalendarItemSource.task
                            ? Icons.task_alt_rounded
                            : (e.source == CalendarItemSource.classItem
                                  ? Icons.school_rounded
                                  : Icons.event_rounded),
                        size: 12,
                        color: e.source == CalendarItemSource.task
                            ? Theme.of(context).colorScheme.tertiary
                            : (e.source == CalendarItemSource.classItem
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context).colorScheme.secondary),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          e.title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (items.length > shown.length)
                Text(
                  '+${items.length - shown.length} more',
                  style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context).hintColor,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.item, required this.timeLabel});

  final CalendarItem item;
  final String timeLabel;

  @override
  Widget build(BuildContext context) {
    final isTask = item.source == CalendarItemSource.task;
    final isClass = item.source == CalendarItemSource.classItem;
    final kindLabel = isTask ? 'Task' : (isClass ? 'Class' : 'Event');
    final kindIcon = isTask
        ? Icons.task_alt_rounded
        : (isClass ? Icons.school_rounded : Icons.event_rounded);
    final bg = isTask
        ? Theme.of(
            context,
          ).colorScheme.tertiaryContainer.withValues(alpha: 0.45)
        : (isClass
              ? Theme.of(
                  context,
                ).colorScheme.primaryContainer.withValues(alpha: 0.45)
              : Theme.of(
                  context,
                ).colorScheme.secondaryContainer.withValues(alpha: 0.45));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                kindIcon,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            isTask && item.description.isNotEmpty
                ? '$kindLabel • $timeLabel • ${item.description}'
                : '$kindLabel • $timeLabel',
            style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
          ),
        ],
      ),
    );
  }
}
