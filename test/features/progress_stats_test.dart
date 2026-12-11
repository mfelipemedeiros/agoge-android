import 'package:agoge/features/progress/domain/progress_stats.dart';
import 'package:flutter_test/flutter_test.dart';

SetRecord rec(String session, String ex, DateTime at, double w, int reps, {bool pr = false}) =>
    (sessionId: session, exerciseId: ex, at: at, weightKg: w, reps: reps, isPr: pr);

void main() {
  test('volume ignora peso corporal; 1RM estimado usa Epley', () {
    expect(volumeOf(50, 10), 500);
    expect(volumeOf(0, 15), 0);
    expect(estimatedOneRm(60, 30), 120);
    expect(estimatedOneRm(0, 12), 12);
  });

  test('weeklyVolume devolve N semanas, atual por último, zeros incluídos', () {
    final now = DateTime(2026, 11, 13); // sexta; semana de 09/11
    final sets = [
      rec('a', 'x', DateTime(2026, 11, 10), 50, 10), // 500 (semana atual)
      rec('a', 'x', DateTime(2026, 11, 11), 20, 5), // 100
      rec('b', 'x', DateTime(2026, 11, 2), 40, 10), // 400 (semana anterior)
      rec('c', 'x', DateTime(2026, 1, 1), 99, 99), // fora da janela
    ];
    final w = weeklyVolume(sets, now: now, weeks: 4);
    expect(w.length, 4);
    expect(w.last.weekStart, DateTime(2026, 11, 9));
    expect(w.last.volumeKg, 600);
    expect(w[2].volumeKg, 400);
    expect(w[0].volumeKg + w[1].volumeKg, 0);
  });

  test('exerciseProgress: melhor 1RM por sessão, em ordem cronológica', () {
    final sets = [
      rec('s2', 'x', DateTime(2026, 11, 10), 60, 10),
      rec('s1', 'x', DateTime(2026, 11, 1), 50, 10),
      rec('s1', 'x', DateTime(2026, 11, 1), 55, 10),
      rec('s1', 'y', DateTime(2026, 11, 1), 999, 10), // outro exercício
    ];
    final p = exerciseProgress(sets, 'x');
    expect(p.length, 2);
    expect(p[0].at, DateTime(2026, 11, 1));
    expect(p[0].value, closeTo(55 * (1 + 10 / 30), 1e-9));
    expect(p[1].value, greaterThan(p[0].value));
    expect(exerciseProgress(sets, 'nada'), isEmpty);
  });

  test('totals', () {
    final t = totals([
      rec('a', 'x', DateTime(2026, 11, 1), 10, 10, pr: true),
      rec('a', 'x', DateTime(2026, 11, 1), 10, 10),
      rec('b', 'x', DateTime(2026, 11, 2), 0, 20),
    ]);
    expect((t.sessions, t.sets, t.volumeKg, t.records), (2, 3, 200.0, 1));
    expect(totals([]).sessions, 0);
  });
}
