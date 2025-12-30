import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/class_item.dart';

class LocalClassStore {
  static const String _classesKey = 'local_classes_v1';
  static const String _nextIdKey = 'local_classes_next_id_v1';

  Future<List<ClassItem>> loadClasses({
    String view = 'all',
    String? subject,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_classesKey);
    if (raw == null || raw.trim().isEmpty) return const [];

    List<ClassItem> classes;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      classes = decoded
          .whereType<Map>()
          .map((m) => ClassItem.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }

    final normalizedView = view.trim().toLowerCase();
    final normalizedSubject = (subject ?? '').trim().toLowerCase();

    Iterable<ClassItem> filtered = classes;
    if (normalizedSubject.isNotEmpty) {
      filtered = filtered.where(
        (c) => (c.subject ?? '').trim().toLowerCase() == normalizedSubject,
      );
    }

    if (normalizedView == 'past') {
      filtered = filtered.where((c) => c.isArchived);
    } else if (normalizedView == 'current') {
      filtered = filtered.where((c) => !c.isArchived);
    }

    final list = filtered.toList();
    list.sort((a, b) => b.id.compareTo(a.id));
    return list;
  }

  Future<ClassItem> addClass({
    required String subject,
    required String startTime,
    required String endTime,
    required List<String> days,
    String? professor,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    var nextId = prefs.getInt(_nextIdKey) ?? -1;
    if (nextId >= 0) nextId = -1;

    final item = ClassItem(
      id: nextId,
      name: subject,
      subject: subject,
      startTime: startTime,
      endTime: endTime,
      days: days.join(','),
      professor: (professor?.trim().isEmpty ?? true) ? null : professor?.trim(),
      status: 'active',
    );

    final classes = await loadClasses(view: 'all');
    final updated = [item, ...classes.where((c) => c.id != item.id)];
    await _persist(prefs, updated);

    await prefs.setInt(_nextIdKey, nextId - 1);
    return item;
  }

  Future<ClassItem> updateClass(ClassItem cls, {String? overrideStatus}) async {
    final prefs = await SharedPreferences.getInstance();
    final classes = await loadClasses(view: 'all');

    final updated = classes.map((c) {
      if (c.id != cls.id) return c;
      return ClassItem(
        id: cls.id,
        name: cls.name,
        subject: cls.subject,
        time: cls.time,
        startTime: cls.startTime,
        endTime: cls.endTime,
        startsAt: cls.startsAt,
        days: cls.days,
        professor: cls.professor,
        status: overrideStatus ?? cls.status,
      );
    }).toList();

    await _persist(prefs, updated);
    return ClassItem(
      id: cls.id,
      name: cls.name,
      subject: cls.subject,
      time: cls.time,
      startTime: cls.startTime,
      endTime: cls.endTime,
      startsAt: cls.startsAt,
      days: cls.days,
      professor: cls.professor,
      status: overrideStatus ?? cls.status,
    );
  }

  Future<void> deleteClass(int id) async {
    final prefs = await SharedPreferences.getInstance();
    final classes = await loadClasses(view: 'all');
    final updated = classes.where((c) => c.id != id).toList();
    await _persist(prefs, updated);
  }

  Future<void> _persist(
    SharedPreferences prefs,
    List<ClassItem> classes,
  ) async {
    final encoded = jsonEncode(classes.map((c) => c.toJson()).toList());
    await prefs.setString(_classesKey, encoded);
  }
}
