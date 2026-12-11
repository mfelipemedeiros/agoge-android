import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../features/gamification/domain/gamification.dart';
import 'activity_repository.dart';
import '../../features/progress/domain/progress_stats.dart';

/// Resultado de finalizar uma sessão.
class SessionSummary {
  const SessionSummary({
    required this.sessionId,
    required this.completedSets,
    required this.personalRecords,
    required this.xpEarned,
    required this.totalXp,
    required this.level,
    required this.leveledUp,
    required this.streakWeeks,
    required this.newAchievements,
    required this.duration,
  });
  final String sessionId;
  final int completedSets;
  final int personalRecords;
  final int xpEarned;
  final int totalXp;
  final int level;
  final bool leveledUp;
  final int streakWeeks;
  final List<Achievement> newAchievements;
  final Duration duration;
}

class SessionRepository {
  SessionRepository(this._db, {DateTime Function()? clock})
      : _now = clock ?? DateTime.now;
  final AppDatabase _db;
  final DateTime Function() _now;

  DateTime _utc() => _now().toUtc();

  /// Sessão em andamento (não finalizada), se houver.
  Future<WorkoutSession?> unfinished() => (_db.select(_db.workoutSessions)
        ..where((s) => s.finishedAt.isNull() & s.deletedAt.isNull())
        ..orderBy([(s) => OrderingTerm.desc(s.startedAt)])
        ..limit(1))
      .getSingleOrNull();

  /// Inicia a sessão do dia ou retoma a que já está em andamento para ele.
  Future<WorkoutSession> startOrResume({
    required String planId,
    required String dayId,
  }) async {
    final open = await (_db.select(_db.workoutSessions)
          ..where((s) =>
              s.dayId.equals(dayId) & s.finishedAt.isNull() & s.deletedAt.isNull()))
        .getSingleOrNull();
    if (open != null) return open;
    // Outra sessão aberta de dia diferente é descartada (só uma por vez).
    final other = await unfinished();
    if (other != null) await discard(other.id);
    return _db.into(_db.workoutSessions).insertReturning(
        WorkoutSessionsCompanion.insert(
            planId: Value(planId), dayId: Value(dayId), startedAt: _utc()));
  }

  Stream<List<SessionSet>> watchSets(String sessionId) =>
      (_db.select(_db.sessionSets)
            ..where((s) => s.sessionId.equals(sessionId) & s.deletedAt.isNull())
            ..orderBy([(s) => OrderingTerm.asc(s.completedAt)]))
          .watch();

  /// Melhor série (por 1RM estimado) do exercício em sessões já finalizadas.
  Future<({double weightKg, int reps})?> _bestBefore(
      String exerciseId, String excludeSessionId) async {
    final rows = await (_db.select(_db.sessionSets).join([
      innerJoin(_db.workoutSessions,
          _db.workoutSessions.id.equalsExp(_db.sessionSets.sessionId)),
    ])
          ..where(_db.sessionSets.exerciseId.equals(exerciseId) &
              _db.sessionSets.deletedAt.isNull() &
              _db.workoutSessions.finishedAt.isNotNull() &
              _db.workoutSessions.id.equals(excludeSessionId).not()))
        .map((r) => r.readTable(_db.sessionSets))
        .get();
    if (rows.isEmpty) return null;
    var best = rows.first;
    for (final r in rows.skip(1)) {
      if (isPersonalRecord(
          weightKg: r.weightKg,
          reps: r.reps,
          previousBest: (weightKg: best.weightKg, reps: best.reps))) {
        best = r;
      }
    }
    return (weightKg: best.weightKg, reps: best.reps);
  }

  /// Última série de uma sessão finalizada: usada para pré-preencher.
  Future<({double weightKg, int reps})?> lastPerformance(String exerciseId) async {
    final rows = await (_db.select(_db.sessionSets).join([
      innerJoin(_db.workoutSessions,
          _db.workoutSessions.id.equalsExp(_db.sessionSets.sessionId)),
    ])
          ..where(_db.sessionSets.exerciseId.equals(exerciseId) &
              _db.sessionSets.deletedAt.isNull() &
              _db.workoutSessions.finishedAt.isNotNull())
          ..orderBy([OrderingTerm.desc(_db.workoutSessions.startedAt),
            OrderingTerm.desc(_db.sessionSets.setIndex)])
          ..limit(1))
        .map((r) => r.readTable(_db.sessionSets))
        .get();
    if (rows.isEmpty) return null;
    return (weightKg: rows.first.weightKg, reps: rows.first.reps);
  }

