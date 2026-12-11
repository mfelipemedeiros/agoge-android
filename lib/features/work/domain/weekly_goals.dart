import '../../gamification/domain/gamification.dart' show weekStart;

/// Minutos de foco dentro da semana (segunda a domingo) de [now].
int minutesThisWeek(Iterable<({DateTime at, int minutes})> sessions, DateTime now) {
  final start = weekStart(now);
  final end = DateTime(start.year, start.month, start.day + 7);
  var total = 0;
  for (final s in sessions) {
    final l = s.at.toLocal();
    if (!l.isBefore(start) && l.isBefore(end)) total += s.minutes;
  }
  return total;
}

/// Progresso 0..1 da meta (limitado a 1).
double goalProgress(int minutes, int goal) => goal <= 0 ? 0 : (minutes / goal).clamp(0.0, 1.0);
