import 'package:dio/dio.dart';

import '../api/api_client.dart';
import '../models/calendar_item.dart';
import '../models/class_item.dart';
import '../models/exam.dart';
import '../models/task.dart';
import '../models/user.dart';
import '../services/local_class_store.dart';
import '../services/local_task_store.dart';

class IntelliPlanRepository {
  IntelliPlanRepository(this._api);

  final ApiClient _api;
  final LocalTaskStore _localTasks = LocalTaskStore();
  final LocalClassStore _localClasses = LocalClassStore();

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _four(int n) => n.toString().padLeft(4, '0');
  static String _isoDate(DateTime d) {
    return '${_four(d.year)}-${_two(d.month)}-${_two(d.day)}';
  }

  static String _isoDateTimeLocal(DateTime d) {
    return '${_four(d.year)}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
  }

  bool _isUnauthorized(Object error) {
    if (error is ApiAuthRequiredException) return true;
    if (error is DioException) {
      final code = error.response?.statusCode;
      return code == 401 || code == 403;
    }
    return false;
  }

  bool _isOffline(Object error) {
    if (error is! DioException) return false;
    if (error.response == null) return true;
    return error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout;
  }

  Future<User> login({
    required String email,
    required String password,
    required bool remember,
  }) async {
    final json = await _api.postJson(
      'lib/api/login.php',
      body: {'email': email, 'password': password, 'remember': remember},
    );
    final userJson = (json['user'] as Map?)?.cast<String, dynamic>();
    if (userJson == null) throw ApiException('Login response missing user');
    return User.fromJson(userJson);
  }

  Future<User> getSessionUser() async {
    final json = await _api.getJsonMap('lib/api/session.php');
    final userJson = (json['user'] as Map?)?.cast<String, dynamic>();
    if (userJson == null) throw ApiException('Session response missing user');
    return User.fromJson(userJson);
  }

  Future<void> logout() async {
    try {
      await _api.postJson('lib/api/logout.php');
    } catch (_) {}
    await _api.clearCookies();
  }

  Future<List<Task>> getTasks() async {
    try {
      final raw = await _api.getJsonList('lib/api/tasks.php');
      return raw
          .whereType<Map>()
          .map((m) => Task.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) return _localTasks.loadTasks();
      rethrow;
    }
  }

