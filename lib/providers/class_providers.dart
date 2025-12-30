import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/class_item.dart';
import '../repositories/intelliplan_repository.dart';
import 'task_providers.dart' show repoProvider;

enum ClassFilter { current, past, all }

final classesNotifierProvider =
    StateNotifierProvider<ClassesNotifier, List<ClassItem>>((ref) {
      return ClassesNotifier(ref: ref, repo: ref.watch(repoProvider));
    });

final classFilterStateProvider = StateProvider<ClassFilter>((ref) {
  return ClassFilter.current;
});

final filteredClassesProvider = Provider<List<ClassItem>>((ref) {
  final classes = ref.watch(classesNotifierProvider);
  final filter = ref.watch(classFilterStateProvider);

  bool isPast(ClassItem c) => c.isArchived;

  Iterable<ClassItem> out = classes;

  out = switch (filter) {
    ClassFilter.past => out.where(isPast),
    ClassFilter.current => out.where((c) => !isPast(c)),
    ClassFilter.all => out,
  };

  final list = out.toList(growable: false);
  list.sort((a, b) => b.id.compareTo(a.id));

  return list;
});

class _PendingDeleteClass {
  const _PendingDeleteClass({required this.cls, required this.originalIndex});

  final ClassItem cls;
  final int originalIndex;
}

class ClassesNotifier extends StateNotifier<List<ClassItem>> {
  ClassesNotifier({required this.ref, required this.repo}) : super(const []) {
    unawaited(refresh());
  }

  final Ref ref;
  final IntelliPlanRepository repo;

  final Map<int, Timer> _pendingDeleteTimers = <int, Timer>{};
  final Map<int, _PendingDeleteClass> _pendingDeletes =
      <int, _PendingDeleteClass>{};

  Future<bool> refresh() async {
    try {
      final remote = await repo.getClasses(view: 'all');
      state = remote;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<ClassItem> addClass({
    required String subject,
    required String startTime,
    required String endTime,
    required List<String> days,
    String? professor,
  }) async {
    final canonical = subject.trim();

    final provisionalId = -DateTime.now().microsecondsSinceEpoch;
    final provisional = ClassItem(
      id: provisionalId,
      name: canonical,
      subject: canonical,
      startTime: startTime,
      endTime: endTime,
      days: days.join(','),
      professor: (professor ?? '').trim().isEmpty ? null : professor?.trim(),
      status: 'active',
    );

    state = [provisional, ...state];

    try {
      final created = await repo.createClass(
        subject: canonical,
        startTime: startTime,
        endTime: endTime,
        days: days,
        professor: professor,
      );

      state = [
        for (final c in state)
          if (c.id == provisionalId) created else c,
      ];

      return created;
    } catch (e) {
      state = [
        for (final c in state)
          if (c.id != provisionalId) c,
      ];
      rethrow;
    }
  }

  Future<bool> toggleArchive(ClassItem cls) async {
    final nextStatus = cls.isArchived ? 'active' : 'archived';

    final idx = state.indexWhere((c) => c.id == cls.id);
    if (idx < 0) return false;

    final optimistic = ClassItem(
      id: cls.id,
      name: cls.name,
      subject: cls.subject,
      time: cls.time,
      startTime: cls.startTime,
      endTime: cls.endTime,
      startsAt: cls.startsAt,
      days: cls.days,
      professor: cls.professor,
      status: nextStatus,
    );

    final old = cls;
    state = [...state]..[idx] = optimistic;

    try {
      final saved = await repo.updateClass(cls, overrideStatus: nextStatus);
      final savedIdx = state.indexWhere((c) => c.id == saved.id);
      if (savedIdx >= 0) {
        state = [...state]..[savedIdx] = saved;
      }
      return true;
    } catch (_) {
      final revertIdx = state.indexWhere((c) => c.id == old.id);
      if (revertIdx >= 0) {
        state = [...state]..[revertIdx] = old;
      }
      return false;
    }
  }

  void deleteOptimistic(
    int id, {
    Duration undoWindow = const Duration(seconds: 4),
  }) {
    final idx = state.indexWhere((c) => c.id == id);
    if (idx < 0) return;

    final cls = state[idx];

    _pendingDeleteTimers[id]?.cancel();
    _pendingDeleteTimers.remove(id);
    _pendingDeletes.remove(id);

    state = [
      for (final c in state)
        if (c.id != id) c,
    ];

    _pendingDeletes[id] = _PendingDeleteClass(cls: cls, originalIndex: idx);

    final timer = Timer(undoWindow, () async {
      final pending = _pendingDeletes.remove(id);
      _pendingDeleteTimers.remove(id);
      if (pending == null) return;

      try {
        await repo.deleteClass(id);
      } catch (_) {
        final list = [...state];
        final insertAt = pending.originalIndex.clamp(0, list.length);
        list.insert(insertAt, pending.cls);
        state = list;
      }
    });

    _pendingDeleteTimers[id] = timer;
  }

  void undoDelete(int id) {
    final timer = _pendingDeleteTimers.remove(id);
    timer?.cancel();

    final pending = _pendingDeletes.remove(id);
    if (pending == null) return;

    final list = [...state];
    final insertAt = pending.originalIndex.clamp(0, list.length);
    list.insert(insertAt, pending.cls);
    state = list;
  }
}
