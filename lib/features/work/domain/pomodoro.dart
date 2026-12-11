import 'dart:math' as math;

/// Fases do Pomodoro.
enum PomodoroPhase {
  focus('Foco'),
  shortBreak('Pausa curta'),
  longBreak('Pausa longa');

  const PomodoroPhase(this.label);
  final String label;
}

class PomodoroConfig {
  const PomodoroConfig({this.focusMin = 25, this.shortMin = 5, this.longMin = 15, this.cycles = 4});
  final int focusMin;
  final int shortMin;
  final int longMin;

  /// Quantos focos até a pausa longa.
  final int cycles;

  Duration durationOf(PomodoroPhase p) => Duration(
      minutes: switch (p) {
    PomodoroPhase.focus => focusMin,
    PomodoroPhase.shortBreak => shortMin,
    PomodoroPhase.longBreak => longMin,
  });
}

/// Próxima fase depois de terminar [phase]; [completedFocus] já conta o foco que acabou.
PomodoroPhase nextPhase(PomodoroPhase phase, int completedFocus, PomodoroConfig c) {
  if (phase != PomodoroPhase.focus) return PomodoroPhase.focus;
  return completedFocus % c.cycles == 0 ? PomodoroPhase.longBreak : PomodoroPhase.shortBreak;
}

/// XP de um foco concluído: 1 XP a cada 2 minutos (mínimo 1).
int xpForFocus(int minutes) => math.max(1, minutes ~/ 2);
