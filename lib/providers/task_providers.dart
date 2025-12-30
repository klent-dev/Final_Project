import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/task.dart';
import '../repositories/intelliplan_repository.dart';

enum TaskFilter { all, current, completed, overdue }

final repoProvider = Provider<IntelliPlanRepository>((ref) {
  throw StateError('repoProvider must be overridden');
});

final tasksNotifierProvider = StateNotifierProvider<TasksNotifier, List<Task>>((
  ref,
) {
  return TasksNotifier(ref: ref, repo: ref.watch(repoProvider));
});

final taskFilterStateProvider = StateProvider<TaskFilter>((ref) {
  return TaskFilter.current;
});

final filteredTasksProvider = Provider<List<Task>>((ref) {
  final tasks = ref.watch(tasksNotifierProvider);
  final filter = ref.watch(taskFilterStateProvider);

  final todayIso = _isoDate(DateTime.now());

  bool isDone(Task t) => t.isDone;
  bool isOverdue(Task t) {
    final due = (t.dueDate ?? '').trim();
    if (due.isEmpty) return false;
    return !isDone(t) && due.compareTo(todayIso) < 0;
  }

  bool isPending(Task t) {
    if (isDone(t)) return false;
    final due = (t.dueDate ?? '').trim();
    return due.isEmpty || due.compareTo(todayIso) >= 0;
  }

  Iterable<Task> out = tasks;

  out = switch (filter) {
    TaskFilter.completed => out.where(isDone),
    TaskFilter.overdue => out.where(isOverdue),
    TaskFilter.current => out.where(isPending),
    TaskFilter.all => out,
  };

  final list = out.toList(growable: false);

  int dueCompare(Task a, Task b) {
    final ad = (a.dueDate ?? '').trim();
    final bd = (b.dueDate ?? '').trim();
    if (ad.isEmpty && bd.isNotEmpty) return 1;
    if (ad.isNotEmpty && bd.isEmpty) return -1;
    if (ad != bd) return ad.compareTo(bd);
    return b.id.compareTo(a.id);
  }

  list.sort(dueCompare);

  return list;
});

class TasksNotifier extends StateNotifier<List<Task>> {
  TasksNotifier({required this.ref, required this.repo}) : super(const []) {
    unawaited(refresh());
  }

  final Ref ref;
  final IntelliPlanRepository repo;

  final Map<int, Timer> _pendingDeleteTimers = <int, Timer>{};
  final Map<int, _PendingDelete> _pendingDeletes = <int, _PendingDelete>{};

  Future<bool> refresh() async {
    try {
      final remote = await repo.getTasks();
      state = remote;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<Task> addTask({
    required String title,
    String? subject,
    String? dueDate,
    String? dueTime,
    String? details,
  }) async {
    final normalizedSubject = (subject ?? '').trim();

    final provisionalId = -DateTime.now().microsecondsSinceEpoch;
    final provisional = Task(
      id: provisionalId,
      title: title.trim(),
      status: 'open',
      subject: normalizedSubject.isEmpty ? null : normalizedSubject,
      dueDate: (dueDate ?? '').trim().isEmpty ? null : dueDate?.trim(),
      dueTime: (dueTime ?? '').trim().isEmpty ? null : dueTime?.trim(),
      details: (details ?? '').trim().isEmpty ? null : details?.trim(),
    );
    state = [provisional, ...state];

    try {
      final created = await repo.createTask(
        title: provisional.title,
        subject: provisional.subject,
        dueDate: provisional.dueDate,
        dueTime: provisional.dueTime,
        details: provisional.details,
      );

      state = [
        for (final t in state)
          if (t.id == provisionalId) created else t,
      ];
      return created;
    } catch (e) {
      state = [
        for (final t in state)
          if (t.id != provisionalId) t,
      ];
      rethrow;
    }
  }

  Future<void> toggleDone(Task task) async {
    final nextStatus = task.isDone ? 'open' : 'done';

    final idx = state.indexWhere((t) => t.id == task.id);
    if (idx < 0) return;

    final optimistic = Task(
      id: task.id,
      title: task.title,
      status: nextStatus,
      details: task.details,
      subject: task.subject,
      dueDate: task.dueDate,
      dueTime: task.dueTime,
    );

    final old = task;
    state = [...state]..[idx] = optimistic;

    try {
      final saved = await repo.updateTask(task, overrideStatus: nextStatus);
      final savedIdx = state.indexWhere((t) => t.id == saved.id);
      if (savedIdx >= 0) {
        state = [...state]..[savedIdx] = saved;
      }
    } catch (_) {
      final revertIdx = state.indexWhere((t) => t.id == old.id);
      if (revertIdx >= 0) {
        state = [...state]..[revertIdx] = old;
      }
    }
  }

  void deleteOptimistic(
    int id, {
    Duration undoWindow = const Duration(seconds: 4),
  }) {
    final idx = state.indexWhere((t) => t.id == id);
    if (idx < 0) return;

    _pendingDeleteTimers[id]?.cancel();
    _pendingDeleteTimers.remove(id);
    _pendingDeletes.remove(id);

    final task = state[idx];
    state = [
      for (final t in state)
        if (t.id != id) t,
    ];

    _pendingDeletes[id] = _PendingDelete(task: task, originalIndex: idx);
    _pendingDeleteTimers[id] = Timer(undoWindow, () async {
      final pending = _pendingDeletes.remove(id);
      _pendingDeleteTimers.remove(id);
      if (pending == null) return;

      try {
        await repo.deleteTask(id);
      } catch (_) {
        final list = [...state];
        final insertAt = pending.originalIndex.clamp(0, list.length);
        list.insert(insertAt, pending.task);
        state = list;
      }
    });
  }

  void undoDelete(int id) {
    final t = _pendingDeleteTimers.remove(id);
    t?.cancel();

    final pending = _pendingDeletes.remove(id);
    if (pending == null) return;

    final list = [...state];
    final insertAt = pending.originalIndex.clamp(0, list.length);
    list.insert(insertAt, pending.task);
    state = list;
  }
}

class _PendingDelete {
  const _PendingDelete({required this.task, required this.originalIndex});

  final Task task;
  final int originalIndex;
}

String _isoDate(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}
