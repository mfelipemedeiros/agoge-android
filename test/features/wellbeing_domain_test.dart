import 'package:agoge/features/checkin/domain/checkin.dart';
import 'package:agoge/features/recovery/domain/recovery.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('dias limpos', () {
    test('sem início não conta', () {
      expect(cleanDays(const [], DateTime(2026, 12, 11)), isNull);
    });

    test('conta desde o último recomeço; vitória não zera', () {
      final ev = <RecoveryMark>[
        (day: '2026-11-01', kind: 'inicio'),
        (day: '2026-11-20', kind: 'recaida'),
        (day: '2026-12-01', kind: 'vitoria'),
      ];
      expect(cleanDays(ev, DateTime(2026, 12, 11, 23)), 21);
      expect(victoriesSinceStart(ev), 1);
    });

    test('recaída hoje volta ao dia 0, com frase calma', () {
      final ev = <RecoveryMark>[(day: '2026-12-11', kind: 'recaida')];
      final d = cleanDays(ev, DateTime(2026, 12, 11, 8))!;
      expect(d, 0);
      expect(cleanDaysLabel(d), contains('dia 1'));
    });

    test('atravessa a mudança de horário sem perder dia', () {
      final ev = <RecoveryMark>[(day: '2026-10-01', kind: 'inicio')];
      expect(cleanDays(ev, DateTime(2026, 11, 1)), 31);
    });

    test('próximo marco', () {
      expect(nextMilestone(0), 1);
      expect(nextMilestone(7), 14);
      expect(nextMilestone(29), 30);
      expect(nextMilestone(365), isNull);
    });

    test('chave do dia', () {
      expect(dayKey(DateTime(2026, 3, 4)), '2026-03-04');
      expect(parseDayKey('2026-03-04'), DateTime(2026, 3, 4));
    });
  });

  group('check-in', () {
    test('manhã até meio-dia, noite após 19h, nada à tarde', () {
      expect(dueCheckin(DateTime(2026, 12, 11, 7), morningDone: false, eveningDone: false), kCheckinMorning);
      expect(dueCheckin(DateTime(2026, 12, 11, 7), morningDone: true, eveningDone: false), isNull);
      expect(dueCheckin(DateTime(2026, 12, 11, 15), morningDone: false, eveningDone: false), isNull);
      expect(dueCheckin(DateTime(2026, 12, 11, 21), morningDone: false, eveningDone: false), kCheckinEvening);
      expect(dueCheckin(DateTime(2026, 12, 11, 21), morningDone: false, eveningDone: true), isNull);
    });

    test('madrugada ainda é o dia anterior', () {
      expect(checkinDay(DateTime(2026, 12, 11, 1)), DateTime(2026, 12, 10));
      expect(checkinDay(DateTime(2026, 12, 11, 5)), DateTime(2026, 12, 11));
      expect(dueCheckin(DateTime(2026, 12, 11, 1), morningDone: false, eveningDone: false), kCheckinEvening);
    });

    test('resumo usa só a noite e mostra tendência neutra', () {
      final rows = <CheckinScore>[
        (day: '2026-12-01', period: 'noite', mood: 3, energy: 3, anxiety: 4),
        (day: '2026-12-02', period: 'noite', mood: 3, energy: 2, anxiety: 4),
        (day: '2026-12-03', period: 'noite', mood: 4, energy: 3, anxiety: 2),
        (day: '2026-12-04', period: 'noite', mood: 4, energy: 4, anxiety: 2),
        (day: '2026-12-04', period: 'manha', mood: 1, energy: 1, anxiety: 5),
      ];
      final s = summarize(rows);
      expect(s.count, 4);
      expect(s.anxiety, 3);
      expect(s.anxietyTrend, -2);
      expect(anxietyTrendLabel(s.anxietyTrend), contains('mais baixa'));
      expect(anxietyTrendLabel(0.2), contains('estável'));
      expect(summarize(const []).mood, isNull);
    });
  });
}
