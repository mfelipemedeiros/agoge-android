import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  Profiles,
  Exercises,
  WorkoutPlans,
  PlanDays,
  PlanExercises,
  WorkoutSessions,
  SessionSets,
  GamificationStates,
  UnlockedAchievements,
  AppSettings,
  Areas,
  Tasks,
  Habits,
  HabitLogs,
  DayBlocks,
  ActivityEvents,
  InboxItems,
  ChurchNotes,
  LiturgyCache,
  Projects,
  Subjects,
  FocusSessions,
  Flashcards,
  DailyCheckins,
  RecoveryEvents,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'agoge'));

  @override
  int get schemaVersion => 8;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await seedAreas();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(exercises, exercises.nameEn);
            await m.createTable(appSettings);
          }
          if (from < 3) {
            await m.createTable(areas);
            await m.createTable(tasks);
            await m.createTable(habits);
            await m.createTable(habitLogs);
            await m.createTable(dayBlocks);
            await m.createTable(activityEvents);
            await m.createTable(inboxItems);
            await seedAreas();
          }
          if (from < 4) {
            await m.createTable(churchNotes);
            await m.createTable(liturgyCache);
          }
          if (from < 5) {
            await m.createTable(projects);
            await m.createTable(subjects);
            await m.createTable(focusSessions);
            await m.createTable(flashcards);
            // Vindo de v<3, `tasks` já foi criada com a coluna.
            if (from >= 3) await m.addColumn(tasks, tasks.projectId);
          }
          if (from < 6 && from >= 3) {
            // Vindo de v<3, `day_blocks` já foi criada com as colunas.
            await m.addColumn(dayBlocks, dayBlocks.weekdays);
            await m.addColumn(dayBlocks, dayBlocks.lock);
          }
          // v7: área Hobby (vindo de v<3, `seedAreas` acima já criou).
          if (from < 7 && from >= 3) await seedAreas();
          if (from < 8) {
            await m.createTable(dailyCheckins);
            await m.createTable(recoveryEvents);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Cria as áreas padrão (idempotente, ids determinísticos para o sync).
  Future<void> seedAreas() async {
    for (final a in defaultAreas) {
      await into(areas).insert(
        AreasCompanion.insert(
          id: Value(areaIdFor(a.key)),
          key: a.key,
          name: a.name,
          position: a.position,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }
}

/// Chaves das áreas fixas.
const kAreaTreino = 'treino';
const kAreaTrabalho = 'trabalho';
const kAreaEstudos = 'estudos';
const kAreaIgreja = 'igreja';
const kAreaHobby = 'hobby';

const defaultAreas = <({String key, String name, int position})>[
  (key: kAreaTreino, name: 'Treino', position: 0),
  (key: kAreaTrabalho, name: 'Trabalho', position: 1),
  (key: kAreaEstudos, name: 'Estudos', position: 2),
  (key: kAreaIgreja, name: 'Igreja', position: 3),
  (key: kAreaHobby, name: 'Hobby', position: 4),
];

String areaIdFor(String key) => 'area_$key';
