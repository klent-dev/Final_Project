enum CalendarItemSource { calendar, task, classItem }

class CalendarItem {
  const CalendarItem({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.allDay,
    required this.description,
    required this.source,
    required this.dueTime,
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime? end;
  final bool allDay;
  final String description;
  final CalendarItemSource source;
  final String? dueTime;
}
