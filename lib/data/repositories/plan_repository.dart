import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../features/templates/domain/generated_plan.dart';

class PlanRepository {
  PlanRepository(this._db);
  final AppDatabase _db;

  Stream<List<WorkoutPlan>> watchPlans() => (_db.select(_db.workoutPlans)
        ..where((p) => p.deletedAt.isNull())
        ..orderBy([(p) => OrderingTerm.desc(p.updatedAt)]))
      .watch();

  Future<List<PlanDay>> days(String planId) => (_db.select(_db.planDays)
        ..where((d) => d.planId.equals(planId) & d.deletedAt.isNull())
        ..orderBy([(d) => OrderingTerm.asc(d.position)]))
      .get();

  Future<List<PlanExercise>> exercisesOfDay(String dayId) =>
      (_db.select(_db.planExercises)
            ..where((e) => e.dayId.equals(dayId) & e.deletedAt.isNull())
            ..orderBy([(e) => OrderingTerm.asc(e.position)]))
          .get();

  Future<WorkoutPlan?> byId(String planId) => (_db.select(_db.workoutPlans)
        ..where((p) => p.id.equals(planId) & p.deletedAt.isNull()))
      .getSingleOrNull();

  /// Exercícios do dia já com os dados do catálogo, em ordem.
  Future<List<({PlanExercise item, Exercise exercise})>> dayItems(String dayId) async {
    final rows = await (_db.select(_db.planExercises).join([
      innerJoin(_db.exercises, _db.exercises.id.equalsExp(_db.planExercises.exerciseId)),
    ])
          ..where(_db.planExercises.dayId.equals(dayId) &
              _db.planExercises.deletedAt.isNull())
          ..orderBy([OrderingTerm.asc(_db.planExercises.position)]))
        .get();
    return [
      for (final r in rows)
        (item: r.readTable(_db.planExercises), exercise: r.readTable(_db.exercises))
    ];
  }

  /// Define o plano ativo (apenas um por vez).
  Future<void> setActive(String planId) => _db.transaction(() async {
        final now = Value(DateTime.now().toUtc());
        await _db.update(_db.workoutPlans).write(
            WorkoutPlansCompanion(isActive: const Value(false), updatedAt: now));
        await (_db.update(_db.workoutPlans)..where((p) => p.id.equals(planId)))
            .write(WorkoutPlansCompanion(isActive: const Value(true), updatedAt: now));
      });

  Future<void> softDelete(String planId) =>
      (_db.update(_db.workoutPlans)..where((p) => p.id.equals(planId))).write(
        WorkoutPlansCompanion(
          deletedAt: Value(DateTime.now().toUtc()),
          isActive: const Value(false),
        ),
      );

  /// Salva um plano gerado (dias + exercícios) e devolve o id. Se
  /// [activate], torna-o o plano ativo na mesma transação.
  Future<String> createFromGenerated(GeneratedPlan plan,
      {bool activate = true}) {
    return _db.transaction(() async {
      final created = await _db.into(_db.workoutPlans).insertReturning(
            WorkoutPlansCompanion.insert(
              name: plan.name,
              description: Value(plan.description),
              templateKey: const Value('generated'),
            ),
          );
      for (var i = 0; i < plan.days.length; i++) {
        final d = plan.days[i];
        final day = await _db.into(_db.planDays).insertReturning(
              PlanDaysCompanion.insert(planId: created.id, name: d.name, position: i),
            );
        for (var j = 0; j < d.exercises.length; j++) {
          final e = d.exercises[j];
          await _db.into(_db.planExercises).insert(PlanExercisesCompanion.insert(
                dayId: day.id,
                exerciseId: e.exerciseId,
                position: j,
                sets: Value(e.sets),
                repsMin: Value(e.repsMin),
                repsMax: Value(e.repsMax),
                restSeconds: Value(e.restSeconds),
              ));
        }
      }
      if (activate) await setActive(created.id);
      return created.id;
    });
  }

  // --- Edição / builder -------------------------------------------------

  /// Cria um plano vazio com um dia ("Treino A") e devolve o id.
  Future<String> createEmpty(String name, {bool activate = false}) =>
      _db.transaction(() async {
        final plan = await _db.into(_db.workoutPlans).insertReturning(
            WorkoutPlansCompanion.insert(name: name.trim(), templateKey: const Value('custom')));
        await _db.into(_db.planDays).insert(
            PlanDaysCompanion.insert(planId: plan.id, name: 'Treino A', position: 0));
        if (activate) await setActive(plan.id);
        return plan.id;
      });

  /// Copia o plano (dias e exercícios) para um novo, para personalizar.
  Future<String> duplicate(String planId, {String? name}) =>
      _db.transaction(() async {
        final src = await byId(planId);
        if (src == null) throw StateError('Plano não encontrado');
        final copy = await _db.into(_db.workoutPlans).insertReturning(
              WorkoutPlansCompanion.insert(
                name: name ?? '${src.name} (cópia)',
                description: Value(src.description),
                templateKey: const Value('custom'),
              ),
            );
        for (final d in await days(planId)) {
          final nd = await _db.into(_db.planDays).insertReturning(PlanDaysCompanion.insert(
              planId: copy.id, name: d.name, position: d.position, weekday: Value(d.weekday)));
          for (final e in await exercisesOfDay(d.id)) {
            await _db.into(_db.planExercises).insert(PlanExercisesCompanion.insert(
                  dayId: nd.id,
                  exerciseId: e.exerciseId,
                  position: e.position,
                  sets: Value(e.sets),
                  repsMin: Value(e.repsMin),
                  repsMax: Value(e.repsMax),
                  targetWeightKg: Value(e.targetWeightKg),
                  restSeconds: Value(e.restSeconds),
                  notes: Value(e.notes),
                ));
          }
        }
        return copy.id;
      });

