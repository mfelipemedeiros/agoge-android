import 'package:agoge/data/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Key, ListView, NavigationBar, Offset;

import '../support/harness.dart';

/// A lista só constrói o que está visível: volta ao topo para ver o cabeçalho.
Future<void> scrollToTop(WidgetTester tester) async {
  await tester.drag(find.byType(ListView).first, const Offset(0, 2000));
  await settle(tester);
}

void main() {
  // Quarta-feira, 10:00.
  DateTime clock() => DateTime(2026, 12, 9, 10);

  testWidgets('Hoje: rotina modelo mostra o bloco atual e o próximo', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje', clock: clock);
    expect(find.text('quarta-feira, 9 de dezembro'), findsOneWidget);
    expect(find.text('Monte sua rotina'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('apply-template')));
    expect(find.text('Trabalho focado'), findsOneWidget); // 08:00–12:00
    expect(find.textContaining('até 12:00 · faltam 2 h'), findsOneWidget);
    expect(find.textContaining('Depois: Angelus às 12:00'), findsOneWidget);
    await h.close(tester);
  });

  testWidgets('captura rápida: tarefa na área, concluir rende XP', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje', clock: clock);
    expect(find.text('Nv 1 · 0 XP'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('quick-capture-fab')));
    await tester.enterText(find.byKey(const Key('quick-field')), 'Enviar relatório');
    await tapAndSettle(tester, find.byKey(const Key('target-trabalho')));
    await tapAndSettle(tester, find.byKey(const Key('quick-save')));
    expect(find.text('Enviar relatório'), findsOneWidget);

    final task = (await act(tester, () => h.db.select(h.db.tasks).getSingle()));
    expect(task.areaId, 'area_trabalho');
    await tapAndSettle(tester, find.byKey(Key('task-check-${task.id}')));
    expect(find.text('Enviar relatório'), findsNothing);
    await scrollToTop(tester);
    expect(find.text('Nv 1 · 10 XP'), findsOneWidget);
    await h.close(tester);
  });

  testWidgets('captura rápida na caixa de entrada vira tarefa', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje', clock: clock);
    await tapAndSettle(tester, find.byKey(const Key('quick-capture-fab')));
    await tester.enterText(find.byKey(const Key('quick-field')), 'Comprar velas');
    await tapAndSettle(tester, find.byKey(const Key('quick-save')));
    expect(find.text('CAIXA DE ENTRADA (1)'), findsOneWidget);
    expect(find.text('Comprar velas'), findsOneWidget);

    final item = await act(tester, () => h.db.select(h.db.inboxItems).getSingle());
    await tapAndSettle(tester, find.byKey(Key('inbox-menu-${item.id}')));
    await tapAndSettle(tester, find.text('Virar tarefa em Igreja'));
    expect(find.textContaining('CAIXA DE ENTRADA'), findsNothing);
    expect(find.text('Comprar velas'), findsOneWidget); // agora em Tarefas
    await h.close(tester);
  });

  testWidgets('hábito: marcar rende XP e mostra progresso da semana', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje', clock: clock);
    final id = await act(tester, () => h.container
        .read(routineRepositoryProvider)
        .addHabit(areaKey: 'igreja', title: 'Rezar o terço', targetPerWeek: 5, xp: 10));
    expect(find.text('Rezar o terço'), findsOneWidget);
    expect(find.text('0/5 na semana'), findsOneWidget);

    await tapAndSettle(tester, find.byKey(Key('habit-$id')));
    expect(find.text('1/5 na semana'), findsOneWidget);
    await scrollToTop(tester);
    expect(find.text('Nv 1 · 10 XP'), findsOneWidget);
    await h.close(tester);
  });

  testWidgets('aba Treinos continua acessível pela barra', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje', clock: clock);
    await tapAndSettle(
        tester, find.descendant(of: find.byType(NavigationBar), matching: find.text('Treinos')));
    expect(find.text('Nenhum treino ainda. Gere o seu!'), findsOneWidget);
    await h.close(tester);
  });

  testWidgets('boas-vindas sem Treino conclui o onboarding e abre Hoje', (tester) async {
    final h = await AppHarness.open(tester, withPlan: false, withProfile: false, clock: clock);
    expect(find.text('Quais áreas você quer acompanhar?'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('area-treino'))); // desmarca Treino
    await tapAndSettle(tester, find.byKey(const Key('welcome-continue')));

    expect(find.byKey(const Key('agora-card')), findsOneWidget);
    final areas = await act(tester, () => h.db.select(h.db.areas).get());
    expect({for (final a in areas) a.key: a.enabled},
        {'treino': false, 'trabalho': true, 'estudos': true, 'igreja': true, 'hobby': true});
    final habits = await act(tester, () => h.db.select(h.db.habits).get());
    expect(habits.map((x) => x.templateKey), containsAll(['oracao_manha', 'terco', 'leitura']));
    final profile = await act(tester, () => h.db.select(h.db.profiles).getSingle());
    expect(profile.onboarded, isTrue);
    await h.close(tester);
  });
}
