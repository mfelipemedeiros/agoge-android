import 'dart:io';

import 'package:agoge/app.dart';
import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/providers.dart';
import 'package:agoge/router.dart';
import 'package:agoge/data/seed/seed_service.dart';
import 'package:drift/drift.dart' show DatabaseConnection, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart' show Key, Scrollable, SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// O banco (sqlite) conclui em tempo real, não no relógio falso do teste:
/// alterna espera real com `pump` até a UI estabilizar.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// Monta o app com banco em memória. O seed roda em tempo real (`runAsync`)
/// antes de montar a árvore, porque o sqlite não avança no relógio falso.
Future<(AppDatabase, ProviderContainer)> _pump(WidgetTester tester,
    {Future<void> Function(AppDatabase db)? prepare}) async {
  final db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
      closeStreamsSynchronously: true));
  final container = ProviderContainer(overrides: [
    databaseProvider.overrideWithValue(db),
    backgroundSyncEnabledProvider.overrideWithValue(false),
    seedServiceProvider.overrideWithValue(
        SeedService(db, loader: (p) => Future.value(File(p).readAsStringSync()))),
  ]);
  await tester.runAsync(() async {
    if (prepare != null) await prepare(db);
    await container.read(bootstrapProvider.future);
  });
  await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AgogeApp()));
  await _settle(tester);
  return (db, container);
}

Future<void> _tapVisible(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(find.text(text), 200,
      scrollable: find.byType(Scrollable).first);
  await tester.tap(find.text(text));
  await _settle(tester);
}

void main() {
  // Cada teste abre seu próprio banco em memória.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('primeira abertura: onboarding -> gerador -> salvar -> Treinos',
      (tester) async {
    final (db, container) = await _pump(tester);

    // Sem perfil: cai na escolha de áreas e, com Treino marcado, no questionário
    // (seed já rodou no bootstrap).
    expect(find.text('Quais áreas você quer acompanhar?'), findsOneWidget);
    await _tapVisible(tester, 'Continuar');
    expect(find.text('Vamos montar seu treino'), findsOneWidget);
    final areaRows = (await tester.runAsync(() => db.select(db.areas).get()))!;
    expect(areaRows.every((a) => a.enabled), isTrue);
    expect((await tester.runAsync(() => db.select(db.exercises).get()))!, isNotEmpty);

    await _tapVisible(tester, 'Ganhar força');
    await _tapVisible(tester, '4');
    await _tapVisible(tester, 'Joelho');
    await _tapVisible(tester, 'Gerar meu treino');

    // Revisão do gerador: 4 dias (ABCD), sem agachamento (limitação joelho).
    expect(find.text('Seu treino'), findsOneWidget);
    expect(find.textContaining('ABCD'), findsOneWidget);
    expect(find.textContaining('Agachamento'), findsNothing);

    await tester.tap(find.text('Salvar treino'));
    await _settle(tester);

    // Aba Treinos com o plano ativo; perfil marcado como concluído.
    expect(find.text('Treinos'), findsWidgets);
    expect(find.textContaining('ABCD'), findsOneWidget);
    final profile = (await tester.runAsync(() => db.select(db.profiles).getSingle()))!;
    expect((profile.onboarded, profile.goal, profile.daysPerWeek, profile.limitations),
        (true, 'forca', 4, 'joelho'));
    final plans = (await tester.runAsync(() => db.select(db.workoutPlans).get()))!;
    expect((plans.length, plans.single.isActive), (1, true));

    // Troca de aba continua funcionando.
    await tester.tap(find.text('Progresso'));
    await _settle(tester);
    expect(find.text('Conclua seu primeiro treino para ver o progresso.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    // Sem db.close(): em memória, e fechar dentro do relógio falso trava.
  });

  testWidgets('com onboarding concluído abre em Hoje e Treinos fica a um toque', (tester) async {
    final (db, container) = await _pump(tester, prepare: (db) async {
      await db.into(db.profiles).insert(ProfilesCompanion.insert(
          goal: 'hipertrofia', level: 'iniciante', daysPerWeek: 3,
          minutesPerSession: 60, equipment: '["academia"]',
          onboarded: const Value(true)));
    });
    // Abre na aba Hoje; Treinos fica a um toque.
    expect(find.byKey(const Key('agora-card')), findsOneWidget);
    container.read(appRouterProvider).go('/treinos');
    await _settle(tester);
    expect(find.text('Nenhum treino ainda. Gere o seu!'), findsOneWidget);
    expect(find.text('Vamos montar seu treino'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump(const Duration(seconds: 1)); // timers de limpeza dos streams do Drift
    // Sem db.close(): em memória, e fechar dentro do relógio falso trava.
  });
}