  Future<void> _touchPlan(String planId) =>
      (_db.update(_db.workoutPlans)..where((p) => p.id.equals(planId)))
          .write(WorkoutPlansCompanion(updatedAt: Value(DateTime.now().toUtc())));

  Future<String> _planOfDay(String dayId) async => (await (_db.select(_db.planDays)
            ..where((d) => d.id.equals(dayId)))
          .getSingle())
      .planId;

  Future<void> rename(String planId, String name) async {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError('Nome vazio');
    await (_db.update(_db.workoutPlans)..where((p) => p.id.equals(planId))).write(
        WorkoutPlansCompanion(name: Value(n), updatedAt: Value(DateTime.now().toUtc())));
  }

  Future<String> addDay(String planId, String name) async {
    final existing = await days(planId);
    final day = await _db.into(_db.planDays).insertReturning(PlanDaysCompanion.insert(
        planId: planId, name: name.trim(), position: existing.length));
    await _touchPlan(planId);
    return day.id;
  }

  Future<void> renameDay(String dayId, String name) async {
    final n = name.trim();
    if (n.isEmpty) throw ArgumentError('Nome vazio');
    await (_db.update(_db.planDays)..where((d) => d.id.equals(dayId))).write(
        PlanDaysCompanion(name: Value(n), updatedAt: Value(DateTime.now().toUtc())));
    await _touchPlan(await _planOfDay(dayId));
  }

  /// Remove o dia e seus exercícios (soft delete; sessões antigas continuam
  /// apontando para o dia) e recompacta as posições.
  Future<void> removeDay(String dayId) => _db.transaction(() async {
        final planId = await _planOfDay(dayId);
        final now = Value(DateTime.now().toUtc());
        await (_db.update(_db.planExercises)..where((e) => e.dayId.equals(dayId)))
            .write(PlanExercisesCompanion(deletedAt: now, updatedAt: now));
        await (_db.update(_db.planDays)..where((d) => d.id.equals(dayId)))
            .write(PlanDaysCompanion(deletedAt: now, updatedAt: now));
        var i = 0;
        for (final d in await days(planId)) {
          await (_db.update(_db.planDays)..where((x) => x.id.equals(d.id)))
              .write(PlanDaysCompanion(position: Value(i++), updatedAt: now));
        }
        await _touchPlan(planId);
      });

  /// Acrescenta um exercício ao fim do dia.
  Future<String> addExercise(
    String dayId,
    String exerciseId, {
    int sets = 3,
    int repsMin = 8,
    int repsMax = 12,
    int restSeconds = 90,
  }) async {
    final existing = await exercisesOfDay(dayId);
    final row = await _db.into(_db.planExercises).insertReturning(
          PlanExercisesCompanion.insert(
            dayId: dayId,
            exerciseId: exerciseId,
            position: existing.length,
            sets: Value(sets),
            repsMin: Value(repsMin),
            repsMax: Value(repsMax),
            restSeconds: Value(restSeconds),
          ),
        );
    await _touchPlan(await _planOfDay(dayId));
    return row.id;
  }

  Future<void> updateExercise(
    String id, {
    required int sets,
    required int repsMin,
    required int repsMax,
    required int restSeconds,
    double? targetWeightKg,
    String notes = '',
  }) async {
    if (sets < 1 || repsMin < 1 || repsMax < repsMin || restSeconds < 0) {
      throw ArgumentError('Valores inválidos');
    }
    final row = await (_db.select(_db.planExercises)..where((e) => e.id.equals(id))).getSingle();
    await (_db.update(_db.planExercises)..where((e) => e.id.equals(id))).write(
        PlanExercisesCompanion(
      sets: Value(sets),
      repsMin: Value(repsMin),
      repsMax: Value(repsMax),
      restSeconds: Value(restSeconds),
      targetWeightKg: Value(targetWeightKg),
      notes: Value(notes),
      updatedAt: Value(DateTime.now().toUtc()),
    ));
    await _touchPlan(await _planOfDay(row.dayId));
  }

  Future<void> removeExercise(String id) => _db.transaction(() async {
        final row =
            await (_db.select(_db.planExercises)..where((e) => e.id.equals(id))).getSingle();
        final now = Value(DateTime.now().toUtc());
        await (_db.update(_db.planExercises)..where((e) => e.id.equals(id)))
            .write(PlanExercisesCompanion(deletedAt: now, updatedAt: now));
        var i = 0;
        for (final e in await exercisesOfDay(row.dayId)) {
          await (_db.update(_db.planExercises)..where((x) => x.id.equals(e.id)))
              .write(PlanExercisesCompanion(position: Value(i++), updatedAt: now));
        }
        await _touchPlan(await _planOfDay(row.dayId));
      });

  /// Move o exercício [delta] posições (-1 sobe, +1 desce) dentro do dia.
  Future<void> moveExercise(String id, int delta) => _db.transaction(() async {
        final row =
            await (_db.select(_db.planExercises)..where((e) => e.id.equals(id))).getSingle();
        final list = await exercisesOfDay(row.dayId);
        final from = list.indexWhere((e) => e.id == id);
        final to = from + delta;
        if (from < 0 || to < 0 || to >= list.length) return;
        final moved = list.removeAt(from);
        list.insert(to, moved);
        final now = Value(DateTime.now().toUtc());
        for (var i = 0; i < list.length; i++) {
          await (_db.update(_db.planExercises)..where((x) => x.id.equals(list[i].id)))
              .write(PlanExercisesCompanion(position: Value(i), updatedAt: now));
        }
        await _touchPlan(await _planOfDay(row.dayId));
      });
}
