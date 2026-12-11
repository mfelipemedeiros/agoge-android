import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../features/recovery/domain/recovery.dart';

/// Check-ins diários (ADR-029) e eventos de recuperação privados (ADR-028).
class WellbeingRepository {
  WellbeingRepository(this._db, {DateTime Function()? clock}) : _now = clock ?? DateTime.now;
  final AppDatabase _db;
  final DateTime Function() _now;

  DateTime _utc() => _now().toUtc();

  // ----- Check-in --------------------------------------------------------

  Stream<List<DailyCheckin>> watchCheckins({int days = 14}) {
    final from = dayKey(_now().subtract(Duration(days: days)));
    return (_db.select(_db.dailyCheckins)
          ..where((c) => c.deletedAt.isNull() & c.day.isBiggerOrEqualValue(from))
          ..orderBy([(c) => OrderingTerm.desc(c.day)]))
        .watch();
  }

  Future<DailyCheckin?> checkin(String day, String period) => (_db.select(_db.dailyCheckins)
        ..where((c) => c.deletedAt.isNull() & c.day.equals(day) & c.period.equals(period)))
      .getSingleOrNull();

  /// Cria ou atualiza o check-in de ([day], [period]).
  Future<void> saveCheckin({
    required String day,
    required String period,
    List<String> priorities = const [],
    String intention = '',
    String wins = '',
    String falls = '',
    String gratitude = '',
    String worries = '',
    int? mood,
    int? energy,
    int? anxiety,
  }) =>
      _db.transaction(() async {
        final c = DailyCheckinsCompanion(
          day: Value(day),
          period: Value(period),
          priorities: Value(jsonEncode([for (final p in priorities) if (p.trim().isNotEmpty) p.trim()])),
          intention: Value(intention.trim()),
          wins: Value(wins.trim()),
          falls: Value(falls.trim()),
          gratitude: Value(gratitude.trim()),
          worries: Value(worries.trim()),
          mood: Value(mood),
          energy: Value(energy),
          anxiety: Value(anxiety),
          updatedAt: Value(_utc()),
        );
        final old = await checkin(day, period);
        if (old == null) {
          await _db.into(_db.dailyCheckins).insert(c);
        } else {
          await (_db.update(_db.dailyCheckins)..where((x) => x.id.equals(old.id))).write(c);
        }
      });

  static List<String> prioritiesOf(DailyCheckin c) {
    try {
      return [for (final p in jsonDecode(c.priorities) as List) p.toString()];
    } catch (_) {
      return const [];
    }
  }

  // ----- Recuperação -----------------------------------------------------

  Stream<List<RecoveryMark>> watchRecovery() => (_db.select(_db.recoveryEvents)
        ..where((e) => e.deletedAt.isNull())
        ..orderBy([(e) => OrderingTerm.asc(e.day)]))
      .watch()
      .map((rows) => [for (final r in rows) (day: r.day, kind: r.kind)]);

  Future<void> addRecovery(String kind) => _db.into(_db.recoveryEvents).insert(
      RecoveryEventsCompanion.insert(day: dayKey(_now()), kind: kind, updatedAt: Value(_utc())));

  /// Começa a contar a partir de [day] (se já havia, apaga o histórico: é um recomeço limpo).
  Future<void> startCounting(DateTime day) => _db.transaction(() async {
        await (_db.update(_db.recoveryEvents)..where((e) => e.deletedAt.isNull()))
            .write(RecoveryEventsCompanion(deletedAt: Value(_utc()), updatedAt: Value(_utc())));
        await _db.into(_db.recoveryEvents).insert(
            RecoveryEventsCompanion.insert(day: dayKey(day), kind: 'inicio', updatedAt: Value(_utc())));
      });

  /// Apaga todo o histórico de recuperação (ao desligar o contador).
  Future<void> clearRecovery() => (_db.update(_db.recoveryEvents)..where((e) => e.deletedAt.isNull()))
      .write(RecoveryEventsCompanion(deletedAt: Value(_utc()), updatedAt: Value(_utc())));
}