  /// Registra (ou corrige) a série [setIndex] do exercício na sessão.
  Future<SessionSet> logSet({
    required String sessionId,
    required String exerciseId,
    required int setIndex,
    required int reps,
    required double weightKg,
  }) async {
    if (reps <= 0) throw ArgumentError.value(reps, 'reps', 'deve ser > 0');
    if (weightKg < 0) throw ArgumentError.value(weightKg, 'weightKg', 'inválido');
    final pr = isPersonalRecord(
        weightKg: weightKg,
        reps: reps,
        previousBest: await _bestBefore(exerciseId, sessionId));
    final existing = await (_db.select(_db.sessionSets)
          ..where((s) =>
              s.sessionId.equals(sessionId) &
              s.exerciseId.equals(exerciseId) &
              s.setIndex.equals(setIndex) &
              s.deletedAt.isNull()))
        .getSingleOrNull();
    if (existing != null) {
      await (_db.update(_db.sessionSets)..where((s) => s.id.equals(existing.id)))
          .write(SessionSetsCompanion(
        reps: Value(reps),
        weightKg: Value(weightKg),
        isPersonalRecord: Value(pr),
        updatedAt: Value(_utc()),
      ));
      return (_db.select(_db.sessionSets)..where((s) => s.id.equals(existing.id)))
          .getSingle();
    }
    return _db.into(_db.sessionSets).insertReturning(SessionSetsCompanion.insert(
          sessionId: sessionId,
          exerciseId: exerciseId,
          setIndex: setIndex,
          reps: reps,
          weightKg: Value(weightKg),
          isPersonalRecord: Value(pr),
          completedAt: _utc(),
        ));
  }

  Future<void> undoSet(String setId) =>
      (_db.update(_db.sessionSets)..where((s) => s.id.equals(setId))).write(
          SessionSetsCompanion(
              deletedAt: Value(_utc()), updatedAt: Value(_utc())));

  /// Descarta a sessão (e suas séries) sem dar XP.
  Future<void> discard(String sessionId) => _db.transaction(() async {
        final now = Value(_utc());
        await (_db.update(_db.sessionSets)
              ..where((s) => s.sessionId.equals(sessionId)))
            .write(SessionSetsCompanion(deletedAt: now, updatedAt: now));
        await (_db.update(_db.workoutSessions)..where((s) => s.id.equals(sessionId)))
            .write(WorkoutSessionsCompanion(deletedAt: now, updatedAt: now));
      });

  /// Sessões finalizadas, da mais recente para a mais antiga.
  Stream<List<WorkoutSession>> watchFinished() => (_db.select(_db.workoutSessions)
        ..where((s) => s.finishedAt.isNotNull() & s.deletedAt.isNull())
        ..orderBy([(s) => OrderingTerm.desc(s.startedAt)]))
      .watch();

  /// Todas as séries de sessões finalizadas (base das estatísticas).
  Stream<List<SetRecord>> watchFinishedSets() {
    final q = _db.select(_db.sessionSets).join([
      innerJoin(_db.workoutSessions,
          _db.workoutSessions.id.equalsExp(_db.sessionSets.sessionId)),
    ])
      ..where(_db.sessionSets.deletedAt.isNull() &
          _db.workoutSessions.finishedAt.isNotNull() &
          _db.workoutSessions.deletedAt.isNull())
      ..orderBy([OrderingTerm.asc(_db.sessionSets.completedAt)]);
    return q.watch().map((rows) => [
          for (final r in rows)
            (
              sessionId: r.readTable(_db.sessionSets).sessionId,
              exerciseId: r.readTable(_db.sessionSets).exerciseId,
              at: r.readTable(_db.sessionSets).completedAt,
              weightKg: r.readTable(_db.sessionSets).weightKg,
              reps: r.readTable(_db.sessionSets).reps,
              isPr: r.readTable(_db.sessionSets).isPersonalRecord,
            )
        ]);
  }

  Stream<Map<String, String>> watchDayNames() =>
      _db.select(_db.planDays).watch().map((l) => {for (final d in l) d.id: d.name});

