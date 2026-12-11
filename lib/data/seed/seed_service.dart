import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart' show rootBundle;

import '../../core/db/app_database.dart';
import '../../core/text_utils.dart';
import '../repositories/exercise_repository.dart';

/// Modelo de um template de treino pronto (assets/seed/templates.json).
class WorkoutTemplate {
  WorkoutTemplate.fromJson(Map<String, dynamic> j)
      : key = j['key'] as String,
        name = j['name'] as String,
        description = j['description'] as String,
        level = j['level'] as String,
        daysPerWeek = j['daysPerWeek'] as int,
        days = [
          for (final d in j['days'] as List)
            (
              name: d['name'] as String,
              exercises: [
                for (final e in d['exercises'] as List)
                  (
                    key: e['key'] as String,
                    sets: e['sets'] as int,
                    repsMin: e['repsMin'] as int,
                    repsMax: e['repsMax'] as int,
                    rest: e['rest'] as int,
                  )
              ],
            )
        ];

  final String key, name, description, level;
  final int daysPerWeek;
  final List<
      ({
        String name,
        List<({String key, int sets, int repsMin, int repsMax, int rest})>
            exercises
      })> days;
}

/// Carrega exercícios base e importa templates como planos do usuário.
class SeedService {
  SeedService(this._db, {Future<String> Function(String path)? loader})
      : _load = loader ?? rootBundle.loadString;

  final AppDatabase _db;
  final Future<String> Function(String path) _load;

  static const exercisesAsset = 'assets/seed/exercises.json';
  static const templatesAsset = 'assets/seed/templates.json';

  /// Insere os exercícios base que ainda não existem (por nome normalizado).
  /// Retorna mapa key-do-seed -> id do exercício.
  Future<Map<String, String>> seedExercises() async {
    final list = jsonDecode(await _load(exercisesAsset)) as List;
    final repo = ExerciseRepository(_db);
    final ids = <String, String>{};
    await _db.transaction(() async {
      for (final raw in list) {
        final name = raw['name'] as String;
        final existing = await repo.byNormalizedName(name);
        if (existing != null) {
          ids[raw['key'] as String] = existing.id;
          continue;
        }
        final created = await _db.into(_db.exercises).insertReturning(
              ExercisesCompanion.insert(
                name: name,
                nameEn: Value(raw['nameEn'] as String?),
                nameNormalized: normalizeText(name),
                muscleGroup: raw['muscle'] as String,
                equipment: Value(raw['equipment'] as String),
              ),
            );
        ids[raw['key'] as String] = created.id;
      }
    });
    return ids;
  }

  /// Nomes normalizados dos exercícios curados do seed (prioridade no gerador).
  Future<Set<String>> curatedNames() async {
    final list = jsonDecode(await _load(exercisesAsset)) as List;
    return {for (final raw in list) normalizeText(raw['name'] as String)};
  }

  Future<List<WorkoutTemplate>> loadTemplates() async {
    final list = jsonDecode(await _load(templatesAsset)) as List;
    return [for (final j in list) WorkoutTemplate.fromJson(j as Map<String, dynamic>)];
  }

  /// Cria um plano (dias + exercícios) a partir do template. Retorna o id.
  Future<String> importTemplate(
    WorkoutTemplate t,
    Map<String, String> exerciseIds,
  ) {
    return _db.transaction(() async {
      final plan = await _db.into(_db.workoutPlans).insertReturning(
            WorkoutPlansCompanion.insert(
              name: t.name,
              description: Value(t.description),
              templateKey: Value(t.key),
            ),
          );
      for (var i = 0; i < t.days.length; i++) {
        final d = t.days[i];
        final day = await _db.into(_db.planDays).insertReturning(
              PlanDaysCompanion.insert(planId: plan.id, name: d.name, position: i),
            );
        for (var j = 0; j < d.exercises.length; j++) {
          final e = d.exercises[j];
          final exId = exerciseIds[e.key];
          if (exId == null) {
            throw StateError('Exercício "${e.key}" do template ${t.key} não existe no seed');
          }
          await _db.into(_db.planExercises).insert(PlanExercisesCompanion.insert(
                dayId: day.id,
                exerciseId: exId,
                position: j,
                sets: Value(e.sets),
                repsMin: Value(e.repsMin),
                repsMax: Value(e.repsMax),
                restSeconds: Value(e.rest),
              ));
        }
      }
      return plan.id;
    });
  }
}
