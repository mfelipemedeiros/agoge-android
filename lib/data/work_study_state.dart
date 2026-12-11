import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/gamification/domain/gamification.dart' show weekStart;
import '../features/launcher/domain/app_mode.dart';
import '../features/work/domain/pomodoro.dart';
import 'launcher/launcher_state.dart';
import 'providers.dart';
import 'repositories/work_study_repository.dart';

final workStudyRepositoryProvider = Provider((ref) =>
    WorkStudyRepository(ref.watch(databaseProvider), ref.watch(activityRepositoryProvider),
        clock: ref.watch(clockProvider)));

final projectsProvider =
    StreamProvider((ref) => ref.watch(workStudyRepositoryProvider).watchProjects());
final subjectsProvider =
    StreamProvider((ref) => ref.watch(workStudyRepositoryProvider).watchSubjects());
final flashcardsProvider =
    StreamProvider((ref) => ref.watch(workStudyRepositoryProvider).watchCards());

/// Sessões das últimas semanas (para metas semanais).
final focusSessionsProvider = StreamProvider((ref) {
  final since = weekStart(ref.watch(clockProvider)()).subtract(const Duration(days: 7));
  return ref.watch(workStudyRepositoryProvider).watchSessions(since: since);
});

const _kWorkGoal = 'work_weekly_goal_min';

/// Meta semanal de foco no trabalho (minutos).
class WorkGoalNotifier extends AsyncNotifier<int> {
  @override
  Future<int> build() async =>
      int.tryParse(await ref.read(settingsRepositoryProvider).get(_kWorkGoal) ?? '') ?? 600;

  Future<void> set(int minutes) async {
    await ref.read(settingsRepositoryProvider).set(_kWorkGoal, '$minutes');
    state = AsyncData(minutes);
  }
}

final workGoalProvider = AsyncNotifierProvider<WorkGoalNotifier, int>(WorkGoalNotifier.new);

/// Estado do Pomodoro em andamento.
class FocusState {
  const FocusState({
    this.phase = PomodoroPhase.focus,
    this.active = false,
    this.running = false,
    this.remaining = Duration.zero,
    this.completedFocus = 0,
    this.subjectId,
    this.taskId,
    this.lastXp,
  });
  final PomodoroPhase phase;
  final bool active;
  final bool running;
  final Duration remaining;
  final int completedFocus;
  final String? subjectId;
  final String? taskId;
  final int? lastXp;

  FocusState copyWith({
    PomodoroPhase? phase,
    bool? active,
    bool? running,
    Duration? remaining,
    int? completedFocus,
    int? lastXp,
  }) =>
      FocusState(
        phase: phase ?? this.phase,
        active: active ?? this.active,
        running: running ?? this.running,
        remaining: remaining ?? this.remaining,
        completedFocus: completedFocus ?? this.completedFocus,
        subjectId: subjectId,
        taskId: taskId,
        lastXp: lastXp ?? this.lastXp,
      );
}

/// Pomodoro integrado ao modo Foco: durante o foco liga o modo Foco (bloqueios)
/// e restaura o modo anterior nas pausas e ao parar.
class FocusController extends Notifier<FocusState> {
  static const config = PomodoroConfig();
  Timer? _timer;
  DateTime? _endsAt;
  DateTime? _startedAt;
  AppMode? _previousMode;

  @override
  FocusState build() {
    ref.onDispose(() => _timer?.cancel());
    return const FocusState();
  }

  DateTime _now() => ref.read(clockProvider)();

  // 120/121 são do check-in: o fim do foco usa outro id.
  static const _notifId = 140;

  Future<void> _notifyAt(DateTime endsAt, PomodoroPhase phase) async {
    final rem = ref.read(reminderServiceProvider);
    await rem.scheduleOnce(
      id: _notifId,
      title: phase == PomodoroPhase.focus ? 'Foco concluído' : 'Pausa terminou',
      body: phase == PomodoroPhase.focus ? 'Hora de uma pausa.' : 'Vamos voltar ao foco?',
      when: endsAt,
      route: '/foco',
    );
  }

  Future<void> start({String? subjectId, String? taskId}) async {
    await ref.read(reminderServiceProvider).requestPermission();
    state = FocusState(subjectId: subjectId, taskId: taskId, active: true);
    await _begin(PomodoroPhase.focus);
  }

  Future<void> _begin(PomodoroPhase phase) async {
    final d = config.durationOf(phase);
    _startedAt = _now();
    _endsAt = _startedAt!.add(d);
    state = state.copyWith(phase: phase, running: true, remaining: d);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    await _notifyAt(_endsAt!, phase);
    await _applyMode(phase == PomodoroPhase.focus);
  }

  Future<void> _applyMode(bool focusing) async {
    final launcher = ref.read(launcherStateProvider.notifier);
    if (focusing) {
      _previousMode ??= ref.read(launcherStateProvider).value?.manualMode ?? AppMode.normal;
      await launcher.setMode(AppMode.foco);
    } else if (_previousMode != null) {
      await launcher.setMode(_previousMode!);
      _previousMode = null;
    }
  }

  void pause() {
    if (!state.running || _endsAt == null) return;
    _timer?.cancel();
    ref.read(reminderServiceProvider).cancel(_notifId);
    state = state.copyWith(running: false, remaining: _endsAt!.difference(_now()));
  }

  void resume() {
    if (state.running || !state.active) return;
    _endsAt = _now().add(state.remaining);
    _notifyAt(_endsAt!, state.phase);
    state = state.copyWith(running: true);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  /// Chamado a cada segundo; também ao voltar do segundo plano.
  Future<void> tick() async {
    if (!state.running || _endsAt == null) return;
    final left = _endsAt!.difference(_now());
    if (left > Duration.zero) {
      state = state.copyWith(remaining: left);
      return;
    }
    _timer?.cancel();
    if (state.phase == PomodoroPhase.focus) {
      final done = state.completedFocus + 1;
      final res = await ref.read(workStudyRepositoryProvider).recordSession(
            minutes: config.focusMin,
            startedAt: _startedAt ?? _now(),
            subjectId: state.subjectId,
            taskId: state.taskId,
          );
      state = state.copyWith(completedFocus: done, lastXp: res?.xp);
      await _begin(nextPhase(PomodoroPhase.focus, done, config));
    } else {
      await _begin(PomodoroPhase.focus);
    }
  }

  /// Pula a pausa (ou encerra o foco sem registrar).
  Future<void> skip() async {
    if (!state.active) return;
    await _begin(state.phase == PomodoroPhase.focus
        ? nextPhase(PomodoroPhase.focus, state.completedFocus + 1, config)
        : PomodoroPhase.focus);
  }

  Future<void> stop() async {
    _timer?.cancel();
    _endsAt = null;
    await ref.read(reminderServiceProvider).cancel(_notifId);
    state = const FocusState();
    await _applyMode(false);
  }
}

final focusControllerProvider = NotifierProvider<FocusController, FocusState>(FocusController.new);
