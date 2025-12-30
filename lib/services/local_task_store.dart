import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/task.dart';

class LocalTaskStore {
  static const String _tasksKey = 'local_tasks_v1';
  static const String _nextIdKey = 'local_tasks_next_id_v1';

  Future<List<Task>> loadTasks() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_tasksKey);
    if (raw == null || raw.trim().isEmpty) return const [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => Task.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<Task> addTask({
    required String title,
    String? subject,
    String? dueDate,
    String? dueTime,
    String? details,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    var nextId = prefs.getInt(_nextIdKey) ?? -1;
    if (nextId >= 0) nextId = -1;

    final task = Task(
      id: nextId,
      title: title,
      status: 'open',
      subject: subject,
      dueDate: dueDate,
      dueTime: dueTime,
      details: details,
    );

    final tasks = await loadTasks();
    final updated = [task, ...tasks.where((t) => t.id != task.id)];
    await _persist(prefs, updated);

    await prefs.setInt(_nextIdKey, nextId - 1);
    return task;
  }

  Future<Task> updateTask(Task task, {String? overrideStatus}) async {
    final prefs = await SharedPreferences.getInstance();
    final tasks = await loadTasks();

    final updated = tasks.map((t) {
      if (t.id != task.id) return t;
      return Task(
        id: task.id,
        title: task.title,
        status: overrideStatus ?? task.status,
        details: task.details,
        subject: task.subject,
        dueDate: task.dueDate,
        dueTime: task.dueTime,
      );
    }).toList();

    await _persist(prefs, updated);
    return Task(
      id: task.id,
      title: task.title,
      status: overrideStatus ?? task.status,
      details: task.details,
      subject: task.subject,
      dueDate: task.dueDate,
      dueTime: task.dueTime,
    );
  }

  Future<void> deleteTask(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final tasks = await loadTasks();
    final updated = tasks.where((t) => t.id != id).toList();
    await _persist(prefs, updated);
  }

  Future<void> _persist(SharedPreferences prefs, List<Task> tasks) async {
    final encoded = jsonEncode(tasks.map((t) => t.toJson()).toList());
    await prefs.setString(_tasksKey, encoded);
  }
}
