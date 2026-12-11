import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../features/gamification/domain/gamification.dart';
import '../../features/routine/domain/day_plan.dart';
import '../../features/routine/domain/routine_templates.dart';
import 'activity_repository.dart';

/// Áreas, tarefas, hábitos, blocos do dia e captura rápida. Toda escrita atualiza
/// `updatedAt`; remoções são soft delete (ADR-003/012).
class RoutineRepository {
  RoutineRepository(this._db, this._activity, {DateTime Function()? clock})
      : _now = clock ?? DateTime.now;
  final AppDatabase _db;
  final ActivityRepository _activity;
  final DateTime Function() _now;

  DateTime _utc() => _now().toUtc();

  // ----- Áreas -----------------------------------------------------------

  Stream<List<Area>> watchAreas() => (_db.select(_db.areas)
        ..where((a) => a.deletedAt.isNull())
        ..orderBy([(a) => OrderingTerm.asc(a.position)]))
      .watch();

  Future<void> setAreaEnabled(String key, bool enabled) =>
      (_db.update(_db.areas)..where((a) => a.key.equals(key))).write(
          AreasCompanion(enabled: Value(enabled), updatedAt: Value(_utc())));

  /// Ativa só as áreas em [keys] (as demais ficam desligadas).
  Future<void> setEnabledAreas(Set<String> keys) => _db.transaction(() async {
        for (final a in defaultAreas) {
          await setAreaEnabled(a.key, keys.contains(a.key));
        }
      });

  // ----- Tarefas ---------------------------------------------------------

  Stream<List<Task>> watchTasks() => (_db.select(_db.tasks)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([
          (t) => OrderingTerm.asc(t.completedAt.isNotNull()),
          (t) => OrderingTerm.desc(t.priority),
          (t) => OrderingTerm.asc(t.dueDate),
          (t) => OrderingTerm.asc(t.updatedAt),
        ]))
      .watch();

  Future<String> addTask({
    required String areaKey,
    required String title,
    DateTime? dueDate,
    int priority = 0,
    String notes = '',
    String? projectId,
  }) async {
    final t = await _db.into(_db.tasks).insertReturning(TasksCompanion.insert(
          areaId: areaIdFor(areaKey),
          projectId: Value(projectId),
          title: title.trim(),
          notes: Value(notes),
          dueDate: Value(dueDate == null ? null : dayOf(dueDate)),
          priority: Value(priority),
        ));
    return t.id;
  }

  /// Marca/desmarca. Concluir rende XP uma única vez por tarefa.
  Future<ActivityResult?> setTaskDone(String taskId, bool done) => _db.transaction(() async {
        final t = await (_db.select(_db.tasks)..where((x) => x.id.equals(taskId))).getSingle();
        final now = _utc();
        await (_db.update(_db.tasks)..where((x) => x.id.equals(taskId))).write(
            TasksCompanion(completedAt: Value(done ? now : null), updatedAt: Value(now)));
        if (!done) return null;
        final area = await (_db.select(_db.areas)..where((a) => a.id.equals(t.areaId))).getSingle();
        return _activity.record(
          areaKey: area.key,
          kind: 'task',
          xp: xpForTask(priority: t.priority),
          refId: t.id,
          at: now,
        );
      });

  Future<void> deleteTask(String taskId) => (_db.update(_db.tasks)
        ..where((t) => t.id.equals(taskId)))
      .write(TasksCompanion(deletedAt: Value(_utc()), updatedAt: Value(_utc())));

  // ----- Hábitos ---------------------------------------------------------

  Stream<List<Habit>> watchHabits() => (_db.select(_db.habits)
        ..where((h) => h.deletedAt.isNull() & h.active.equals(true))
        ..orderBy([(h) => OrderingTerm.asc(h.updatedAt)]))
      .watch();

  Future<String> addHabit({
    required String areaKey,
    required String title,
    int targetPerWeek = 7,
    int xp = 10,
    String? templateKey,
  }) async {
    final h = await _db.into(_db.habits).insertReturning(HabitsCompanion.insert(
          areaId: areaIdFor(areaKey),
          title: title.trim(),
          templateKey: Value(templateKey),
          targetPerWeek: Value(targetPerWeek),
          xp: Value(xp),
        ));
    return h.id;
  }

  /// Cria os hábitos dos modelos [keys] que ainda não existem.
  Future<void> addHabitTemplates(Iterable<String> keys) => _db.transaction(() async {
        final existing = (await (_db.select(_db.habits)..where((h) => h.deletedAt.isNull())).get())
            .map((h) => h.templateKey)
            .toSet();
        for (final t in habitTemplates.where((t) => keys.contains(t.key))) {
          if (existing.contains(t.key)) continue;
          await addHabit(
              areaKey: t.areaKey,
              title: t.title,
              targetPerWeek: t.targetPerWeek,
              xp: t.xp,
              templateKey: t.key);
        }
      });

  Future<void> deleteHabit(String habitId) => (_db.update(_db.habits)
        ..where((h) => h.id.equals(habitId)))
      .write(HabitsCompanion(deletedAt: Value(_utc()), updatedAt: Value(_utc())));

  /// Marcações a partir de [since] (inclusive).
  Stream<List<HabitLog>> watchLogs({required DateTime since}) =>
      (_db.select(_db.habitLogs)
            ..where((l) => l.deletedAt.isNull() & l.day.isBiggerOrEqualValue(dayOf(since))))
          .watch();

