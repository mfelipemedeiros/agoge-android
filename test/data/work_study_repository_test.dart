import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/repositories/activity_repository.dart';
import 'package:agoge/data/repositories/routine_repository.dart';
import 'package:agoge/data/repositories/work_study_repository.dart';
import 'package:agoge/features/study/domain/spaced_repetition.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late WorkStudyRepository repo;
  late RoutineRepository routine;
  var now = DateTime(2026, 12, 9, 10);

  setUp(() {
    now = DateTime(2026, 12, 9, 10);
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory()));
    final activity = ActivityRepository(db, clock: () => now);
    repo = WorkStudyRepository(db, activity, clock: () => now);
    routine = RoutineRepository(db, activity, clock: () => now);
  });
  tearDown(() => db.close());

  test('projeto agrupa tarefas e apagar o projeto apaga as tarefas dele', () async {
    final p = await repo.addProject('  Site novo ');
    final t1 = await routine.addTask(areaKey: kAreaTrabalho, title: 'Wireframe', projectId: p);
    await routine.addTask(areaKey: kAreaTrabalho, title: 'Solta');
    final tasks = await routine.watchTasks().first;
    expect(tasks.firstWhere((t) => t.id == t1).projectId, p);
    expect((await repo.watchProjects().first).single.name, 'Site novo');

    await repo.deleteProject(p);
    expect(await repo.watchProjects().first, isEmpty);
    expect((await routine.watchTasks().first).map((t) => t.title), ['Solta']);
  });

  test('sessão de foco rende XP e vira evento (área trabalho)', () async {
    final r = await repo.recordSession(minutes: 25, startedAt: now);
    expect(r!.xp, 12);
    final events = await db.select(db.activityEvents).get();
    expect(events.single.kind, 'focus');
    expect(events.single.areaId, areaIdFor(kAreaTrabalho));
    expect((await repo.watchSessions(since: DateTime(2026, 12, 1)).first).single.minutes, 25);
  });

  test('sessão de estudo vai para a área estudos', () async {
    final s = await repo.addSubject('Cálculo', weeklyGoalMinutes: 120);
    await repo.recordSession(minutes: 50, startedAt: now, subjectId: s);
    final e = (await db.select(db.activityEvents).get()).single;
    expect(e.kind, 'study');
    expect(e.areaId, areaIdFor(kAreaEstudos));
    await repo.setSubjectGoal(s, 240);
    expect((await repo.watchSubjects().first).single.weeklyGoalMinutes, 240);
  });

  test('sessões filtradas por data', () async {
    await repo.recordSession(minutes: 25, startedAt: DateTime(2026, 11, 1));
    await repo.recordSession(minutes: 25, startedAt: now);
    expect((await repo.watchSessions(since: DateTime(2026, 12, 1)).first).length, 1);
  });

  test('cartões: novo vence hoje; revisão agenda e some da fila', () async {
    final s = await repo.addSubject('Latim');
    await repo.addCard(s, 'rosa', 'rosa, -ae');
    await repo.addCard(s, '  ', 'vazio'); // ignorado
    var cards = await repo.watchCards().first;
    expect(cards.length, 1);
    expect(isDue(cards.single.dueDay, now), isTrue);

    await repo.reviewCard(cards.single, Grade.good);
    cards = await repo.watchCards().first;
    expect(cards.single.intervalDays, 1);
    expect(cards.single.dueDay, '2026-12-10');
    expect(isDue(cards.single.dueDay, now), isFalse);

    await repo.reviewCard(cards.single, Grade.again);
    cards = await repo.watchCards().first;
    expect(cards.single.dueDay, '2026-12-09'); // errou: volta hoje
    expect(cards.single.repetitions, 0);

    await repo.deleteCard(cards.single.id);
    expect(await repo.watchCards().first, isEmpty);
  });
}
