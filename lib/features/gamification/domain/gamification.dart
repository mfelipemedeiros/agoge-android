import 'dart:math' as math;

/// Regras de gamificação como funções puras (testáveis, sem I/O).

/// XP de uma sessão: base por concluir + séries + bônus por recorde.
int xpForSession({required int completedSets, required int personalRecords}) {
  if (completedSets <= 0) return 0;
  return 50 + completedSets * 5 + personalRecords * 25;
}

/// XP de uma tarefa concluída (alta prioridade vale mais).
int xpForTask({required int priority}) => priority > 0 ? 15 : 10;

/// XP de um dia de hábito cumprido (definido por hábito).
int xpForHabit(int habitXp) => habitXp < 1 ? 1 : habitXp;

/// Nível a partir do XP total: nível 1 em 0 XP, nível n a partir de
/// 100·(n-1)² XP (1→0, 2→100, 3→400, 4→900...).
int levelForXp(int xp) => math.sqrt(math.max(0, xp) / 100).floor() + 1;

/// Título do nível: Recruta (1-2) → Hoplita (3-5) → Espartano (6-9) → Rei (10+).
String levelTitle(int level) {
  if (level >= 10) return 'Rei';
  if (level >= 6) return 'Espartano';
  if (level >= 3) return 'Hoplita';
  return 'Recruta';
}

/// XP total necessário para alcançar [level].
int xpForLevel(int level) => 100 * (level - 1) * (level - 1);

/// Progresso (0..1) dentro do nível atual.
double levelProgress(int xp) {
  final level = levelForXp(xp);
  final from = xpForLevel(level);
  final to = xpForLevel(level + 1);
  return ((xp - from) / (to - from)).clamp(0.0, 1.0);
}

/// Segunda-feira (00:00, data local) da semana de [d].
DateTime weekStart(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return DateTime(day.year, day.month, day.day - (day.weekday - 1));
}

/// Sequência semanal: contam semanas consecutivas com ao menos um treino.
/// - mesma semana do último treino: mantém;
/// - semana imediatamente seguinte: +1;
/// - qualquer outro caso (ou primeiro treino): recomeça em 1.
int nextStreakWeeks({
  required DateTime? lastWorkoutAt,
  required DateTime now,
  required int current,
}) {
  if (lastWorkoutAt == null) return 1;
  final weeks = weekStart(now).difference(weekStart(lastWorkoutAt)).inDays ~/ 7;
  if (weeks <= 0) return math.max(current, 1);
  if (weeks == 1) return current + 1;
  return 1;
}

/// Recorde pessoal: compara 1RM estimado (Epley) com o melhor anterior; sem
/// carga (peso corporal) compara repetições. Sem histórico não é recorde.
bool isPersonalRecord({
  required double weightKg,
  required int reps,
  required ({double weightKg, int reps})? previousBest,
}) {
  if (previousBest == null || reps <= 0) return false;
  return _score(weightKg, reps) > _score(previousBest.weightKg, previousBest.reps);
}

double _score(double w, int reps) => w > 0 ? w * (1 + reps / 30) : reps.toDouble();

class Achievement {
  const Achievement(this.key, this.title, this.description, this._test);
  final String key;
  final String title;
  final String description;
  final bool Function(AchievementStats) _test;
  bool earned(AchievementStats s) => _test(s);
}

class AchievementStats {
  const AchievementStats({
    required this.totalSessions,
    required this.streakWeeks,
    required this.totalPersonalRecords,
    required this.totalSets,
    required this.level,
  });
  final int totalSessions;
  final int streakWeeks;
  final int totalPersonalRecords;
  final int totalSets;
  final int level;
}

final achievements = <Achievement>[
  Achievement('first_workout', 'Primeiro treino', 'Conclua seu primeiro treino.',
      (s) => s.totalSessions >= 1),
  Achievement('ten_workouts', 'Constância', 'Conclua 10 treinos.',
      (s) => s.totalSessions >= 10),
  Achievement('fifty_workouts', 'Veterano', 'Conclua 50 treinos.',
      (s) => s.totalSessions >= 50),
  Achievement('streak_4', 'Mês de ferro', '4 semanas seguidas treinando.',
      (s) => s.streakWeeks >= 4),
  Achievement('first_pr', 'Quebrando limites', 'Bata seu primeiro recorde.',
      (s) => s.totalPersonalRecords >= 1),
  Achievement('hundred_sets', 'Cem séries', 'Complete 100 séries.',
      (s) => s.totalSets >= 100),
  Achievement('level_5', 'Nível 5', 'Alcance o nível 5.', (s) => s.level >= 5),
];

/// Conquistas merecidas por [stats] e ainda não desbloqueadas.
List<Achievement> newlyUnlocked(AchievementStats stats, Set<String> already) =>
    [for (final a in achievements) if (!already.contains(a.key) && a.earned(stats)) a];

/// Missão semanal com progresso (atual/meta).
class Mission {
  const Mission(this.key, this.title, this.current, this.goal);
  final String key;
  final String title;
  final int current;
  final int goal;
  bool get done => current >= goal;
  double get progress => (current / goal).clamp(0.0, 1.0);
}

/// Missões de rotina da semana de [now]: tarefas concluídas e hábitos cumpridos.
List<Mission> routineMissions({
  required DateTime now,
  required Iterable<DateTime> taskCompletions,
  required Iterable<DateTime> habitDays,
}) {
  final start = weekStart(now);
  final end = DateTime(start.year, start.month, start.day + 7);
  int inWeek(Iterable<DateTime> ds) => ds.where((d) {
        final l = d.toLocal();
        return !l.isBefore(start) && l.isBefore(end);
      }).length;
  return [
    Mission('week_tasks', 'Conclua 10 tarefas', inWeek(taskCompletions), 10),
    Mission('week_habits', 'Cumpra 15 hábitos', inWeek(habitDays), 15),
  ];
}

/// Missões da semana de [now] (segunda a domingo, data local), calculadas
/// a partir de treinos, séries e recordes já concluídos.
List<Mission> weeklyMissions({
  required DateTime now,
  required List<DateTime> sessionDates,
  required List<({DateTime at, bool isPr})> sets,
}) {
  final start = weekStart(now);
  final end = DateTime(start.year, start.month, start.day + 7);
  bool inWeek(DateTime d) {
    final l = d.toLocal();
    return !l.isBefore(start) && l.isBefore(end);
  }

  final workouts = sessionDates.where(inWeek).length;
  final weekSets = sets.where((s) => inWeek(s.at)).toList();
  return [
    Mission('week_workouts', 'Treine 3 vezes', workouts, 3),
    Mission('week_sets', 'Complete 30 séries', weekSets.length, 30),
    Mission('week_pr', 'Bata 1 recorde pessoal',
        weekSets.where((s) => s.isPr).length, 1),
  ];
}
