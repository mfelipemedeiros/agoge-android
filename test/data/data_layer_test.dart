import 'dart:io';

import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/core/text_utils.dart';
import 'package:agoge/data/repositories/exercise_repository.dart';
import 'package:agoge/data/repositories/plan_repository.dart';
import 'package:agoge/data/repositories/profile_repository.dart';
import 'package:agoge/data/seed/seed_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SeedService seed;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    seed = SeedService(db, loader: (path) => File(path).readAsString());
  });
  tearDown(() => db.close());

  test('normalizeText remove acentos e pontuação', () {
    expect(normalizeText('Tríceps na Polia, c/ Corda!'), 'triceps na polia c corda');
  });

  test('seedExercises é idempotente', () async {
    final a = await seed.seedExercises();
    final b = await seed.seedExercises();
    expect(a, b);
    expect((await db.select(db.exercises).get()).length, a.length);
  });

  test('todos os templates importam (exercícios existem no seed)', () async {
    final ids = await seed.seedExercises();
    final plans = PlanRepository(db);
    for (final t in await seed.loadTemplates()) {
      final planId = await seed.importTemplate(t, ids);
      final days = await plans.days(planId);
      expect(days.length, t.days.length);
      for (var i = 0; i < days.length; i++) {
        final ex = await plans.exercisesOfDay(days[i].id);
        expect(ex.length, t.days[i].exercises.length);
      }
    }
  });

  test('setActive mantém apenas um plano ativo; softDelete oculta', () async {
    final ids = await seed.seedExercises();
    final ts = await seed.loadTemplates();
    final p1 = await seed.importTemplate(ts[0], ids);
    final p2 = await seed.importTemplate(ts[1], ids);
    final repo = PlanRepository(db);
    await repo.setActive(p1);
    await repo.setActive(p2);
    final plans = await repo.watchPlans().first;
    expect(plans.where((p) => p.isActive).map((p) => p.id), [p2]);
    await repo.softDelete(p2);
    expect((await repo.watchPlans().first).map((p) => p.id), [p1]);
  });

  test('busca de exercícios ignora acento e filtra por músculo', () async {
    await seed.seedExercises();
    final repo = ExerciseRepository(db);
    final r = await repo.watch(query: 'triceps').first;
    expect(r, isNotEmpty);
    expect(r.every((e) => e.nameNormalized.contains('triceps')), isTrue);
    final peito = await repo.watch(muscleGroup: 'peito').first;
    expect(peito.every((e) => e.muscleGroup == 'peito'), isTrue);
  });

  test('exercício personalizado e perfil (upsert)', () async {
    final custom = await ExerciseRepository(db)
        .addCustom(name: 'Remada Cavalinho', muscleGroup: 'costas');
    expect(custom.isCustom, isTrue);
    expect(custom.nameNormalized, 'remada cavalinho');

    final profiles = ProfileRepository(db);
    await profiles.save(
        goal: 'hipertrofia', level: 'iniciante', daysPerWeek: 3,
        minutesPerSession: 60, equipmentJson: '["barra"]');
    await profiles.save(
        goal: 'forca', level: 'iniciante', daysPerWeek: 4,
        minutesPerSession: 60, equipmentJson: '["barra"]');
    final all = await db.select(db.profiles).get();
    expect(all.length, 1);
    expect(all.single.goal, 'forca');
  });
}
