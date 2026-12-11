/// Desbloqueios por dia (ADR-032): resumo neutro, sem meta nem placar.
library;

String compactDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

class UnlockSummary {
  const UnlockSummary({required this.today, this.week, this.previousWeek});
  final int today;

  /// Média por dia dos 7 dias antes de hoje (só dias com registro).
  final double? week;

  /// Média dos 7 dias anteriores a esses.
  final double? previousWeek;
}

UnlockSummary summarizeUnlocks(Map<String, int> history, DateTime today) {
  double? avg(int from, int to) {
    final v = [
      for (var i = from; i <= to; i++) history[compactDay(today.subtract(Duration(days: i)))],
    ].whereType<int>().toList();
    return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  }

  return UnlockSummary(today: history[compactDay(today)] ?? 0, week: avg(1, 7), previousWeek: avg(8, 14));
}

/// Texto neutro: compara as duas semanas sem julgar.
String? unlockTrendLabel(UnlockSummary s) {
  final w = s.week, p = s.previousWeek;
  if (w == null) return null;
  final base = 'Média de ${w.round()} desbloqueios por dia nesta semana';
  if (p == null || p == 0) return '$base.';
  final diff = (w - p) / p;
  if (diff <= -0.1) return '$base: menos checagens que na semana passada.';
  if (diff >= 0.1) return '$base: um pouco mais que na semana passada. Tudo bem, siga com calma.';
  return '$base: parecido com a semana passada.';
}
