import 'dart:io';

import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/repositories/activity_repository.dart';
import 'package:agoge/data/repositories/routine_repository.dart';
import 'package:agoge/features/gamification/domain/gamification.dart';
import 'package:drift/drift.dart' show DatabaseConnection, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late RoutineRepository repo;
  late ActivityRepository activity;
  var now = DateTime(2026, 12, 9, 10); // quarta-feira

  setUp(() {
    now = DateTime(2026, 12, 9, 10);
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory()));
    activity = ActivityRepository(db, clock: () => now);
    repo = RoutineRepository(db, activity, clock: () => now);
  });
  tearDown(() => db.close());

  test('semeia as 5 áreas com ids determinísticos', () async {
    final areas = await repo.watchAreas().first;
    expect(areas.map((a) => a.key), ['treino', 'trabalho', 'estudos', 'igreja', 'hobby']);
    expect(areas.first.id, 'area_treino');
    await db.seedAreas(); // idempotente
    expect((await repo.watchAreas().first).length, 5);
  });

  test('setEnabledAreas liga só as escolhidas', () async {
    await repo.setEnabledAreas({'igreja', 'trabalho'});
    final areas = await repo.watchAreas().first;
    expect({for (final a in areas) a.key: a.enabled},
        {'treino': false, 'trabalho': true, 'estudos': false, 'igreja': true, 'hobby': false});
  });

  test('concluir tarefa rende XP uma única vez', () async {
    final id = await repo.addTask(areaKey: 'trabalho', title: 'Enviar relatório', priority: 1);
    final first = await repo.setTaskDone(id, true);
    expect(first!.xp, 15);
    expect(first.totalXp, 15);
    await repo.setTaskDone(id, false);
    final again = await repo.setTaskDone(id, true);
    expect(again, isNull); // sem XP em dobro
    final g = await db.select(db.gamificationStates).getSingle();
    expect(g.totalXp, 15);
  });

  test('hábito: marcar rende XP, desmarcar/remarcar no mesmo dia não rende de novo', () async {
    final h = await repo.addHabit(areaKey: 'igreja', title: 'Terço', xp: 10);
    final r1 = await repo.toggleHabit(h, now);
    expect(r1!.xp, 10);
    expect(await repo.toggleHabit(h, now), isNull); // desmarcou
    expect(await repo.toggleHabit(h, now), isNull); // remarcou: sem XP novo
    final logs = await repo.watchLogs(since: now).first;
    expect(logs.length, 1);
    final next = await repo.toggleHabit(h, now.add(const Duration(days: 1)));
    expect(next!.xp, 10); // outro dia rende
    expect((await db.select(db.gamificationStates).getSingle()).totalXp, 20);
  });

  test('nível sobe e streak semanal usa qualquer atividade', () async {
    final r = await activity.record(areaKey: 'estudos', kind: 'study', xp: 150, refId: 's1');
    expect(r!.leveledUp, isTrue);
    expect(r.level, 2);
    expect(r.streakWeeks, 1);
    now = DateTime(2026, 12, 15, 10); // semana seguinte
    final r2 = await activity.record(areaKey: 'estudos', kind: 'study', xp: 5, refId: 's2');
    expect(r2!.streakWeeks, 2);
  });

  test('sessão de treino registra evento sem duplicar XP', () async {
    final ev = await activity.record(
        areaKey: 'treino', kind: 'workout', xp: 80, refId: 'sess', applyToTotals: false);
    expect(ev!.totalXp, 0);
    expect(await activity.exists('workout', 'sess'), isTrue);
    expect(await activity.record(areaKey: 'treino', kind: 'workout', xp: 80, refId: 'sess'), isNull);
  });

  test('blocos: modelo dia útil não duplica e captura rápida vira tarefa', () async {
    await repo.applyDiaUtilTemplate();
    final n = (await repo.watchBlocks().first).length;
    expect(n, greaterThan(5));
    await repo.applyDiaUtilTemplate();
    expect((await repo.watchBlocks().first).length, n);

    await repo.addInbox('  comprar velas  ');
    await repo.addInbox('   '); // ignorado
    final inbox = await repo.watchInbox().first;
    expect(inbox.single.content, 'comprar velas');
    final taskId = await repo.inboxToTask(inbox.single.id, 'igreja');
    expect(await repo.watchInbox().first, isEmpty);
    final tasks = await repo.watchTasks().first;
    expect(tasks.single.id, taskId);
    expect(tasks.single.title, 'comprar velas');
  });

  test('modelos de hábito não duplicam', () async {
    await repo.addHabitTemplates({'terco', 'missa'});
    await repo.addHabitTemplates({'terco', 'leitura'});
    final habits = await repo.watchHabits().first;
    expect(habits.map((h) => h.templateKey).toSet(), {'terco', 'missa', 'leitura'});
    expect(habits.length, 3);
  });

  test('missões de rotina contam só a semana atual', () {
    final m = routineMissions(
      now: DateTime(2026, 12, 9),
      taskCompletions: [DateTime(2026, 12, 7), DateTime(2026, 12, 8), DateTime(2026, 12, 1)],
      habitDays: [DateTime(2026, 12, 9)],
    );
    expect(m[0].current, 2);
    expect(m[1].current, 1);
    expect(m[0].done, isFalse);
  });

  test('migração v2→v3 preserva dados e cria áreas', () async {
    final dir = Directory.systemTemp.createTempSync('agoge_mig');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    final v3 = AppDatabase(NativeDatabase(file));
    await v3.into(v3.profiles).insert(ProfilesCompanion.insert(
        goal: 'forca', level: 'iniciante', daysPerWeek: 3, minutesPerSession: 60, equipment: '[]',
        onboarded: const Value(true)));
    for (final t in [
      'flashcards', 'focus_sessions', 'projects', 'subjects', 'church_notes', 'liturgy_cache',
      'areas', 'tasks', 'habits', 'habit_logs', 'day_blocks', 'activity_events', 'inbox_items'
    ]) {
      await v3.customStatement('DROP TABLE IF EXISTS $t');
    }
    await v3.customStatement('PRAGMA user_version = 2');
    await v3.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final areas = await upgraded.select(upgraded.areas).get();
    expect(areas.length, 5);
    final profile = await upgraded.select(upgraded.profiles).getSingle();
    expect(profile.goal, 'forca');
    expect(profile.onboarded, isTrue);
  });
}
