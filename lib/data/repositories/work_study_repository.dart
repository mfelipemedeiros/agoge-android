import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../features/study/domain/spaced_repetition.dart';
import '../../features/work/domain/pomodoro.dart';
import 'activity_repository.dart';

/// Projetos, matérias, sessões de foco/estudo e cartões de revisão espaçada.
class WorkStudyRepository {
  WorkStudyRepository(this._db, this._activity, {DateTime Function()? clock})
      : _now = clock ?? DateTime.now;
  final AppDatabase _db;
  final ActivityRepository _activity;
  final DateTime Function() _now;

  DateTime _utc() => _now().toUtc();

  // ----- Projetos --------------------------------------------------------

  Stream<List<Project>> watchProjects() => (_db.select(_db.projects)
        ..where((p) => p.deletedAt.isNull() & p.archivedAt.isNull())
        ..orderBy([(p) => OrderingTerm.asc(p.updatedAt)]))
      .watch();

  Future<String> addProject(String name, {String areaKey = kAreaTrabalho}) async =>
      (await _db.into(_db.projects).insertReturning(
              ProjectsCompanion.insert(areaId: areaIdFor(areaKey), name: name.trim())))
          .id;

  Future<void> deleteProject(String id) => _db.transaction(() async {
        final now = _utc();
        await (_db.update(_db.projects)..where((p) => p.id.equals(id)))
            .write(ProjectsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
        await (_db.update(_db.tasks)..where((t) => t.projectId.equals(id)))
            .write(TasksCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      });

  // ----- Matérias --------------------------------------------------------

  Stream<List<Subject>> watchSubjects() => (_db.select(_db.subjects)
        ..where((s) => s.deletedAt.isNull())
        ..orderBy([(s) => OrderingTerm.asc(s.name)]))
      .watch();

  Future<String> addSubject(String name, {int weeklyGoalMinutes = 180}) async =>
      (await _db.into(_db.subjects).insertReturning(SubjectsCompanion.insert(
              name: name.trim(), weeklyGoalMinutes: Value(weeklyGoalMinutes))))
          .id;

  Future<void> setSubjectGoal(String id, int minutes) =>
      (_db.update(_db.subjects)..where((s) => s.id.equals(id))).write(
          SubjectsCompanion(weeklyGoalMinutes: Value(minutes), updatedAt: Value(_utc())));

  Future<void> deleteSubject(String id) => (_db.update(_db.subjects)..where((s) => s.id.equals(id)))
      .write(SubjectsCompanion(deletedAt: Value(_utc()), updatedAt: Value(_utc())));

  // ----- Sessões de foco / estudo ---------------------------------------

  Stream<List<FocusSession>> watchSessions({required DateTime since}) =>
      (_db.select(_db.focusSessions)
            ..where((s) => s.deletedAt.isNull() & s.startedAt.isBiggerOrEqualValue(since.toUtc())))
          .watch();

  /// Grava uma sessão concluída e rende XP (uma vez por sessão).
  Future<ActivityResult?> recordSession({
    required int minutes,
    required DateTime startedAt,
    String? subjectId,
    String? taskId,
  }) =>
      _db.transaction(() async {
        final areaKey = subjectId != null ? kAreaEstudos : kAreaTrabalho;
        final s = await _db.into(_db.focusSessions).insertReturning(FocusSessionsCompanion.insert(
              areaId: areaIdFor(areaKey),
              subjectId: Value(subjectId),
              taskId: Value(taskId),
              minutes: minutes,
              startedAt: startedAt.toUtc(),
            ));
        return _activity.record(
          areaKey: areaKey,
          kind: subjectId != null ? 'study' : 'focus',
          xp: xpForFocus(minutes),
          refId: s.id,
        );
      });

  // ----- Cartões ---------------------------------------------------------

  Stream<List<Flashcard>> watchCards() => (_db.select(_db.flashcards)
        ..where((c) => c.deletedAt.isNull())
        ..orderBy([(c) => OrderingTerm.asc(c.dueDay)]))
      .watch();

  Future<void> addCard(String subjectId, String front, String back) async {
    if (front.trim().isEmpty || back.trim().isEmpty) return;
    await _db.into(_db.flashcards).insert(FlashcardsCompanion.insert(
          subjectId: subjectId,
          front: front.trim(),
          back: back.trim(),
          dueDay: dueDayAfter(_now(), 0),
        ));
  }

  Future<void> deleteCard(String id) => (_db.update(_db.flashcards)..where((c) => c.id.equals(id)))
      .write(FlashcardsCompanion(deletedAt: Value(_utc()), updatedAt: Value(_utc())));

  /// Aplica a nota de revisão e agenda a próxima.
  Future<void> reviewCard(Flashcard c, Grade g) {
    final next = review(
        CardState(ease: c.ease, intervalDays: c.intervalDays, repetitions: c.repetitions), g);
    return (_db.update(_db.flashcards)..where((x) => x.id.equals(c.id))).write(FlashcardsCompanion(
      ease: Value(next.ease),
      intervalDays: Value(next.intervalDays),
      repetitions: Value(next.repetitions),
      dueDay: Value(dueDayAfter(_now(), next.intervalDays)),
      updatedAt: Value(_utc()),
    ));
  }
}
