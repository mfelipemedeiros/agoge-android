import 'dart:convert';
import 'dart:io';

import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/backup_service.dart';
import 'package:agoge/data/repositories/activity_repository.dart';
import 'package:agoge/data/repositories/church_repository.dart';
import 'package:agoge/data/repositories/routine_repository.dart';
import 'package:agoge/data/repositories/work_study_repository.dart';
import 'package:drift/drift.dart' show DatabaseConnection, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('backup: exporta e restaura em outro banco, com as mesmas linhas', () async {
    final a = AppDatabase(DatabaseConnection(NativeDatabase.memory()));
    final activity = ActivityRepository(a);
    final routine = RoutineRepository(a, activity);
    final work = WorkStudyRepository(a, activity);
    final church = ChurchRepository(a);
    final p = await work.addProject('Projeto');
    await routine.addTask(areaKey: kAreaTrabalho, title: 'Tarefa com acento: ação', projectId: p);
    await routine.addHabitTemplates(['terco', 'missa']);
    await church.addNote('diary', 'Gratidão', DateTime(2026, 12, 9));
    final subject = await work.addSubject('Física');
    await work.addCard(subject, 'F=?', 'm·a');
    await work.recordSession(minutes: 25, startedAt: DateTime(2026, 12, 9), subjectId: subject);
    final json = await BackupService(a).export();
    await a.close();

    final b = AppDatabase(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(b.close);
    final n = await BackupService(b).restore(json);
    expect(n, greaterThan(10));
    expect((await b.select(b.tasks).get()).single.title, 'Tarefa com acento: ação');
    expect((await b.select(b.habits).get()).length, 2);
    expect((await b.select(b.churchNotes).get()).single.content, 'Gratidão');
    expect((await b.select(b.flashcards).get()).single.back, 'm·a');
    expect((await b.select(b.focusSessions).get()).single.minutes, 25);
    expect((await b.select(b.activityEvents).get()).length, 1);
    expect((await b.select(b.areas).get()).length, 5);

    // Restaurar de novo é idempotente (substitui por id).
    await BackupService(b).restore(json);
    expect((await b.select(b.tasks).get()).length, 1);
  });

  test('backup não leva dado de proteção nem cache de liturgia', () {
    expect(BackupService.tables, isNot(contains('liturgy_cache')));
    expect(BackupService.tables.where((t) => t.contains('protec')), isEmpty);
    // Toda tabela exportada existe de fato no banco.
  });

  test('backup: toda tabela listada existe e arquivo inválido é recusado', () async {
    final db = AppDatabase(DatabaseConnection(NativeDatabase.memory()));
    addTearDown(db.close);
    for (final t in BackupService.tables) {
      await db.customSelect('SELECT 1 FROM $t LIMIT 1').get(); // não lança
    }
    final svc = BackupService(db);
    expect(() => svc.restore('lixo'), throwsA(isA<FormatException>()));
    expect(() => svc.restore(jsonEncode({'app': 'outro', 'version': 1, 'tables': {}})), throwsA(isA<FormatException>()));
    expect(() => svc.restore(jsonEncode({'app': 'agoge', 'version': 9, 'tables': {}})), throwsA(isA<FormatException>()));
  });

  test('migração v4→v5 preserva tarefas e cria as tabelas novas', () async {
    final dir = Directory.systemTemp.createTempSync('agoge_mig5');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    final cur = AppDatabase(NativeDatabase(file));
    final task = await RoutineRepository(cur, ActivityRepository(cur))
        .addTask(areaKey: kAreaTrabalho, title: 'Antiga');
    for (final t in ['flashcards', 'focus_sessions', 'projects', 'subjects', 'tasks']) {
      await cur.customStatement('DROP TABLE IF EXISTS $t');
    }
    // `tasks` como era na v4 (sem project_id).
    await cur.customStatement('CREATE TABLE tasks (id TEXT NOT NULL, updated_at INTEGER NOT NULL, '
        'deleted_at INTEGER NULL, area_id TEXT NOT NULL REFERENCES areas(id), title TEXT NOT NULL, '
        "notes TEXT NOT NULL DEFAULT '', due_date INTEGER NULL, priority INTEGER NOT NULL DEFAULT 0, "
        'completed_at INTEGER NULL, PRIMARY KEY (id))');
    await cur.customStatement(
        "INSERT INTO tasks (id, updated_at, area_id, title) VALUES ('$task', 1, 'area_trabalho', 'Antiga')");
    await _dayBlocksV5(cur);
    await cur.customStatement('PRAGMA user_version = 4');
    await cur.close();

    final up = AppDatabase(NativeDatabase(file));
    addTearDown(up.close);
    final tasks = await up.select(up.tasks).get();
    expect(tasks.single.title, 'Antiga');
    expect(tasks.single.projectId, isNull);
    final projectId = await WorkStudyRepository(up, ActivityRepository(up)).addProject('Novo');
    await RoutineRepository(up, ActivityRepository(up))
        .addTask(areaKey: kAreaTrabalho, title: 'Nova', projectId: projectId);
    expect((await up.select(up.tasks).get()).length, 2);
    await up.select(up.flashcards).get(); // tabela existe
  });

  test('migração v5→v6 preserva blocos e acrescenta dias e bloqueio', () async {
    final dir = Directory.systemTemp.createTempSync('agoge_mig6');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    final cur = AppDatabase(NativeDatabase(file));
    await cur.select(cur.areas).get(); // abre e cria o esquema atual
    await _dayBlocksV5(cur);
    await cur.customStatement("INSERT INTO day_blocks (id, updated_at, area_id, title, start_minute, end_minute) "
        "VALUES ('b1', 1, 'area_trabalho', 'Trabalho focado', 480, 720)");
    await cur.customStatement('PRAGMA user_version = 5');
    await cur.close();

    final up = AppDatabase(NativeDatabase(file));
    addTearDown(up.close);
    final repo = RoutineRepository(up, ActivityRepository(up));
    final b = (await up.select(up.dayBlocks).get()).single;
    expect(b.title, 'Trabalho focado');
    expect(b.lock, isNull);
    expect(b.weekdays, isNull);
    await repo.updateBlock('b1',
        areaKey: kAreaTrabalho,
        title: 'Trabalho focado',
        startMinute: 480,
        endMinute: 720,
        weekdays: '1,2,3,4,5',
        kind: 'foco',
        lock: 'tudo');
    final after = (await up.select(up.dayBlocks).get()).single;
    expect(after.lock, 'tudo');
    expect(after.weekdays, '1,2,3,4,5');
  });

  test('migração v6→v7 cria a área Hobby sem mexer nas outras', () async {
    final dir = Directory.systemTemp.createTempSync('agoge_mig7');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    final cur = AppDatabase(NativeDatabase(file));
    await cur.select(cur.areas).get();
    await cur.customStatement("DELETE FROM areas WHERE key = 'hobby'");
    await cur.customStatement("UPDATE areas SET enabled = 0 WHERE key = 'estudos'");
    await cur.customStatement('PRAGMA user_version = 6');
    await cur.close();

    final up = AppDatabase(NativeDatabase(file));
    addTearDown(up.close);
    final areas = await up.select(up.areas).get();
    expect(areas.map((a) => a.key).toSet(), {'treino', 'trabalho', 'estudos', 'igreja', 'hobby'});
    expect(areas.firstWhere((a) => a.key == 'hobby').enabled, isTrue);
    expect(areas.firstWhere((a) => a.key == 'estudos').enabled, isFalse); // escolha preservada
  });
  test('migração v7→v8 cria check-ins e recuperação; recuperação fica fora do backup', () async {
    final dir = Directory.systemTemp.createTempSync('agoge_mig8');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    final cur = AppDatabase(NativeDatabase(file));
    await cur.select(cur.areas).get();
    await cur.customStatement('DROP TABLE daily_checkins');
    await cur.customStatement('DROP TABLE recovery_events');
    await cur.customStatement('PRAGMA user_version = 7');
    await cur.close();

    final up = AppDatabase(NativeDatabase(file));
    addTearDown(up.close);
    expect((await up.select(up.areas).get()), hasLength(5));
    await up.into(up.dailyCheckins).insert(
        DailyCheckinsCompanion.insert(day: '2026-12-11', period: 'noite', anxiety: const Value(2)));
    await up.into(up.recoveryEvents).insert(RecoveryEventsCompanion.insert(day: '2026-12-11', kind: 'inicio'));
    expect((await up.select(up.dailyCheckins).getSingle()).anxiety, 2);
    expect(await up.select(up.recoveryEvents).get(), hasLength(1));
    expect(BackupService.tables, contains('daily_checkins'));
    expect(BackupService.tables, isNot(contains('recovery_events')));
    // Preocupações e tropeços nunca saem do aparelho.
    await (up.update(up.dailyCheckins)).write(const DailyCheckinsCompanion(
        worries: Value('prova'), falls: Value('recaí'), gratitude: Value('família')));
    final dump = jsonDecode(await BackupService(up).export()) as Map;
    final row = ((dump['tables'] as Map)['daily_checkins'] as List).single as Map;
    expect((row['worries'], row['falls'], row['gratitude']), ('', '', 'família'));
    // Restaurar no mesmo aparelho não apaga o texto local.
    await BackupService(up).restore(jsonEncode(dump));
    final kept = await up.select(up.dailyCheckins).getSingle();
    expect((kept.worries, kept.falls), ('prova', 'recaí'));
  });
}

/// `day_blocks` como era até a v5 (sem `weekdays` e `lock`).
Future<void> _dayBlocksV5(AppDatabase db) async {
  await db.customStatement('DROP TABLE IF EXISTS day_blocks');
  await db.customStatement('CREATE TABLE day_blocks (id TEXT NOT NULL, updated_at INTEGER NOT NULL, '
      'deleted_at INTEGER NULL, area_id TEXT NOT NULL REFERENCES areas(id), title TEXT NOT NULL, '
      "weekday INTEGER NULL, start_minute INTEGER NOT NULL, end_minute INTEGER NOT NULL, "
      "kind TEXT NOT NULL DEFAULT 'foco', action TEXT NULL, PRIMARY KEY (id))");
}