  Future<Task> createTask({
    required String title,
    String? subject,
    String? dueDate,
    String? dueTime,
    String? details,
  }) async {
    try {
      final json = await _api.postJson(
        'lib/api/tasks.php',
        body: {
          'title': title,
          'subject': (subject?.trim().isEmpty ?? true) ? null : subject?.trim(),
          'due_date': (dueDate?.trim().isEmpty ?? true)
              ? null
              : dueDate?.trim(),
          'due_time': (dueTime?.trim().isEmpty ?? true)
              ? null
              : dueTime?.trim(),
          'details': (details?.trim().isEmpty ?? true) ? null : details?.trim(),
        },
      );
      return Task.fromJson(json);
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) {
        return _localTasks.addTask(
          title: title,
          subject: (subject?.trim().isEmpty ?? true) ? null : subject?.trim(),
          dueDate: (dueDate?.trim().isEmpty ?? true) ? null : dueDate?.trim(),
          dueTime: (dueTime?.trim().isEmpty ?? true) ? null : dueTime?.trim(),
          details: (details?.trim().isEmpty ?? true) ? null : details?.trim(),
        );
      }
      rethrow;
    }
  }

  Future<Task> updateTask(Task task, {String? overrideStatus}) async {
    if (task.id <= 0) {
      return _localTasks.updateTask(task, overrideStatus: overrideStatus);
    }

    try {
      final json = await _api.putJson(
        'lib/api/tasks.php',
        body: task.toUpdatePayload(overrideStatus: overrideStatus),
      );
      return Task.fromJson(json);
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) {
        return _localTasks.updateTask(task, overrideStatus: overrideStatus);
      }
      rethrow;
    }
  }

  Future<void> deleteTask(int id) async {
    if (id <= 0) {
      await _localTasks.deleteTask(id);
      return;
    }

    try {
      await _api.deleteJson('lib/api/tasks.php', body: {'id': id});
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) {
        await _localTasks.deleteTask(id);
        return;
      }
      rethrow;
    }
  }

  Future<List<ClassItem>> getClasses({
    String view = 'all',
    String? subject,
  }) async {
    try {
      final raw = await _api.getJsonList(
        'lib/api/classes.php',
        query: {
          'view': view,
          if (subject != null && subject.trim().isNotEmpty)
            'subject': subject.trim(),
        },
      );
      return raw
          .whereType<Map>()
          .map((m) => ClassItem.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) {
        return _localClasses.loadClasses(view: view, subject: subject);
      }
      rethrow;
    }
  }

  Future<ClassItem> createClass({
    required String subject,
    required String startTime,
    required String endTime,
    required List<String> days,
    String? professor,
  }) async {
    try {
      final json = await _api.postJson(
        'lib/api/classes.php',
        body: {
          'name': subject,
          'subject': subject,
          'start_time': startTime,
          'end_time': endTime,
          'days': days,
          'professor': (professor?.trim().isEmpty ?? true)
              ? null
              : professor?.trim(),
        },
      );
      return ClassItem.fromJson(json);
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) {
        return _localClasses.addClass(
          subject: subject,
          startTime: startTime,
          endTime: endTime,
          days: days,
          professor: professor,
        );
      }
      rethrow;
    }
  }

  Future<ClassItem> updateClass(ClassItem cls, {String? overrideStatus}) async {
    if (cls.id <= 0) {
      return _localClasses.updateClass(cls, overrideStatus: overrideStatus);
    }

    try {
      final json = await _api.putJson(
        'lib/api/classes.php',
        body: cls.toUpdatePayload(overrideStatus: overrideStatus),
      );
      return ClassItem.fromJson(json);
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) {
        return _localClasses.updateClass(cls, overrideStatus: overrideStatus);
      }
      rethrow;
    }
  }

  Future<void> deleteClass(int id) async {
    if (id <= 0) {
      await _localClasses.deleteClass(id);
      return;
    }

    try {
      await _api.deleteJson('lib/api/classes.php', body: {'id': id});
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) {
        await _localClasses.deleteClass(id);
        return;
      }
      rethrow;
    }
  }

  Future<List<Exam>> getExams({String? date}) async {
    try {
      final raw = await _api.getJsonList(
        'lib/api/exams.php',
        query: {
          if (date != null && date.trim().isNotEmpty) 'date': date.trim(),
        },
      );
      return raw
          .whereType<Map>()
          .map((m) => Exam.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) return const [];
      rethrow;
    }
  }

  Future<Exam> createExam({
    required String title,
    String? subject,
    required String examDate,
    String? examTime,
    String? location,
    String? notes,
  }) async {
    final json = await _api.postJson(
      'lib/api/exams.php',
      body: {
        'title': title,
        'subject': (subject?.trim().isEmpty ?? true) ? null : subject?.trim(),
        'exam_date': examDate,
        'exam_time': (examTime?.trim().isEmpty ?? true)
            ? null
            : examTime?.trim(),
        'location': (location?.trim().isEmpty ?? true)
            ? null
            : location?.trim(),
        'notes': (notes?.trim().isEmpty ?? true) ? null : notes?.trim(),
      },
    );
    return Exam.fromJson(json);
  }

  Future<List<CalendarItem>> getCalendarEventsForDay({
    required DateTime day,
  }) async {
    try {
      final raw = await _api.getJsonList(
        'lib/api/calendar.php',
        query: {
          'start': _isoDateTimeLocal(_startOfDay(day)),
          'end': _isoDateTimeLocal(_endOfDay(day)),
        },
      );
      final items = _normalizeCalendarEvents(raw);
      items.sort((a, b) => a.start.compareTo(b.start));
      return items;
    } catch (e) {
      if (_isUnauthorized(e) || _isOffline(e)) return const [];
      rethrow;
    }
  }

  Future<List<CalendarItem>> getCalendarItemsForRange({
    required DateTime start,
    required DateTime end,
  }) async {
    List<dynamic> calendarRaw = const [];
    try {
      calendarRaw = await _api.getJsonList(
        'lib/api/calendar.php',
        query: {
          'start': _isoDateTimeLocal(_startOfDay(start)),
          'end': _isoDateTimeLocal(_endOfDay(end)),
        },
      );
    } catch (e) {
      if (!(_isUnauthorized(e) || _isOffline(e))) rethrow;
    }

    List<Task> tasks = const [];
    try {
      tasks = await getTasks();
    } catch (e) {
      if (!(_isUnauthorized(e) || _isOffline(e))) rethrow;
      tasks = const [];
    }

    List<ClassItem> classes = const [];
    try {
      classes = await getClasses(view: 'all');
    } catch (e) {
      if (!(_isUnauthorized(e) || _isOffline(e))) rethrow;
      classes = const [];
    }

    final items = <CalendarItem>[];
    items.addAll(_normalizeCalendarEvents(calendarRaw));
    items.addAll(_normalizeTaskEventsFromModels(tasks, start: start, end: end));
    items.addAll(
      _normalizeClassEventsFromModels(classes, start: start, end: end),
    );
    items.sort((a, b) => a.start.compareTo(b.start));
    return items;
  }

  List<CalendarItem> _normalizeClassEventsFromModels(
    List<ClassItem> classes, {
    required DateTime start,
    required DateTime end,
  }) {
    final items = <CalendarItem>[];
    final startDay = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);

    for (final c in classes) {
      if (c.isArchived) continue;

      final startTime = _parseTimeOfDay(c.startTime ?? c.time);
      final endTime = _parseTimeOfDay(c.endTime);
      if (startTime == null) continue;

      final daySet = _parseDays(c.days);
      if (daySet.isEmpty) continue;

      final startsAtLimit = c.startsAt == null
          ? null
          : DateTime(c.startsAt!.year, c.startsAt!.month, c.startsAt!.day);

      for (
        DateTime d = startDay;
        !d.isAfter(endDay);
        d = d.add(const Duration(days: 1))
      ) {
        if (startsAtLimit != null && d.isBefore(startsAtLimit)) continue;
        if (!daySet.contains(_weekdayAbbrev(d))) continue;

        final startDt = DateTime(
          d.year,
          d.month,
          d.day,
          startTime.hh,
          startTime.mm,
        );
        final endDt = endTime == null
            ? null
            : DateTime(d.year, d.month, d.day, endTime.hh, endTime.mm);

        final title = ((c.subject ?? c.name).trim().isEmpty)
            ? 'Class'
            : (c.subject ?? c.name).trim();
        final desc = (c.professor ?? '').trim();

        items.add(
          CalendarItem(
            id: 'class:${c.id}:$d',
            title: title,
            start: startDt,
            end: endDt,
            allDay: false,
            description: desc,
            source: CalendarItemSource.classItem,
            dueTime: null,
          ),
        );
      }
    }

    return items;
  }

  ({int hh, int mm})? _parseTimeOfDay(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return null;
    final parts = s.split(':');
    if (parts.isEmpty) return null;
    final hh = int.tryParse(parts[0]) ?? -1;
    final mm = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? -1;
    if (hh < 0 || hh > 23 || mm < 0 || mm > 59) return null;
    return (hh: hh, mm: mm);
  }

  Set<String> _parseDays(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return const <String>{};
    final parts = s
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .map((p) => p.length >= 3 ? p.substring(0, 3) : p);
    return parts.toSet();
  }

  String _weekdayAbbrev(DateTime d) {
    return switch (d.weekday) {
      DateTime.monday => 'Mon',
      DateTime.tuesday => 'Tue',
      DateTime.wednesday => 'Wed',
      DateTime.thursday => 'Thu',
      DateTime.friday => 'Fri',
      DateTime.saturday => 'Sat',
      _ => 'Sun',
    };
  }

  List<CalendarItem> _normalizeTaskEventsFromModels(
    List<Task> tasks, {
    required DateTime start,
    required DateTime end,
  }) {
    final items = <CalendarItem>[];
    final startIso = _isoDate(start);
    final endIso = _isoDate(end);

    for (final t in tasks) {
      final due = (t.dueDate ?? '').trim();
      if (due.isEmpty) continue;
      if (t.isDone) continue;
      if (due.compareTo(startIso) < 0 || due.compareTo(endIso) > 0) continue;

      final dueTime = (t.dueTime ?? '').trim();
      final timePart = dueTime.isNotEmpty
          ? (dueTime.length == 5 ? '$dueTime:00' : dueTime)
          : '00:00:00';

      final startDt = DateTime.tryParse('${due}T$timePart');
      if (startDt == null) continue;

      items.add(
        CalendarItem(
          id: 'task:${t.id}',
          title: t.title.trim().isEmpty ? 'Task' : t.title.trim(),
          start: startDt,
          end: null,
          allDay: true,
          description: (t.subject ?? '').trim(),
          source: CalendarItemSource.task,
          dueTime: dueTime.isNotEmpty ? dueTime : null,
        ),
      );
    }

    return items;
  }

  List<CalendarItem> _normalizeCalendarEvents(List<dynamic> raw) {
    final items = <CalendarItem>[];
    for (final e in raw) {
      if (e is! Map) continue;
      final map = e.cast<String, dynamic>();
      final startStr = map['start'] as String?;
      if (startStr == null) continue;
      final start = DateTime.tryParse(startStr);
      if (start == null) continue;
      final endStr = map['end'] as String?;
      final end = endStr == null ? null : DateTime.tryParse(endStr);
      final allDay = (map['allDay'] == true) || (map['all_day'] == 1);
      items.add(
        CalendarItem(
          id: (map['id']?.toString() ?? '0'),
          title: (map['title'] as String?) ?? 'Untitled',
          start: start,
          end: end,
          allDay: allDay,
          description: (map['description'] as String?) ?? '',
          source: CalendarItemSource.calendar,
          dueTime: null,
        ),
      );
    }
    return items;
  }

  DateTime _startOfDay(DateTime d) => DateTime(d.year, d.month, d.day, 0, 0, 0);
  DateTime _endOfDay(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59);
}
