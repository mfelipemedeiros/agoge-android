import 'dart:io';

import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/repositories/plan_repository.dart';
import 'package:agoge/data/repositories/settings_repository.dart';
import 'package:agoge/data/seed/seed_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SeedService seed;
  late PlanRepository plans;
  late Map<String, String> ids;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    seed = SeedService(db, loader: (path) => File(path).readAsString());
    plans = PlanRepository(db);
    ids = await seed.seedExercises();
  });
  tearDown(() => db.close());

  Future<List<String>> names(String dayId) async =>
      [for (final i in await plans.dayItems(dayId)) i.exercise.name];

  test('createEmpty cria plano com um dia; add/move/remove mantêm posições contíguas', () async {
    final planId = await plans.createEmpty('Meu treino');
    final day = (await plans.days(planId)).single;
    final keys = ids.keys.take(3).toList();
    final a = await plans.addExercise(day.id, ids[keys[0]]!);
    final b = await plans.addExercise(day.id, ids[keys[1]]!);
    final c = await plans.addExercise(day.id, ids[keys[2]]!);
    final original = await names(day.id);
    expect(original.length, 3);

    await plans.moveExercise(c, -1); // c sobe
    expect(await names(day.id), [original[0], original[2], original[1]]);
    await plans.moveExercise(a, -1); // já é o primeiro: nada muda
    expect((await names(day.id)).first, original[0]);
    await plans.moveExercise(b, 1); // b já é o último
    expect(await names(day.id), [original[0], original[2], original[1]]);

    await plans.removeExercise(a);
    final left = await plans.exercisesOfDay(day.id);
    expect(left.map((e) => e.position), [0, 1]);
    // Soft delete: a linha continua no banco.
    final row = await (db.select(db.planExercises)..where((e) => e.id.equals(a))).getSingle();
    expect(row.deletedAt, isNotNull);
  });

  test('updateExercise valida e grava carga/notas; atualiza updatedAt do plano', () async {
    final planId = await plans.createEmpty('X');
    final day = (await plans.days(planId)).single;
    final id = await plans.addExercise(day.id, ids.values.first);
    final before = (await plans.byId(planId))!.updatedAt;
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    await plans.updateExercise(id,
        sets: 5, repsMin: 5, repsMax: 5, restSeconds: 180, targetWeightKg: 80, notes: 'pausa');
    final e = (await plans.exercisesOfDay(day.id)).single;
    expect((e.sets, e.repsMin, e.restSeconds, e.targetWeightKg, e.notes), (5, 5, 180, 80.0, 'pausa'));
    expect((await plans.byId(planId))!.updatedAt.isAfter(before), isTrue);

    expect(
        () => plans.updateExercise(id, sets: 0, repsMin: 5, repsMax: 5, restSeconds: 60),
        throwsArgumentError);
    expect(
        () => plans.updateExercise(id, sets: 3, repsMin: 10, repsMax: 5, restSeconds: 60),
        throwsArgumentError);
  });

  test('dias: adicionar, renomear, remover (soft) e recompactar; nome vazio é recusado', () async {
    final planId = await plans.createEmpty('X');
    final d1 = (await plans.days(planId)).single;
    final d2 = await plans.addDay(planId, 'Treino B');
    final d3 = await plans.addDay(planId, 'Treino C');
    await plans.addExercise(d2, ids.values.first);

    await plans.renameDay(d3, 'Pernas');
    expect(() => plans.renameDay(d3, '  '), throwsArgumentError);
    await plans.removeDay(d2);

    final days = await plans.days(planId);
    expect(days.map((d) => d.name), [d1.name, 'Pernas']);
    expect(days.map((d) => d.position), [0, 1]);
    expect(await plans.exercisesOfDay(d2), isEmpty);
  });

  test('duplicate copia dias e exercícios sem alterar o original e sem ativar', () async {
    final tpl = (await seed.loadTemplates()).first;
    final src = await seed.importTemplate(tpl, ids);
    await plans.setActive(src);
    final copy = await plans.duplicate(src);

    expect(copy, isNot(src));
    expect((await plans.byId(copy))!.isActive, isFalse);
    expect((await plans.byId(src))!.isActive, isTrue);
    final sd = await plans.days(src);
    final cd = await plans.days(copy);
    expect(cd.map((d) => d.name), sd.map((d) => d.name));
    for (var i = 0; i < sd.length; i++) {
      expect(await names(cd[i].id), await names(sd[i].id));
    }
    // Editar a cópia não afeta o original.
    await plans.removeExercise((await plans.exercisesOfDay(cd.first.id)).first.id);
    expect((await plans.exercisesOfDay(sd.first.id)).length, tpl.days.first.exercises.length);
  });

  test('SettingsRepository: get/set com upsert', () async {
    final s = SettingsRepository(db);
    expect(await s.get('k'), isNull);
    await s.set('k', '1');
    await s.set('k', '2');
    expect(await s.get('k'), '2');
    expect((await db.select(db.appSettings).get()).length, 1);
  });
}
