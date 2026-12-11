import '../../gamification/domain/gamification.dart';

/// Série de uma sessão finalizada (entrada das estatísticas).
typedef SetRecord = ({
  String sessionId,
  String exerciseId,
  DateTime at,
  double weightKg,
  int reps,
  bool isPr,
});

/// Volume = carga × repetições (peso corporal, sem carga, não soma volume).
double volumeOf(double weightKg, int reps) => weightKg > 0 ? weightKg * reps : 0;

/// 1RM estimado (Epley); sem carga devolve as repetições.
double estimatedOneRm(double weightKg, int reps) =>
    weightKg > 0 ? weightKg * (1 + reps / 30) : reps.toDouble();

class WeekVolume {
  const WeekVolume(this.weekStart, this.volumeKg);
  final DateTime weekStart;
  final double volumeKg;
}

/// Volume das últimas [weeks] semanas (a atual por último), zeros inclusos.
List<WeekVolume> weeklyVolume(List<SetRecord> sets,
    {required DateTime now, int weeks = 8}) {
  final current = weekStart(now);
  final starts = [
    for (var i = weeks - 1; i >= 0; i--)
      DateTime(current.year, current.month, current.day - 7 * i),
  ];
  final totals = {for (final s in starts) s: 0.0};
  for (final s in sets) {
    final key = weekStart(s.at.toLocal());
    if (totals.containsKey(key)) {
      totals[key] = totals[key]! + volumeOf(s.weightKg, s.reps);
    }
  }
  return [for (final s in starts) WeekVolume(s, totals[s]!)];
}

class ProgressPoint {
  const ProgressPoint(this.at, this.value);
  final DateTime at;
  final double value;
}

/// Evolução de um exercício: melhor 1RM estimado por sessão, em ordem cronológica.
List<ProgressPoint> exerciseProgress(List<SetRecord> sets, String exerciseId) {
  final best = <String, ProgressPoint>{};
  for (final s in sets.where((s) => s.exerciseId == exerciseId)) {
    final v = estimatedOneRm(s.weightKg, s.reps);
    final cur = best[s.sessionId];
    if (cur == null || v > cur.value) best[s.sessionId] = ProgressPoint(s.at, v);
  }
  return best.values.toList()..sort((a, b) => a.at.compareTo(b.at));
}

class Totals {
  const Totals(
      {required this.sessions,
      required this.sets,
      required this.volumeKg,
      required this.records});
  final int sessions;
  final int sets;
  final double volumeKg;
  final int records;
}

Totals totals(List<SetRecord> sets) => Totals(
      sessions: sets.map((s) => s.sessionId).toSet().length,
      sets: sets.length,
      volumeKg: sets.fold(0.0, (a, s) => a + volumeOf(s.weightKg, s.reps)),
      records: sets.where((s) => s.isPr).length,
    );