  /// Liga/desliga o hábito no [day]. Marcar rende XP uma vez por hábito/dia
  /// (desmarcar e marcar de novo não rende de novo).
  Future<ActivityResult?> toggleHabit(String habitId, DateTime day) => _db.transaction(() async {
        final d = dayOf(day);
        final now = _utc();
        final existing = await (_db.select(_db.habitLogs)
              ..where((l) => l.habitId.equals(habitId) & l.day.equals(d)))
            .getSingleOrNull();
        if (existing != null && existing.deletedAt == null) {
          await (_db.update(_db.habitLogs)..where((l) => l.id.equals(existing.id)))
              .write(HabitLogsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
          return null;
        }
        if (existing != null) {
          await (_db.update(_db.habitLogs)..where((l) => l.id.equals(existing.id)))
              .write(HabitLogsCompanion(deletedAt: const Value(null), updatedAt: Value(now)));
        } else {
          await _db
              .into(_db.habitLogs)
              .insert(HabitLogsCompanion.insert(habitId: habitId, day: d));
        }
        final habit = await (_db.select(_db.habits)..where((h) => h.id.equals(habitId))).getSingle();
        final area = await (_db.select(_db.areas)..where((a) => a.id.equals(habit.areaId))).getSingle();
        return _activity.record(
          areaKey: area.key,
          kind: 'habit',
          xp: xpForHabit(habit.xp),
          refId: '$habitId:${d.year}${d.month}${d.day}',
          at: now,
        );
      });

  // ----- Blocos do dia ---------------------------------------------------

  Stream<List<DayBlock>> watchBlocks() => (_db.select(_db.dayBlocks)
        ..where((b) => b.deletedAt.isNull())
        ..orderBy([(b) => OrderingTerm.asc(b.startMinute)]))
      .watch();

  Future<String> addBlock({
    required String areaKey,
    required String title,
    required int startMinute,
    required int endMinute,
    int? weekday,
    String kind = 'foco',
    String? action,
    String? weekdays,
    String? lock,
  }) async {
    final b = await _db.into(_db.dayBlocks).insertReturning(DayBlocksCompanion.insert(
          areaId: areaIdFor(areaKey),
          title: title.trim(),
          startMinute: startMinute,
          endMinute: endMinute,
          weekday: Value(weekday),
          kind: Value(kind),
          action: Value(action),
          weekdays: Value(weekdays == null || weekdays.isEmpty ? null : weekdays),
          lock: Value(lock),
        ));
    return b.id;
  }

  /// Edita um bloco (horário, dias, área, tipo e bloqueio).
  Future<void> updateBlock(
    String blockId, {
    required String areaKey,
    required String title,
    required int startMinute,
    required int endMinute,
    required String? weekdays,
    required String kind,
    required String? lock,
  }) =>
      (_db.update(_db.dayBlocks)..where((b) => b.id.equals(blockId))).write(DayBlocksCompanion(
        areaId: Value(areaIdFor(areaKey)),
        title: Value(title.trim()),
        startMinute: Value(startMinute),
        endMinute: Value(endMinute),
        weekday: const Value(null),
        weekdays: Value(weekdays == null || weekdays.isEmpty ? null : weekdays),
        kind: Value(kind),
        lock: Value(lock),
        updatedAt: Value(_utc()),
      ));

  Future<void> deleteBlock(String blockId) => (_db.update(_db.dayBlocks)
        ..where((b) => b.id.equals(blockId)))
      .write(DayBlocksCompanion(deletedAt: Value(_utc()), updatedAt: Value(_utc())));

  /// Aplica a rotina modelo dos dias úteis, sem duplicar blocos já existentes.
  Future<void> applyDiaUtilTemplate() => _db.transaction(() async {
        final existing = await (_db.select(_db.dayBlocks)..where((b) => b.deletedAt.isNull())).get();
        bool has(BlockTemplate t) => existing.any((b) =>
            b.areaId == areaIdFor(t.areaKey) &&
            b.title == t.title &&
            b.startMinute == t.start &&
            b.endMinute == t.end);
        for (final t in diaUtilTemplate.where((t) => !has(t))) {
          await addBlock(
              areaKey: t.areaKey,
              title: t.title,
              startMinute: t.start,
              endMinute: t.end,
              kind: t.kind,
              action: t.action);
        }
      });

  // ----- Captura rápida --------------------------------------------------

  Stream<List<InboxItem>> watchInbox() => (_db.select(_db.inboxItems)
        ..where((i) => i.deletedAt.isNull() & i.processedAt.isNull())
        ..orderBy([(i) => OrderingTerm.desc(i.updatedAt)]))
      .watch();

  Future<void> addInbox(String content) async {
    final c = content.trim();
    if (c.isEmpty) return;
    await _db.into(_db.inboxItems).insert(InboxItemsCompanion.insert(content: c));
  }

  /// Converte o item da caixa de entrada em tarefa da área escolhida.
  Future<String> inboxToTask(String inboxId, String areaKey) => _db.transaction(() async {
        final item = await (_db.select(_db.inboxItems)..where((i) => i.id.equals(inboxId))).getSingle();
        final taskId = await addTask(areaKey: areaKey, title: item.content);
        await (_db.update(_db.inboxItems)..where((i) => i.id.equals(inboxId))).write(
            InboxItemsCompanion(processedAt: Value(_utc()), updatedAt: Value(_utc())));
        return taskId;
      });

  Future<void> deleteInbox(String inboxId) => (_db.update(_db.inboxItems)
        ..where((i) => i.id.equals(inboxId)))
      .write(InboxItemsCompanion(deletedAt: Value(_utc()), updatedAt: Value(_utc())));
}
