import 'package:agoge/data/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show BackButton, Key, ListTile, NavigationBar, TextField;

import 'support/harness.dart';

Future<void> _goToTab(WidgetTester tester, String label) async {
  await tapAndSettle(
      tester, find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
}

void main() {
  testWidgets('biblioteca: busca, filtro, detalhe e exercício personalizado', (tester) async {
    final h = await AppHarness.open(tester);
    await _goToTab(tester, 'Exercícios');
    expect(find.byKey(const Key('search')), findsOneWidget);
    final total = tester.widgetList(find.byType(ListTile)).length;
    expect(total, greaterThan(0));

    // Busca sem acento.
    await tester.enterText(find.byKey(const Key('search')), 'agachamento');
    await settle(tester);
    expect(find.textContaining('Agachamento'), findsWidgets);
    expect(tester.widgetList(find.byType(ListTile)).length, lessThan(total));

    // Sem resultado.
    await tester.enterText(find.byKey(const Key('search')), 'zzzxyz');
    await settle(tester);
    expect(find.text('Nenhum exercício encontrado.'), findsOneWidget);

    // Filtro por músculo (limpa a busca).
    await tester.enterText(find.byKey(const Key('search')), '');
    await tapAndSettle(tester, find.byKey(const Key('muscle-peito')));
    expect(find.textContaining('Peito'), findsWidgets);
    expect(find.textContaining('Costas ·'), findsNothing);
    await tapAndSettle(tester, find.byKey(const Key('muscle-peito'))); // desmarca

    // Detalhe.
    await tapAndSettle(tester, find.byType(ListTile).first);
    expect(find.text('Sua evolução'), findsOneWidget);
    expect(find.byKey(const Key('no-history')), findsOneWidget);
    await tapAndSettle(tester, find.byType(BackButton));

    // Criar exercício personalizado, com validação.
    await tapAndSettle(tester, find.byKey(const Key('new-exercise')));
    await tapAndSettle(tester, find.byKey(const Key('custom-save')));
    expect(find.text('Informe um nome.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('custom-name')), 'Meu Supino Maluco');
    await tapAndSettle(tester, find.byKey(const Key('custom-save')));
    await tester.enterText(find.byKey(const Key('search')), 'maluco');
    await settle(tester);
    expect(find.text('Meu Supino Maluco'), findsOneWidget);

    // Duplicado é recusado.
    await tapAndSettle(tester, find.byKey(const Key('new-exercise')));
    await tester.enterText(find.byKey(const Key('custom-name')), 'meu supino maluco');
    await tapAndSettle(tester, find.byKey(const Key('custom-save')));
    expect(find.text('Já existe um exercício com esse nome.'), findsOneWidget);

    await h.close(tester);
  });

  testWidgets('progresso: vazio -> treino concluído aparece em histórico/totais/evolução',
      (tester) async {
    final h = await AppHarness.open(tester);
    await _goToTab(tester, 'Progresso');
    expect(find.text('Conclua seu primeiro treino para ver o progresso.'), findsOneWidget);

    // Conclui um treino pelo repositório (a UI da sessão tem teste próprio).
    late String exerciseId;
    await act(tester, () async {
      final plans = h.container.read(planRepositoryProvider);
      final day = (await plans.days(h.planId)).first;
      final item = (await plans.dayItems(day.id)).first;
      exerciseId = item.exercise.id;
      final repo = h.container.read(sessionRepositoryProvider);
      final s = await repo.startOrResume(planId: h.planId, dayId: day.id);
      await repo.logSet(sessionId: s.id, exerciseId: exerciseId, setIndex: 0, reps: 10, weightKg: 50);
      await repo.logSet(sessionId: s.id, exerciseId: exerciseId, setIndex: 1, reps: 10, weightKg: 50);
      await repo.finish(s.id);
    });
    await settle(tester);

    expect(find.text('Conclua seu primeiro treino para ver o progresso.'), findsNothing);
    expect(find.text('Treinos'), findsWidgets);
    expect(find.text('1'), findsWidgets); // treinos
    expect(find.text('1.0 t'), findsOneWidget); // 2×50×10 = 1000 kg
    expect(find.byKey(const Key('bar-7')), findsOneWidget); // semana atual
    await tester.scrollUntilVisible(find.textContaining('+60 XP'), 300);
    expect(find.textContaining('2 séries · +60 XP'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Primeiro treino'), -300);
    expect(find.text('Primeiro treino'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Treinos').first, -300);

    // Detalhe do exercício mostra a evolução.
    await _goToTab(tester, 'Exercícios');
    await tester.enterText(find.byKey(const Key('search')), '');
    await settle(tester);
    await tapAndSettle(tester, find.byKey(Key('ex-$exerciseId')));
    expect(find.textContaining('Maior carga: 50 kg · 1 treino(s)'), findsOneWidget);
    expect(find.byKey(const Key('no-history')), findsNothing);
    expect(find.byType(TextField), findsNothing);

    await h.close(tester);
  });
}
