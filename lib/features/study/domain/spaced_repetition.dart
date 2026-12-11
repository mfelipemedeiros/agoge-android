import 'dart:math' as math;

/// Resposta do usuário ao rever um cartão.
enum Grade {
  again('Errei'),
  hard('Difícil'),
  good('Bom'),
  easy('Fácil');

  const Grade(this.label);
  final String label;
}

/// Estado de revisão de um cartão (variação simplificada do SM-2).
class CardState {
  const CardState({this.ease = 2.5, this.intervalDays = 0, this.repetitions = 0});
  final double ease;
  final int intervalDays;
  final int repetitions;
}

/// Novo estado após a revisão. `intervalDays == 0` significa rever hoje de novo.
CardState review(CardState s, Grade g) {
  switch (g) {
    case Grade.again:
      return CardState(ease: math.max(1.3, s.ease - 0.2), intervalDays: 0, repetitions: 0);
    case Grade.hard:
      final next = s.repetitions == 0 ? 1 : math.max(1, (s.intervalDays * 1.2).round());
      return CardState(
          ease: math.max(1.3, s.ease - 0.15), intervalDays: next, repetitions: s.repetitions + 1);
    case Grade.good:
      final next = switch (s.repetitions) {
        0 => 1,
        1 => 3,
        _ => math.max(s.intervalDays + 1, (s.intervalDays * s.ease).round()),
      };
      return CardState(ease: s.ease, intervalDays: next, repetitions: s.repetitions + 1);
    case Grade.easy:
      final next = switch (s.repetitions) {
        0 => 3,
        1 => 6,
        _ => math.max(s.intervalDays + 2, (s.intervalDays * s.ease * 1.3).round()),
      };
      return CardState(ease: s.ease + 0.15, intervalDays: next, repetitions: s.repetitions + 1);
  }
}

String _key(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Data (yyyy-MM-dd) da próxima revisão.
String dueDayAfter(DateTime today, int intervalDays) =>
    _key(DateTime(today.year, today.month, today.day + intervalDays));

/// Cartão vencido: data de revisão <= hoje (comparação de strings ISO).
bool isDue(String dueDay, DateTime today) => dueDay.compareTo(_key(today)) <= 0;
