import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/features/routine/domain/day_plan.dart';
import 'package:flutter_test/flutter_test.dart';

DayBlock block(String title, int start, int end, {int? weekday}) => DayBlock(
      id: title,
      updatedAt: DateTime(2026),
      deletedAt: null,
      areaId: 'area_treino',
      title: title,
      weekday: weekday,
      startMinute: start,
      endMinute: end,
      kind: 'foco',
      action: null,
    );

void main() {
  final wed = DateTime(2026, 12, 9); // quarta (weekday 3)

  test('formatMinutes e duração', () {
    expect(formatMinutes(6 * 60 + 5), '06:05');
    expect(formatDuration(45), '45 min');
    expect(formatDuration(120), '2 h');
    expect(formatDuration(75), '1 h 15 min');
  });

  test('bloco atual e próximo', () {
    final blocks = [
      block('Manhã', 8 * 60, 12 * 60),
      block('Tarde', 14 * 60, 17 * 60),
      block('Treino', 18 * 60, 19 * 60),
    ];
    var r = agoraBlocks(blocks, wed.add(const Duration(hours: 9)));
    expect(r.current!.title, 'Manhã');
    expect(r.next!.title, 'Tarde');
    r = agoraBlocks(blocks, wed.add(const Duration(hours: 13)));
    expect(r.current, isNull);
    expect(r.next!.title, 'Tarde');
    r = agoraBlocks(blocks, wed.add(const Duration(hours: 20)));
    expect(r.current, isNull);
    expect(r.next, isNull);
  });

  test('fim exclusivo e filtro por dia da semana', () {
    final blocks = [block('Só quinta', 8 * 60, 9 * 60, weekday: 4)];
    expect(agoraBlocks(blocks, wed.add(const Duration(hours: 8))).current, isNull);
    final thu = DateTime(2026, 12, 10, 8, 30);
    expect(agoraBlocks(blocks, thu).current!.title, 'Só quinta');
    expect(agoraBlocks(blocks, DateTime(2026, 12, 10, 9)).current, isNull);
  });

  test('bloco que cruza a meia-noite vale à noite e na madrugada seguinte', () {
    final blocks = [block('Dormir', 22 * 60, 6 * 60)];
    expect(agoraBlocks(blocks, DateTime(2026, 12, 9, 23)).current!.title, 'Dormir');
    expect(agoraBlocks(blocks, DateTime(2026, 12, 10, 3)).current!.title, 'Dormir');
    expect(agoraBlocks(blocks, DateTime(2026, 12, 10, 7)).current, isNull);
    // restrito à quarta: madrugada de quinta ainda conta (começou na quarta)
    final wedOnly = [block('Dormir', 22 * 60, 6 * 60, weekday: 3)];
    expect(agoraBlocks(wedOnly, DateTime(2026, 12, 10, 3)).current, isNotNull);
    expect(agoraBlocks(wedOnly, DateTime(2026, 12, 11, 3)).current, isNull);
  });

  test('minutesLeft considera virada do dia', () {
    final b = block('Dormir', 22 * 60, 6 * 60);
    expect(minutesLeft(b, DateTime(2026, 12, 9, 23)), 7 * 60);
    expect(minutesLeft(b, DateTime(2026, 12, 10, 5)), 60);
  });

  test('sequência de dias do hábito', () {
    final days = [DateTime(2026, 12, 7), DateTime(2026, 12, 8), DateTime(2026, 12, 9, 15)];
    expect(habitStreakDays(days, DateTime(2026, 12, 9, 20)), 3);
    // hoje ainda sem marcar: conta até ontem
    expect(habitStreakDays([DateTime(2026, 12, 7), DateTime(2026, 12, 8)], DateTime(2026, 12, 9)), 2);
    expect(habitStreakDays([DateTime(2026, 12, 6)], DateTime(2026, 12, 9)), 0);
  });

  group('spanStartsWithin', () {
    final mon9 = DateTime(2026, 12, 7, 9, 0); // segunda

    test('em vigor agora', () {
      expect(spanStartsWithin(start: 480, end: 720, days: {1, 2, 3, 4, 5}, now: mon9), mon9);
    });
    test('começa em 5 min', () {
      expect(spanStartsWithin(start: 545, end: 720, days: null, now: mon9), DateTime(2026, 12, 7, 9, 5));
    });
    test('mais tarde ou em outro dia: não', () {
      expect(spanStartsWithin(start: 600, end: 720, days: null, now: mon9), isNull);
      expect(spanStartsWithin(start: 480, end: 720, days: {6, 7}, now: mon9), isNull);
    });
    test('atravessa a meia-noite: vale na madrugada do dia seguinte', () {
      // Domingo 22h–6h; segunda 1h ainda está em vigor.
      expect(spanStartsWithin(start: 1320, end: 360, days: {7}, now: DateTime(2026, 12, 7, 1)),
          DateTime(2026, 12, 7, 1));
    });
  });
}
