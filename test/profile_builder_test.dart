import 'package:agoge/data/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show BackButton, Key, NavigationBar, Switch, TextField;

import 'support/harness.dart';

Future<void> _goToTab(WidgetTester tester, String label) async {
  await tapAndSettle(
      tester, find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
}

void main() {
  testWidgets('perfil: mostra respostas, edita sem voltar ao onboarding, abre créditos',
      (tester) async {
    final h = await AppHarness.open(tester);
    await _goToTab(tester, 'Perfil');
    expect(find.textContaining('Nível 1 · Recruta'), findsOneWidget);
    expect(find.text('Objetivo: Ganhar massa'), findsOneWidget);
    expect(find.textContaining('3 dias por semana'), findsOneWidget);

    // Editar: continua "onboarded" e volta ao Perfil (não ao gerador/onboarding).
    await tapAndSettle(tester, find.byKey(const Key('edit-profile')));
    expect(find.text('Editar respostas'), findsWidgets);
    await tapAndSettle(tester, find.text('5'));
    await tapAndSettle(tester, find.text('Salvar'));
    expect(find.text('Perfil'), findsWidgets);
    expect(find.textContaining('5 dias por semana'), findsOneWidget);
    expect(find.text('Gerar meu treino'), findsNothing);
    final p = await tester.runAsync(() => h.container.read(profileRepositoryProvider).get());
    expect(p!.onboarded, isTrue);
    expect(p.daysPerWeek, 5);

    // Créditos com a atribuição CC-BY-SA.
    await tapAndSettle(tester, find.byKey(const Key('open-credits')));
    expect(find.textContaining('CC-BY-SA'), findsOneWidget);
    expect(find.textContaining('wger'), findsWidgets);
    await tapAndSettle(tester, find.byType(BackButton));
    await h.close(tester);
  });

  testWidgets('perfil: lembretes ligam/desligam, agendam pelos dias de treino e tratam permissão negada',
      (tester) async {
    final h = await AppHarness.open(tester);
    await _goToTab(tester, 'Perfil');

    await tapAndSettle(tester, find.byKey(const Key('reminders-switch')));
    expect(h.reminders.scheduledWeekdays, [1, 3, 5]); // perfil: 3 dias/semana
    expect((h.reminders.hour, h.reminders.minute), (18, 0));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(await tester.runAsync(() => h.container.read(settingsRepositoryProvider).get('reminders_enabled')), '1');

    await tapAndSettle(tester, find.byKey(const Key('reminders-switch')));
    expect(h.reminders.cancelCount, 1);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    // Permissão negada: não liga e avisa.
    h.reminders
      ..permission = false
      ..scheduledWeekdays = null;
    await tapAndSettle(tester, find.byKey(const Key('reminders-switch')));
    expect(h.reminders.scheduledWeekdays, isNull);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(find.textContaining('Permissão de notificações negada'), findsOneWidget);
    await h.close(tester);
  });

  testWidgets('perfil: editar dias por semana reagenda lembretes ligados', (tester) async {
    final h = await AppHarness.open(tester);
    await _goToTab(tester, 'Perfil');
    await tapAndSettle(tester, find.byKey(const Key('reminders-switch')));
    expect(h.reminders.scheduledWeekdays, [1, 3, 5]);

    await tapAndSettle(tester, find.byKey(const Key('edit-profile')));
    await tapAndSettle(tester, find.text('5'));
    await tapAndSettle(tester, find.text('Salvar'));
    expect(h.reminders.scheduledWeekdays, [1, 2, 3, 4, 5]);
    await h.close(tester);
  });

  testWidgets('treinos: missões e treinos prontos importam sem trocar o plano ativo',
      (tester) async {
    final h = await AppHarness.open(tester);
    expect(find.text('Missões da semana'), findsOneWidget);
    expect(find.text('0/3'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('new-workout')));
    await tapAndSettle(tester, find.byKey(const Key('opt-templates')));
    await tapAndSettle(tester, find.byKey(const Key('tpl-abc')));

    final plans = await tester.runAsync(
        () => h.container.read(planRepositoryProvider).watchPlans().first);
    expect(plans!.length, 2);
    expect(plans.where((p) => p.isActive).length, 1);
    expect(plans.singleWhere((p) => p.isActive).id, h.planId);
    expect(find.text('ABC Hipertrofia'), findsWidgets); // abriu o detalhe
    await h.close(tester);
  });

  testWidgets('builder: do zero, adicionar exercício, reordenar, editar e remover',
      (tester) async {
    final h = await AppHarness.open(tester);
    await tapAndSettle(tester, find.byKey(const Key('new-workout')));
    await tapAndSettle(tester, find.byKey(const Key('opt-scratch')));
    expect(find.text('Meu treino'), findsWidgets);
    expect(find.text('Nenhum exercício neste dia.'), findsOneWidget);

    Future<void> add(String name) async {
      await tapAndSettle(tester, find.byKey(const Key('add-exercise-Treino A')));
      await tester.enterText(find.byKey(const Key('picker-search')), name);
      await settle(tester);
      await tapAndSettle(
          tester,
          find
              .byWidgetPredicate((w) => w.key.toString().startsWith("[<'pick-"))
              .first);
    }

    await add('agachamento');
    await add('supino');
    final rows = tester.widgetList(find.byWidgetPredicate(
        (w) => w.key is Key && (w.key.toString()).contains("'row-"))).toList();
    expect(rows.length, 2);
    final first = rows[0].key.toString();
    final second = rows[1].key.toString();

    // Subir o segundo troca a ordem.
    final secondName = RegExp(r"row-(.*)'").firstMatch(second)!.group(1)!;
    final firstName = RegExp(r"row-(.*)'").firstMatch(first)!.group(1)!;
    await tapAndSettle(tester, find.byKey(Key('up-$secondName')));
    final after = tester.widgetList(find.byWidgetPredicate(
        (w) => w.key is Key && (w.key.toString()).contains("'row-"))).toList();
    expect(after[0].key.toString(), second);
    expect(after[1].key.toString(), first);

    // Editar parâmetros, com validação.
    await tapAndSettle(tester, find.byKey(Key('row-$secondName')));
    await tester.enterText(find.byKey(const Key('p-min')), '12');
    await tester.enterText(find.byKey(const Key('p-max')), '8');
    await tapAndSettle(tester, find.byKey(const Key('p-save')));
    expect(find.textContaining('Confira os valores'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('p-sets')), '5');
    await tester.enterText(find.byKey(const Key('p-min')), '5');
    await tester.enterText(find.byKey(const Key('p-max')), '5');
    await tester.enterText(find.byKey(const Key('p-weight')), '82,5');
    await tapAndSettle(tester, find.byKey(const Key('p-save')));
    expect(find.textContaining('5×5-5'), findsOneWidget);
    expect(find.textContaining('82.5 kg'), findsOneWidget);

    // Remover.
    await tapAndSettle(tester, find.byKey(Key('remove-$firstName')));
    expect(find.byKey(Key('row-$firstName')), findsNothing);
    expect(find.byKey(Key('row-$secondName')), findsOneWidget);

    // Renomear o treino.
    await tapAndSettle(tester, find.byKey(const Key('rename-plan')));
    await tester.enterText(find.byKey(const Key('text-dialog-field')), 'Peito e pernas');
    await tapAndSettle(tester, find.byKey(const Key('text-dialog-ok')));
    expect(find.text('Peito e pernas'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    // Renomear o dia e voltar: a lista de Treinos não pode mostrar o nome antigo.
    await tapAndSettle(tester, find.byTooltip('Renomear dia'));
    await tester.enterText(find.byKey(const Key('text-dialog-field')), 'Peito');
    await tapAndSettle(tester, find.byKey(const Key('text-dialog-ok')));
    await tapAndSettle(tester, find.byType(BackButton));
    expect(find.textContaining('Peito'), findsWidgets);
    expect(find.text('Treino A'), findsNothing);
    await h.close(tester);
  });
}
