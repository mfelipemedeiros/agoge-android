import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../features/gamification/domain/gamification.dart';

/// Resultado de registrar uma atividade que rende XP.
class ActivityResult {
  const ActivityResult({
    required this.xp,
    required this.totalXp,
    required this.level,
    required this.leveledUp,
    required this.streakWeeks,
  });
  final int xp;
  final int totalXp;
  final int level;
  final bool leveledUp;
  final int streakWeeks;
}

/// Registra eventos de atividade (treino, tarefa, hábito, foco, estudo) e mantém
/// XP, nível e sequência semanal globais em `GamificationStates` (ADR-010/014).
class ActivityRepository {
  ActivityRepository(this._db, {DateTime Function()? clock}) : _now = clock ?? DateTime.now;
  final AppDatabase _db;
  final DateTime Function() _now;

  Future<GamificationState> _gamification() async {
    final row = await _db.select(_db.gamificationStates).getSingleOrNull();
    return row ??
        await _db
            .into(_db.gamificationStates)
            .insertReturning(GamificationStatesCompanion.insert());
  }

  /// Já existe evento para esta origem (anti-duplicidade)?
  Future<bool> exists(String kind, String refId) async =>
      (await (_db.select(_db.activityEvents)
                ..where((e) => e.kind.equals(kind) & e.refId.equals(refId)))
              .getSingleOrNull()) !=
          null;

  /// Registra [xp] para a área [areaKey]. Com [refId] repetido devolve `null`
  /// (sem XP em dobro). Com [applyToTotals] falso grava só o evento: usado pela
  /// sessão de treino, cujo `finish` já atualiza os totais.
  Future<ActivityResult?> record({
    required String areaKey,
    required String kind,
    required int xp,
    String? refId,
    bool applyToTotals = true,
    DateTime? at,
  }) =>
      _db.transaction(() async {
        if (refId != null && await exists(kind, refId)) return null;
        final when = (at ?? _now()).toUtc();
        await _db.into(_db.activityEvents).insert(ActivityEventsCompanion.insert(
              areaId: areaIdFor(areaKey),
              kind: kind,
              xp: xp,
              occurredAt: when,
              refId: Value(refId),
            ));
        final g = await _gamification();
        if (!applyToTotals) {
          return ActivityResult(
            xp: xp,
            totalXp: g.totalXp,
            level: levelForXp(g.totalXp),
            leveledUp: false,
            streakWeeks: g.currentStreakWeeks,
          );
        }
        final streak = nextStreakWeeks(
          lastWorkoutAt: g.lastWorkoutAt?.toLocal(),
          now: when.toLocal(),
          current: g.currentStreakWeeks,
        );
        final totalXp = g.totalXp + xp;
        await (_db.update(_db.gamificationStates)..where((s) => s.id.equals(g.id)))
            .write(GamificationStatesCompanion(
          totalXp: Value(totalXp),
          currentStreakWeeks: Value(streak),
          bestStreakWeeks: Value(streak > g.bestStreakWeeks ? streak : g.bestStreakWeeks),
          lastWorkoutAt: Value(when),
          updatedAt: Value(when),
        ));
        return ActivityResult(
          xp: xp,
          totalXp: totalXp,
          level: levelForXp(totalXp),
          leveledUp: levelForXp(totalXp) > levelForXp(g.totalXp),
          streakWeeks: streak,
        );
      });

  Stream<List<ActivityEvent>> watchEvents() => (_db.select(_db.activityEvents)
        ..where((e) => e.deletedAt.isNull())
        ..orderBy([(e) => OrderingTerm.desc(e.occurredAt)]))
      .watch();
}
