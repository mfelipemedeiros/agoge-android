import 'package:agoge/features/review/weekly_review.dart';
import 'package:agoge/features/study/domain/spaced_repetition.dart';
import 'package:agoge/features/work/domain/pomodoro.dart';
import 'package:agoge/features/work/domain/weekly_goals.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pomodoro', () {
    const c = PomodoroConfig();
    test('durações', () {
      expect(c.durationOf(PomodoroPhase.focus), const Duration(minutes: 25));
      expect(c.durationOf(PomodoroPhase.shortBreak), const Duration(minutes: 5));
      expect(c.durationOf(PomodoroPhase.longBreak), const Duration(minutes: 15));
    });
    test('pausa longa a cada 4 focos', () {
      expect(nextPhase(PomodoroPhase.focus, 1, c), PomodoroPhase.shortBreak);
      expect(nextPhase(PomodoroPhase.focus, 3, c), PomodoroPhase.shortBreak);
      expect(nextPhase(PomodoroPhase.focus, 4, c), PomodoroPhase.longBreak);
      expect(nextPhase(PomodoroPhase.focus, 8, c), PomodoroPhase.longBreak);
      expect(nextPhase(PomodoroPhase.shortBreak, 1, c), PomodoroPhase.focus);
      expect(nextPhase(PomodoroPhase.longBreak, 4, c), PomodoroPhase.focus);
    });
    test('XP de foco', () {
      expect(xpForFocus(25), 12);
      expect(xpForFocus(1), 1);
      expect(xpForFocus(0), 1);
    });
  });

  group('revisão espaçada', () {
    const fresh = CardState();
    test('errar zera repetições e reduz facilidade (mínimo 1,3)', () {
      final r = review(const CardState(ease: 1.4, intervalDays: 10, repetitions: 4), Grade.again);
      expect(r.repetitions, 0);
      expect(r.intervalDays, 0);
      expect(r.ease, 1.3);
    });
    test('bom: 1 dia, 3 dias, depois cresce pela facilidade', () {
      final a = review(fresh, Grade.good);
      expect(a.intervalDays, 1);
      final b = review(a, Grade.good);
      expect(b.intervalDays, 3);
      final c = review(b, Grade.good);
      expect(c.intervalDays, 8); // 3 * 2,5 = 7,5 → 8
      expect(c.repetitions, 3);
    });
    test('fácil espaça mais que bom e aumenta a facilidade', () {
      final good = review(fresh, Grade.good);
      final easy = review(fresh, Grade.easy);
      expect(easy.intervalDays, greaterThan(good.intervalDays));
      expect(easy.ease, greaterThan(fresh.ease));
    });
    test('difícil nunca passa de bom', () {
      const s = CardState(intervalDays: 10, repetitions: 3);
      expect(review(s, Grade.hard).intervalDays, lessThan(review(s, Grade.good).intervalDays));
    });
    test('intervalo sempre cresce no bom', () {
      var s = fresh;
      var last = 0;
      for (var i = 0; i < 8; i++) {
        s = review(s, Grade.good);
        expect(s.intervalDays, greaterThan(last));
        last = s.intervalDays;
      }
    });
    test('datas de revisão', () {
      final today = DateTime(2026, 12, 9, 15);
      expect(dueDayAfter(today, 0), '2026-12-09');
      expect(dueDayAfter(today, 30), '2027-01-08');
      expect(isDue('2026-12-09', today), isTrue);
      expect(isDue('2026-12-08', today), isTrue);
      expect(isDue('2026-12-10', today), isFalse);
    });
  });

  group('metas semanais', () {
    final now = DateTime(2026, 12, 9, 10); // quarta; semana de seg 7/12 a dom 13/12
    test('soma só a semana atual', () {
      final s = [
        (at: DateTime(2026, 12, 7, 8), minutes: 25), // segunda
        (at: DateTime(2026, 12, 13, 23), minutes: 25), // domingo
        (at: DateTime(2026, 12, 6, 23), minutes: 99), // domingo anterior
        (at: DateTime(2026, 12, 14, 0, 1), minutes: 99), // segunda seguinte
      ];
      expect(minutesThisWeek(s, now), 50);
    });
    test('progresso limitado a 1 e meta zero', () {
      expect(goalProgress(30, 60), 0.5);
      expect(goalProgress(120, 60), 1.0);
      expect(goalProgress(10, 0), 0);
    });
  });

  group('revisão semanal', () {
    test('agrega XP por área e contagens só da semana', () {
      final now = DateTime(2026, 12, 9);
      final r = buildWeeklyReview(
        now: now,
        events: [
          (at: DateTime(2026, 12, 8), areaKey: 'trabalho', xp: 10, kind: 'task'),
          (at: DateTime(2026, 12, 8), areaKey: 'igreja', xp: 10, kind: 'habit'),
          (at: DateTime(2026, 12, 9), areaKey: 'treino', xp: 40, kind: 'workout'),
          (at: DateTime(2026, 12, 9), areaKey: 'trabalho', xp: 15, kind: 'task'),
          (at: DateTime(2026, 11, 20), areaKey: 'trabalho', xp: 99, kind: 'task'),
        ],
        focus: [(at: DateTime(2026, 12, 8), minutes: 25), (at: DateTime(2026, 11, 1), minutes: 50)],
      );
      expect(r.totalXp, 75);
      expect(r.xpByArea, {'trabalho': 25, 'igreja': 10, 'treino': 40});
      expect(r.tasksDone, 2);
      expect(r.habitDays, 1);
      expect(r.workouts, 1);
      expect(r.focusMinutes, 25);
    });
  });
}
