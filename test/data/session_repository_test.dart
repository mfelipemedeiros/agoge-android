import 'dart:io';

import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/repositories/plan_repository.dart';
import 'package:agoge/data/repositories/session_repository.dart';
import 'package:agoge/data/seed/seed_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late SessionRepository repo;
  late DateTime now;
  late String planId, dayId, exA, exB;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime(2026, 11, 9, 18); // segunda
    repo = SessionRepository(db, clock: () => now);
    final seed = SeedService(db, loader: (p) => File(p).readAsString());
    final ids = await seed.seedExercises();
    final tpl = (await seed.loadTemplates()).first;
    planId = await seed.importTemplate(tpl, ids);
    final plans = PlanRepository(db);
    final day = (await plans.days(planId)).first;
    dayId = day.id;
    final items = await plans.dayItems(dayId);
    exA = items[0].exercise.id;
    exB = items[1].exercise.id;
  });
  tearDown(() => db.close());

  Future<WorkoutSession> start() => repo.startOrResume(planId: planId, dayId: dayId);

  test('startOrResume retoma a sessão aberta em vez de duplicar', () async {
    final a = await start();
    final b = await start();
    expect(b.id, a.id);
    expect((await db.select(db.workoutSessions).get()).length, 1);
  });

  test('iniciar outro dia descarta a sessão aberta anterior', () async {
    final a = await start();
    final seed = SeedService(db, loader: (p) => File(p).readAsString());
    final ids = await seed.seedExercises();
    final abc = (await seed.loadTemplates()).firstWhere((t) => t.days.length > 1);
    final abcId = await seed.importTemplate(abc, ids);
    final otherDay = (await PlanRepository(db).days(abcId))[1];
    final b = await repo.startOrResume(planId: abcId, dayId: otherDay.id);
    expect(b.id, isNot(a.id));
    expect((await repo.unfinished())!.id, b.id);
  });

  test('logSet valida entrada', () async {
    final s = await start();
    expect(() => repo.logSet(sessionId: s.id, exerciseId: exA, setIndex: 0, reps: 0, weightKg: 10),
        throwsArgumentError);
    expect(() => repo.logSet(sessionId: s.id, exerciseId: exA, setIndex: 0, reps: 5, weightKg: -1),
        throwsArgumentError);
  });

  test('logSet no mesmo índice corrige em vez de duplicar; undo oculta', () async {
    final s = await start();
    final a = await repo.logSet(sessionId: s.id, exerciseId: exA, setIndex: 0, reps: 8, weightKg: 40);
    final b = await repo.logSet(sessionId: s.id, exerciseId: exA, setIndex: 0, reps: 10, weightKg: 42.5);
    expect(b.id, a.id);
    expect((b.reps, b.weightKg), (10, 42.5));
    expect((await repo.watchSets(s.id).first).length, 1);
    await repo.undoSet(a.id);
    expect(await repo.watchSets(s.id).first, isEmpty);
  });

  test('finish sem séries descarta a sessão e não dá XP', () async {
    final s = await start();
    expect(await repo.finish(s.id), isNull);
    expect(await repo.unfinished(), isNull);
    expect((await repo.watchGamification().first)?.totalXp ?? 0, 0);
  });

  test('finish calcula XP, nível, sequência e conquistas; não finaliza duas vezes', () async {
    final s = await start();
    for (var i = 0; i < 3; i++) {
      await repo.logSet(sessionId: s.id, exerciseId: exA, setIndex: i, reps: 10, weightKg: 50);
    }
    now = now.add(const Duration(minutes: 45));
    final sum = (await repo.finish(s.id))!;
    expect(sum.completedSets, 3);
    expect(sum.personalRecords, 0); // sem histórico
    expect(sum.xpEarned, 65);
    expect(sum.totalXp, 65);
    expect(sum.level, 1);
    expect(sum.streakWeeks, 1);
    expect(sum.duration, const Duration(minutes: 45));
    expect(sum.newAchievements.map((a) => a.key), ['first_workout']);
    expect(await repo.unlockedKeys(), {'first_workout'});
    final g = (await repo.watchGamification().first)!;
    expect((g.totalXp, g.currentStreakWeeks, g.bestStreakWeeks), (65, 1, 1));
    await expectLater(repo.finish(s.id), throwsStateError);
  });

  test('recorde só vale contra sessões finalizadas e dá bônus de XP', () async {
    final s1 = await start();
    await repo.logSet(sessionId: s1.id, exerciseId: exA, setIndex: 0, reps: 10, weightKg: 50);
    await repo.finish(s1.id);

    now = now.add(const Duration(days: 2)); // mesma semana
    final s2 = await start();
    final same = await repo.logSet(sessionId: s2.id, exerciseId: exA, setIndex: 0, reps: 10, weightKg: 50);
    final better = await repo.logSet(sessionId: s2.id, exerciseId: exA, setIndex: 1, reps: 10, weightKg: 55);
    // Série da própria sessão não conta como "anterior".
    final worse = await repo.logSet(sessionId: s2.id, exerciseId: exA, setIndex: 2, reps: 5, weightKg: 40);
    expect((same.isPersonalRecord, better.isPersonalRecord, worse.isPersonalRecord),
        (false, true, false));
    final sum = (await repo.finish(s2.id))!;
    expect(sum.personalRecords, 1);
    expect(sum.xpEarned, 50 + 3 * 5 + 25);
    expect(sum.streakWeeks, 1); // mesma semana mantém
    expect(sum.newAchievements.map((a) => a.key), ['first_pr']);
  });

  test('sessões descartadas não geram recorde nem contam no histórico', () async {
    final s1 = await start();
    await repo.logSet(sessionId: s1.id, exerciseId: exA, setIndex: 0, reps: 10, weightKg: 200);
    await repo.discard(s1.id);
    final s2 = await start();
    final set = await repo.logSet(sessionId: s2.id, exerciseId: exA, setIndex: 0, reps: 10, weightKg: 50);
    expect(set.isPersonalRecord, isFalse);
    expect(await repo.lastPerformance(exA), isNull);
  });

  test('lastPerformance devolve a última série da sessão finalizada mais recente', () async {
    expect(await repo.lastPerformance(exB), isNull);
    final s1 = await start();
    await repo.logSet(sessionId: s1.id, exerciseId: exB, setIndex: 0, reps: 12, weightKg: 20);
    await repo.logSet(sessionId: s1.id, exerciseId: exB, setIndex: 1, reps: 10, weightKg: 22.5);
    await repo.finish(s1.id);
    expect(await repo.lastPerformance(exB), (weightKg: 22.5, reps: 10));
  });

  test('sequência: semana seguinte soma, pulo de semanas reinicia; best é mantido', () async {
    Future<SessionSummary> workout() async {
      final s = await start();
      await repo.logSet(sessionId: s.id, exerciseId: exA, setIndex: 0, reps: 8, weightKg: 10);
      return (await repo.finish(s.id))!;
    }

    expect((await workout()).streakWeeks, 1);
    now = now.add(const Duration(days: 7));
    expect((await workout()).streakWeeks, 2);
    now = now.add(const Duration(days: 21));
    expect((await workout()).streakWeeks, 1);
    final g = (await repo.watchGamification().first)!;
    expect((g.currentStreakWeeks, g.bestStreakWeeks), (1, 2));
  });

  test('subir de nível é sinalizado uma única vez', () async {
    // 20 séries: 50 + 100 = 150 XP -> nível 2.
    final s = await start();
    for (var i = 0; i < 20; i++) {
      await repo.logSet(sessionId: s.id, exerciseId: exA, setIndex: i, reps: 8, weightKg: 10);
    }
    final sum = (await repo.finish(s.id))!;
    expect((sum.level, sum.leveledUp), (2, true));
    now = now.add(const Duration(days: 1));
    final s2 = await start();
    await repo.logSet(sessionId: s2.id, exerciseId: exA, setIndex: 0, reps: 8, weightKg: 10);
    expect((await repo.finish(s2.id))!.leveledUp, isFalse);
  });

  test('dayItems e byId do PlanRepository', () async {
    final plans = PlanRepository(db);
    expect((await plans.byId(planId))?.id, planId);
    expect(await plans.byId('nao-existe'), isNull);
    final items = await plans.dayItems(dayId);
    expect(items, isNotEmpty);
    expect(items.map((i) => i.item.position), orderedEquals([for (var i = 0; i < items.length; i++) i]));
    await plans.softDelete(planId);
    expect(await plans.byId(planId), isNull);
  });
}
