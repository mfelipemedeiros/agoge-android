import '../gamification/domain/gamification.dart' show weekStart;

/// Resumo da semana (serviço puro).
class WeeklyReview {
  const WeeklyReview({
    required this.xpByArea,
    required this.totalXp,
    required this.focusMinutes,
    required this.tasksDone,
    required this.habitDays,
    required this.workouts,
  });
  final Map<String, int> xpByArea;
  final int totalXp;
  final int focusMinutes;
  final int tasksDone;
  final int habitDays;
  final int workouts;
}

/// Monta o resumo da semana de [now] (segunda a domingo).
WeeklyReview buildWeeklyReview({
  required DateTime now,
  required Iterable<({DateTime at, String areaKey, int xp, String kind})> events,
  required Iterable<({DateTime at, int minutes})> focus,
}) {
  final start = weekStart(now);
  final end = DateTime(start.year, start.month, start.day + 7);
  bool inWeek(DateTime d) {
    final l = d.toLocal();
    return !l.isBefore(start) && l.isBefore(end);
  }

  final byArea = <String, int>{};
  var total = 0, tasks = 0, habits = 0, workouts = 0;
  for (final e in events.where((e) => inWeek(e.at))) {
    byArea[e.areaKey] = (byArea[e.areaKey] ?? 0) + e.xp;
    total += e.xp;
    switch (e.kind) {
      case 'task':
        tasks++;
      case 'habit':
        habits++;
      case 'workout':
        workouts++;
    }
  }
  final minutes = focus.where((f) => inWeek(f.at)).fold<int>(0, (a, f) => a + f.minutes);
  return WeeklyReview(
    xpByArea: byArea,
    totalXp: total,
    focusMinutes: minutes,
    tasksDone: tasks,
    habitDays: habits,
    workouts: workouts,
  );
}

/// Perguntas da reflexão semanal.
const reviewPrompts = <String>[
  'O que deu certo esta semana?',
  'O que atrapalhou o meu foco?',
  'Qual é a prioridade da próxima semana?',
];
