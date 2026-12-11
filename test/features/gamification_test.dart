import 'package:agoge/features/gamification/domain/gamification.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('XP e nível', () {
    test('sem séries não dá XP; com séries soma base + séries + recordes', () {
      expect(xpForSession(completedSets: 0, personalRecords: 3), 0);
      expect(xpForSession(completedSets: 10, personalRecords: 0), 100);
      expect(xpForSession(completedSets: 10, personalRecords: 2), 150);
    });

    test('níveis crescem de forma monotônica e consistente com xpForLevel', () {
      expect(levelForXp(0), 1);
      expect(levelForXp(-50), 1);
      expect(levelForXp(99), 1);
      expect(levelForXp(100), 2);
      expect(levelForXp(399), 2);
      expect(levelForXp(400), 3);
      var prev = 1;
      for (var xp = 0; xp < 5000; xp += 7) {
        final l = levelForXp(xp);
        expect(l, greaterThanOrEqualTo(prev));
        expect(xp, greaterThanOrEqualTo(xpForLevel(l)));
        expect(xp, lessThan(xpForLevel(l + 1)));
        prev = l;
      }
    });

    test('levelProgress fica entre 0 e 1', () {
      expect(levelProgress(0), 0);
      expect(levelProgress(250), closeTo(0.5, 1e-9)); // nível 2: 100..400
      for (var xp = 0; xp < 3000; xp += 13) {
        expect(levelProgress(xp), inInclusiveRange(0.0, 1.0));
      }
    });
  });

  group('sequência semanal', () {
    // 2026-11-09 é segunda-feira.
    final mon = DateTime(2026, 11, 9);

    test('weekStart devolve a segunda-feira', () {
      expect(weekStart(DateTime(2026, 11, 15, 23, 59)), mon); // domingo
      expect(weekStart(mon), mon);
      expect(weekStart(DateTime(2026, 11, 12)), mon);
    });

    test('primeiro treino começa em 1', () {
      expect(nextStreakWeeks(lastWorkoutAt: null, now: mon, current: 0), 1);
    });

    test('mesma semana mantém; semana seguinte soma; salto reinicia', () {
      final last = DateTime(2026, 11, 10);
      expect(nextStreakWeeks(lastWorkoutAt: last, now: DateTime(2026, 11, 14), current: 3), 3);
      expect(nextStreakWeeks(lastWorkoutAt: last, now: DateTime(2026, 11, 16), current: 3), 4);
      expect(nextStreakWeeks(lastWorkoutAt: last, now: DateTime(2026, 11, 23), current: 3), 1);
    });

    test('domingo -> segunda conta como semana seguinte', () {
      expect(
          nextStreakWeeks(
              lastWorkoutAt: DateTime(2026, 11, 15), now: DateTime(2026, 11, 16), current: 1),
          2);
    });

    test('virada de ano', () {
      expect(
          nextStreakWeeks(
              lastWorkoutAt: DateTime(2026, 12, 31), now: DateTime(2027, 1, 4), current: 5),
          6);
    });
  });

  group('recorde pessoal', () {
    test('sem histórico nunca é recorde', () {
      expect(isPersonalRecord(weightKg: 100, reps: 10, previousBest: null), isFalse);
    });
    test('mais carga ou mais reps com mesma carga é recorde', () {
      const prev = (weightKg: 60.0, reps: 10);
      expect(isPersonalRecord(weightKg: 65, reps: 10, previousBest: prev), isTrue);
      expect(isPersonalRecord(weightKg: 60, reps: 11, previousBest: prev), isTrue);
      expect(isPersonalRecord(weightKg: 60, reps: 10, previousBest: prev), isFalse);
      expect(isPersonalRecord(weightKg: 50, reps: 8, previousBest: prev), isFalse);
    });
    test('peso corporal compara repetições', () {
      const prev = (weightKg: 0.0, reps: 12);
      expect(isPersonalRecord(weightKg: 0, reps: 13, previousBest: prev), isTrue);
      expect(isPersonalRecord(weightKg: 0, reps: 12, previousBest: prev), isFalse);
    });
    test('reps inválidas não são recorde', () {
      expect(isPersonalRecord(weightKg: 10, reps: 0, previousBest: (weightKg: 1.0, reps: 1)), isFalse);
    });
  });

  group('conquistas', () {
    AchievementStats stats({int s = 0, int w = 0, int pr = 0, int sets = 0, int l = 1}) =>
        AchievementStats(
            totalSessions: s, streakWeeks: w, totalPersonalRecords: pr, totalSets: sets, level: l);

    test('chaves são únicas', () {
      expect(achievements.map((a) => a.key).toSet().length, achievements.length);
    });
    test('nada desbloqueado sem progresso', () {
      expect(newlyUnlocked(stats(), {}), isEmpty);
    });
    test('não repete as já desbloqueadas', () {
      final first = newlyUnlocked(stats(s: 1), {}).map((a) => a.key);
      expect(first, ['first_workout']);
      expect(newlyUnlocked(stats(s: 1), {'first_workout'}), isEmpty);
    });
    test('vários de uma vez', () {
      final keys = newlyUnlocked(stats(s: 10, w: 4, pr: 1, sets: 100, l: 5), {})
          .map((a) => a.key)
          .toSet();
      expect(keys, containsAll(['first_workout', 'ten_workouts', 'streak_4', 'first_pr', 'hundred_sets', 'level_5']));
      expect(keys, isNot(contains('fifty_workouts')));
    });
  });
}
