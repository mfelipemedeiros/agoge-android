import 'package:agoge/data/launcher/launcher_state.dart';
import 'package:agoge/data/providers.dart';
import 'package:agoge/features/launcher/domain/app_mode.dart';
import 'package:agoge/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show FocusManager, Key, Scrollable;

import '../support/harness.dart';

Future<void> go(WidgetTester tester, AppHarness h, String path) async {
  h.container.read(appRouterProvider).go(path);
  await settle(tester);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(Key(key));
  await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
  await tester.runAsync(() => Scrollable.ensureVisible(tester.element(f), alignment: 0.5));
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

void main() {
  testWidgets('check-in da manhã pelo cartão: prioridades viram tarefas importantes', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/inicio',
        clock: () => DateTime(2026, 12, 11, 8));
    expect(find.byKey(const Key('checkin-card')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('checkin-card')));
    await tester.enterText(find.byKey(const Key('checkin-p0')), 'Entregar relatório');
    await tester.enterText(find.byKey(const Key('checkin-p1')), 'Ligar para minha mãe');
    await tester.enterText(find.byKey(const Key('checkin-intention')), 'Paciência');
    await tapAndSettle(tester, find.byKey(const Key('checkin-save')));

    final tasks = await act(tester, () => h.db.select(h.db.tasks).get());
    expect(tasks.map((t) => t.title), containsAll(['Entregar relatório', 'Ligar para minha mãe']));
    expect(tasks.where((t) => t.title == 'Entregar relatório').single.priority, 1);
    final c = await act(tester, () => h.db.select(h.db.dailyCheckins).getSingle());
    expect((c.period, c.intention, c.day), ('manha', 'Paciência', '2026-12-11'));
    // Feito: o cartão some da tela inicial.
    expect(find.byKey(const Key('checkin-card')), findsNothing);

    // Reabrir não duplica as tarefas.
    await go(tester, h, '/checkin/manha');
    await tapAndSettle(tester, find.byKey(const Key('checkin-save')));
    expect(await act(tester, () => h.db.select(h.db.tasks).get()), hasLength(tasks.length));
    await h.close(tester);
  });

  testWidgets('check-in da noite com ansiedade e preocupações aparece na revisão', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/inicio',
        clock: () => DateTime(2026, 12, 11, 21));
    expect(find.byKey(const Key('checkin-card')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('checkin-card')));
    await tester.enterText(find.byKey(const Key('checkin-wins')), 'Treinei');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(tester);
    await tapKey(tester, 'checkin-mood-4');
    await tapKey(tester, 'checkin-anxiety-2');
    await tester.enterText(find.byKey(const Key('checkin-worries')), 'Prova de sexta');
    await tapAndSettle(tester, find.byKey(const Key('checkin-save')));
    final c = await act(tester, () => h.db.select(h.db.dailyCheckins).getSingle());
    expect((c.period, c.mood, c.anxiety, c.worries), ('noite', 4, 2, 'Prova de sexta'));

    await go(tester, h, '/revisao');
    await tester.scrollUntilVisible(find.byKey(const Key('review-checkins')), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('ansiedade 2,0'), findsOneWidget);
    await h.close(tester);
  });

  testWidgets('SOS: passo a passo, Foco e recomeço contado só com o contador ligado', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/inicio',
        clock: () => DateTime(2026, 12, 11, 15));
    // Contador ligado nos Ajustes.
    await go(tester, h, '/ajustes');
    await tapKey(tester, 'settings-clean-days');
    await go(tester, h, '/inicio');
    expect(find.byKey(const Key('clean-days-card')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('open-sos')));
    expect(find.text('Respire'), findsOneWidget);
    expect(find.byKey(const Key('sos-days')), findsOneWidget);
    await tapKey(tester, 'sos-focus');
    expect(h.container.read(launcherStateProvider).value!.manualMode, AppMode.foco);
    expect(h.container.read(launcherStateProvider).value!.modeUntil, DateTime(2026, 12, 11, 15, 30));
    expect(find.text('Modo Foco ligado até 15:30'), findsOneWidget);
    // Vencido, volta ao Normal.
    await act(tester, () => h.container.read(launcherStateProvider.notifier).expireMode(DateTime(2026, 12, 11, 15, 31)));
    expect(h.container.read(launcherStateProvider).value!.manualMode, AppMode.normal);
    expect(h.container.read(launcherStateProvider).value!.modeUntil, isNull);

    await tapKey(tester, 'sos-next'); // respiração
    for (var i = 0; i < 4; i++) {
      await tapKey(tester, 'sos-ground-next');
    }
    await tapKey(tester, 'sos-next'); // aterramento
    await tapKey(tester, 'sos-next'); // oração
    await tapKey(tester, 'sos-action-2');
    await tapKey(tester, 'sos-next'); // ações
    await tapKey(tester, 'sos-fell');
    expect(find.byKey(const Key('sos-result')), findsOneWidget);

    final ev = await act(tester, () => h.db.select(h.db.recoveryEvents).get());
    expect(ev.map((e) => e.kind), containsAll(['inicio', 'recaida']));
    expect(h.container.read(recoveryEventsProvider).value, hasLength(2));
    await h.close(tester);
  });

  testWidgets('desligar o contador pede confirmação e apaga o histórico', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/ajustes',
        clock: () => DateTime(2026, 12, 11, 15));
    await tapKey(tester, 'settings-checkin-reminders');
    expect(h.reminders.scheduledAt.keys, containsAll([120, 121]));
    expect(h.reminders.wellbeingIds, {120, 121}); // canal silencioso, não o da Igreja
    // Tocar na notificação abre o check-in certo.
    expect(h.reminders.routes[120], '/checkin/manha');
    expect(h.reminders.routes[121], '/checkin/noite');
    await tapKey(tester, 'settings-clean-days');
    await tapKey(tester, 'settings-clean-days');
    await tapAndSettle(tester, find.byKey(const Key('clean-days-off-ok')));
    final live = await act(tester,
        () => (h.db.select(h.db.recoveryEvents)..where((e) => e.deletedAt.isNull())).get());
    expect(live, isEmpty);
    await h.close(tester);
  });

  testWidgets('rotina para dormir: marcar, editar e o progresso fica salvo no dia', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/inicio',
        clock: () => DateTime(2026, 12, 11, 21));
    await tapAndSettle(tester, find.byKey(const Key('checkin-card-routine')));
    expect(find.text('Rotina para dormir'), findsOneWidget);
    expect(find.text('0 de 5'), findsOneWidget);
    await tapKey(tester, 'routine-step-0');
    expect(find.text('1 de 5'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('routine-edit')));
    await tapKey(tester, 'routine-remove-4');
    await tapKey(tester, 'routine-add-step');
    await tester.enterText(find.byKey(const Key('routine-step-text')), 'Ler um livro');
    await tapAndSettle(tester, find.byKey(const Key('routine-step-ok')));
    await tapAndSettle(tester, find.byKey(const Key('routine-edit')));
    expect(find.text('Ler um livro'), findsOneWidget);

    // Reabrir: passos e progresso do dia mantidos.
    await go(tester, h, '/inicio');
    await go(tester, h, '/rotina/noite');
    expect(find.text('1 de 5'), findsOneWidget);
    expect(find.text('Ler um livro'), findsOneWidget);
    expect(find.text('Luz baixa, sem telas'), findsNothing);
    await h.close(tester);
  });
}
