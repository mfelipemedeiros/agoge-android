/// Check-in da manhã e da noite (ADR-029): regras puras.
library;

const kCheckinMorning = 'manha';
const kCheckinEvening = 'noite';

/// Manhã: das 4h ao meio-dia. Noite: a partir das 19h (ou antes das 4h).
bool morningWindow(DateTime now) => now.hour >= 4 && now.hour < 12;
bool eveningWindow(DateTime now) => now.hour >= 19 || now.hour < 4;

/// Dia ao qual o check-in pertence: de madrugada ainda conta como o dia anterior.
DateTime checkinDay(DateTime now) {
  final d = DateTime(now.year, now.month, now.day);
  return now.hour < 4 ? d.subtract(const Duration(days: 1)) : d;
}

/// Qual check-in mostrar agora (ou `null`).
String? dueCheckin(DateTime now, {required bool morningDone, required bool eveningDone}) {
  if (morningWindow(now) && !morningDone) return kCheckinMorning;
  if (eveningWindow(now) && !eveningDone) return kCheckinEvening;
  return null;
}

/// Linha de check-in já lida do banco.
typedef CheckinScore = ({String day, String period, int? mood, int? energy, int? anxiety});

class CheckinSummary {
  const CheckinSummary({required this.count, this.mood, this.energy, this.anxiety, this.anxietyTrend});
  final int count;
  final double? mood;
  final double? energy;
  final double? anxiety;

  /// Diferença da ansiedade média: segunda metade − primeira metade (negativo = melhorou).
  final double? anxietyTrend;
}

double? _avg(Iterable<int?> xs) {
  final v = xs.whereType<int>().toList();
  return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
}

/// Resumo dos check-ins da noite de [days] (ordem qualquer).
CheckinSummary summarize(Iterable<CheckinScore> rows) {
  final evening = rows.where((r) => r.period == kCheckinEvening).toList()
    ..sort((a, b) => a.day.compareTo(b.day));
  double? trend;
  if (evening.length >= 4) {
    final h = evening.length ~/ 2;
    final a = _avg(evening.take(h).map((r) => r.anxiety));
    final b = _avg(evening.skip(h).map((r) => r.anxiety));
    if (a != null && b != null) trend = b - a;
  }
  return CheckinSummary(
    count: evening.length,
    mood: _avg(evening.map((r) => r.mood)),
    energy: _avg(evening.map((r) => r.energy)),
    anxiety: _avg(evening.map((r) => r.anxiety)),
    anxietyTrend: trend,
  );
}

/// Texto neutro da tendência (sem julgamento).
String? anxietyTrendLabel(double? trend) {
  if (trend == null) return null;
  if (trend <= -0.5) return 'A ansiedade está mais baixa que no começo da semana.';
  if (trend >= 0.5) return 'A ansiedade subiu um pouco nesta semana. Vá com calma com você.';
  return 'A ansiedade ficou estável nesta semana.';
}
