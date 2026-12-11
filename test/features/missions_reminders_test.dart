import 'package:agoge/data/notifications/reminder_service.dart';
import 'package:agoge/features/gamification/domain/gamification.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

void main() {
  test('levelTitle: Recruta → Hoplita → Espartano → Rei', () {
    expect(levelTitle(1), 'Recruta');
    expect(levelTitle(2), 'Recruta');
    expect(levelTitle(3), 'Hoplita');
    expect(levelTitle(5), 'Hoplita');
    expect(levelTitle(6), 'Espartano');
    expect(levelTitle(9), 'Espartano');
    expect(levelTitle(10), 'Rei');
    expect(levelTitle(40), 'Rei');
  });

  test('weeklyMissions conta só a semana atual (segunda a domingo)', () {
    final now = DateTime(2026, 11, 18); // quarta
    final m = weeklyMissions(
      now: now,
      sessionDates: [
        DateTime(2026, 11, 15, 23, 59), // domingo anterior: fora
        DateTime(2026, 11, 16, 8), // segunda: dentro
        DateTime(2026, 11, 22, 20), // domingo: dentro
        DateTime(2026, 11, 23), // próxima segunda: fora
      ],
      sets: [
        (at: DateTime(2026, 11, 16), isPr: true),
        (at: DateTime(2026, 11, 17), isPr: false),
        (at: DateTime(2026, 11, 10), isPr: true), // semana passada
      ],
    );
    expect(m.map((x) => x.key), ['week_workouts', 'week_sets', 'week_pr']);
    expect(m[0].current, 2);
    expect(m[0].done, isFalse);
    expect(m[1].current, 2);
    expect(m[2].current, 1);
    expect(m[2].done, isTrue);
    expect(m[2].progress, 1.0);
    expect(m[0].progress, closeTo(2 / 3, 1e-9));
  });

  test('reminderWeekdays tem um dia por treino e sem dias repetidos', () {
    for (var d = 1; d <= 7; d++) {
      final w = reminderWeekdays(d);
      expect(w.toSet().length, w.length);
      expect(w.every((x) => x >= 1 && x <= 7), isTrue);
    }
    for (final d in [2, 3, 4, 5, 6]) {
      expect(reminderWeekdays(d).length, d);
    }
    expect(reminderWeekdays(3), [1, 3, 5]);
  });

  test('nextWeekday devolve a próxima ocorrência (hoje se ainda não passou)', () {
    tz_data.initializeTimeZones();
    final loc = tz.getLocation('America/Sao_Paulo');
    final wed = tz.TZDateTime(loc, 2026, 11, 18, 10); // quarta 10:00
    // Hoje, 18:00 ainda não passou.
    expect(nextWeekday(wed, DateTime.wednesday, 18, 0), tz.TZDateTime(loc, 2026, 11, 18, 18));
    // Hoje, 08:00 já passou: semana que vem.
    expect(nextWeekday(wed, DateTime.wednesday, 8, 0), tz.TZDateTime(loc, 2026, 11, 25, 8));
    // Outro dia.
    expect(nextWeekday(wed, DateTime.monday, 7, 30), tz.TZDateTime(loc, 2026, 11, 23, 7, 30));
  });
}