  Stream<List<UnlockedAchievement>> watchUnlocked() =>
      (_db.select(_db.unlockedAchievements)..where((u) => u.deletedAt.isNull()))
          .watch();

  Future<GamificationState> _gamification() async {
    final row = await _db.select(_db.gamificationStates).getSingleOrNull();
    return row ??
        await _db
            .into(_db.gamificationStates)
            .insertReturning(GamificationStatesCompanion.insert());
  }

  Stream<GamificationState?> watchGamification() =>
      _db.select(_db.gamificationStates).watchSingleOrNull();

  Future<Set<String>> unlockedKeys() async => {
        for (final u in await (_db.select(_db.unlockedAchievements)
              ..where((u) => u.deletedAt.isNull()))
            .get())
          u.achievementKey
      };

  /// Finaliza a sessão: calcula XP, atualiza nível/sequência e conquistas.
  /// Sem nenhuma série concluída a sessão é descartada e devolve `null`.
  Future<SessionSummary?> finish(String sessionId) => _db.transaction(() async {
        final sets = await (_db.select(_db.sessionSets)
              ..where((s) => s.sessionId.equals(sessionId) & s.deletedAt.isNull()))
            .get();
        final session = await (_db.select(_db.workoutSessions)
              ..where((s) => s.id.equals(sessionId)))
            .getSingle();
        if (session.finishedAt != null) {
          throw StateError('Sessão já finalizada.');
        }
        if (sets.isEmpty) {
          await discard(sessionId);
          return null;
        }
        final now = _utc();
        final prs = sets.where((s) => s.isPersonalRecord).length;
        final xp = xpForSession(completedSets: sets.length, personalRecords: prs);

        final g = await _gamification();
        final streak = nextStreakWeeks(
            lastWorkoutAt: g.lastWorkoutAt?.toLocal(),
            now: now.toLocal(),
            current: g.currentStreakWeeks);
        final totalXp = g.totalXp + xp;
        final oldLevel = levelForXp(g.totalXp);
        final level = levelForXp(totalXp);

        await (_db.update(_db.workoutSessions)..where((s) => s.id.equals(sessionId)))
            .write(WorkoutSessionsCompanion(
                finishedAt: Value(now), xpEarned: Value(xp), updatedAt: Value(now)));

        // Estatísticas acumuladas (a sessão atual já está finalizada).
        final doneSessions = await (_db.select(_db.workoutSessions)
              ..where((s) => s.finishedAt.isNotNull() & s.deletedAt.isNull()))
            .get();
        final doneIds = doneSessions.map((s) => s.id).toSet();
        final allSets = await (_db.select(_db.sessionSets)
              ..where((s) => s.deletedAt.isNull()))
            .get();
        final countedSets = allSets.where((s) => doneIds.contains(s.sessionId));
        final stats = AchievementStats(
          totalSessions: doneSessions.length,
          streakWeeks: streak,
          totalPersonalRecords: countedSets.where((s) => s.isPersonalRecord).length,
          totalSets: countedSets.length,
          level: level,
        );
        final fresh = newlyUnlocked(stats, await unlockedKeys());
        for (final a in fresh) {
          await _db.into(_db.unlockedAchievements).insert(
              UnlockedAchievementsCompanion.insert(
                  achievementKey: a.key, unlockedAt: now));
        }

        await (_db.update(_db.gamificationStates)..where((s) => s.id.equals(g.id)))
            .write(GamificationStatesCompanion(
          totalXp: Value(totalXp),
          currentStreakWeeks: Value(streak),
          bestStreakWeeks: Value(streak > g.bestStreakWeeks ? streak : g.bestStreakWeeks),
          lastWorkoutAt: Value(now),
          updatedAt: Value(now),
        ));

        // Evento de atividade da área Treino (totais já aplicados acima).
        await ActivityRepository(_db).record(
          areaKey: kAreaTreino,
          kind: 'workout',
          xp: xp,
          refId: sessionId,
          applyToTotals: false,
          at: now,
        );

        return SessionSummary(
          sessionId: sessionId,
          completedSets: sets.length,
          personalRecords: prs,
          xpEarned: xp,
          totalXp: totalXp,
          level: level,
          leveledUp: level > oldLevel,
          streakWeeks: streak,
          newAchievements: fresh,
          duration: now.difference(session.startedAt),
        );
      });
}
