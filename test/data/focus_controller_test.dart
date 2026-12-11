import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/launcher/launcher_state.dart';
import 'package:agoge/data/providers.dart';
import 'package:agoge/data/work_study_state.dart';
import 'package:agoge/features/launcher/domain/app_mode.dart';
import 'package:agoge/features/work/domain/pomodoro.dart';
import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase db;
  late FakeReminderService reminders;
  late ProviderContainer c;
  var now = DateTime(2026, 12, 9, 10);

  setUp(() async {
    now = DateTime(2026, 12, 9, 10);
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory()));
    reminders = FakeReminderService();
    c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      reminderServiceProvider.overrideWithValue(reminders),
      clockProvider.overrideWithValue(() => now),
    ]);
    await c.read(launcherStateProvider.future);
  });
  tearDown(() async {
    c.dispose();
    await db.close();
  });

  FocusController ctl() => c.read(focusControllerProvider.notifier);
  FocusState st() => c.read(focusControllerProvider);
  AppMode manual() => c.read(launcherStateProvider).value!.manualMode;

  test('começar: liga o modo Foco e agenda o aviso do fim', () async {
    await ctl().start();
    expect(st().active, isTrue);
    expect(st().running, isTrue);
    expect(st().phase, PomodoroPhase.focus);
    expect(st().remaining, const Duration(minutes: 25));
    expect(manual(), AppMode.foco);
    expect(reminders.onceAt[140], now.add(const Duration(minutes: 25)));
    expect(reminders.routes[140], '/foco');
    await ctl().stop();
  });

  test('fim do foco: grava sessão com XP, vai para a pausa e restaura o modo', () async {
    await c.read(launcherStateProvider.notifier).setMode(AppMode.descanso);
    await ctl().start();
    expect(manual(), AppMode.foco);

    now = now.add(const Duration(minutes: 25));
    await ctl().tick();

    expect(st().completedFocus, 1);
    expect(st().phase, PomodoroPhase.shortBreak);
    expect(st().lastXp, 12);
    expect(manual(), AppMode.descanso); // voltou ao modo de antes
    final sessions = await db.select(db.focusSessions).get();
    expect(sessions.single.minutes, 25);
    expect(reminders.onceAt[140], now.add(const Duration(minutes: 5)));

    now = now.add(const Duration(minutes: 5));
    await ctl().tick();
    expect(st().phase, PomodoroPhase.focus);
    expect(manual(), AppMode.foco);
    await ctl().stop();
    expect(manual(), AppMode.descanso);
  });

  test('pausar cancela o aviso e retomar reagenda', () async {
    await ctl().start();
    now = now.add(const Duration(minutes: 10));
    ctl().pause();
    expect(st().running, isFalse);
    expect(st().remaining, const Duration(minutes: 15));
    expect(reminders.onceAt.containsKey(140), isFalse);

    now = now.add(const Duration(minutes: 30)); // pausa longa: o tempo não corre
    ctl().resume();
    expect(st().running, isTrue);
    expect(reminders.onceAt[140], now.add(const Duration(minutes: 15)));
    await ctl().stop();
    expect(reminders.onceAt.containsKey(140), isFalse);
  });

  test('tick antes da hora só atualiza o tempo restante', () async {
    await ctl().start();
    now = now.add(const Duration(minutes: 1));
    await ctl().tick();
    expect(st().remaining, const Duration(minutes: 24));
    expect(await db.select(db.focusSessions).get(), isEmpty);
    await ctl().stop();
  });

  test('4º foco leva à pausa longa e matéria vai para estudos', () async {
    final subject = await c.read(workStudyRepositoryProvider).addSubject('Cálculo');
    await ctl().start(subjectId: subject);
    for (var i = 1; i <= 4; i++) {
      now = now.add(const Duration(minutes: 25));
      await ctl().tick();
      if (i < 4) {
        expect(st().phase, PomodoroPhase.shortBreak);
        now = now.add(const Duration(minutes: 5));
        await ctl().tick();
      }
    }
    expect(st().phase, PomodoroPhase.longBreak);
    expect(st().completedFocus, 4);
    final events = await db.select(db.activityEvents).get();
    expect(events.length, 4);
    expect(events.every((e) => e.kind == 'study'), isTrue);
    await ctl().stop();
  });

  test('pular o foco não grava sessão', () async {
    await ctl().start();
    await ctl().skip();
    expect(st().phase, PomodoroPhase.shortBreak);
    expect(await db.select(db.focusSessions).get(), isEmpty);
    await ctl().stop();
  });
}
