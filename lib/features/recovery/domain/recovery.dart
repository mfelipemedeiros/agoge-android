/// Dias limpos (ADR-028): lógica pura, sem XP nem placar.
library;

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDayKey(String k) {
  final p = k.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// Evento de recuperação já lido do banco (independente do Drift).
typedef RecoveryMark = ({String day, String kind});

/// Dias desde o último recomeço (`inicio` ou `recaida`). `null` se nunca começou.
int? cleanDays(Iterable<RecoveryMark> events, DateTime today) {
  String? last;
  for (final e in events) {
    if (e.kind != 'inicio' && e.kind != 'recaida') continue;
    if (last == null || e.day.compareTo(last) > 0) last = e.day;
  }
  if (last == null) return null;
  // Em UTC: dias de 23/25 h (horário de verão) não somem nem duplicam.
  final s = parseDayKey(last);
  final d = DateTime.utc(today.year, today.month, today.day)
      .difference(DateTime.utc(s.year, s.month, s.day))
      .inDays;
  return d < 0 ? 0 : d;
}

const recoveryMilestones = [1, 3, 7, 14, 30, 60, 90, 180, 365];

/// Próximo marco (> [days]); `null` depois do último.
int? nextMilestone(int days) {
  for (final m in recoveryMilestones) {
    if (m > days) return m;
  }
  return null;
}

/// Vitórias (vontades vencidas pelo SOS) desde o último recomeço.
int victoriesSinceStart(Iterable<RecoveryMark> events) {
  String? last;
  for (final e in events) {
    if ((e.kind == 'inicio' || e.kind == 'recaida') && (last == null || e.day.compareTo(last) > 0)) {
      last = e.day;
    }
  }
  return events.where((e) => e.kind == 'vitoria' && (last == null || e.day.compareTo(last) >= 0)).length;
}

/// Frase calma para o contador (sem culpa).
String cleanDaysLabel(int days) => switch (days) {
      0 => 'Hoje é o dia 1. Um passo de cada vez.',
      1 => '1 dia. Bom começo.',
      _ => '$days dias. Siga um dia de cada vez.',
    };
