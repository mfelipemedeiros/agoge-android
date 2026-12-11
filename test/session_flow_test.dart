import 'dart:io';

import 'package:agoge/app.dart';
import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/providers.dart';
import 'package:agoge/router.dart';
import 'package:agoge/data/seed/seed_service.dart';
import 'package:drift/drift.dart' show DatabaseConnection, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Key, ListTile;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await _settle(tester);
}

Future<void> _profile(AppDatabase db) =>
    db.into(db.profiles).insert(ProfilesCompanion.insert(
        goal: 'hipertrofia',
        level: 'iniciante',
        daysPerWeek: 3,
        minutesPerSession: 60,
        equipment: '[]',
        onboarded: const Value(true)));

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('plano -> iniciar -> concluir série -> descanso -> finalizar -> XP',
      (tester) async {
    final db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
        closeStreamsSynchronously: true));
    final seed = SeedService(db, loader: (p) => Future.value(File(p).readAsStringSync()));
    final container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      backgroundSyncEnabledProvider.overrideWithValue(false),
      seedServiceProvider.overrideWithValue(seed),
    ]);
    late String planId;
    await tester.runAsync(() async {
      await container.read(bootstrapProvider.future);
      final ids = await seed.seedExercises();
      planId = await seed.importTemplate((await seed.loadTemplates()).first, ids);
      await container.read(planRepositoryProvider).setActive(planId);
      await _profile(db);
    });
    await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AgogeApp()));
    await _settle(tester);
    container.read(appRouterProvider).go('/treinos'); // o app abre em /hoje
    await _settle(tester);

    // Abre o plano e inicia o treino do primeiro dia.
    expect(find.textContaining('Nível 1 · Recruta · 0 XP'), findsOneWidget);
    await tester.tap(find.byType(ListTile).first);
    await _settle(tester);
    await _tap(tester, find.textContaining('Iniciar treino').first);
    expect(find.textContaining('0 séries'), findsOneWidget);

    // Conclui a série 1 do primeiro exercício: sobe a contagem e inicia o descanso.
    await _tap(tester, find.byKey(const Key('check-0-0')));
    expect(find.textContaining('1 séries'), findsOneWidget);
    expect(find.byKey(const Key('rest-timer')), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Descanso'), findsOneWidget);
    await _tap(tester, find.text('Pular'));
    expect(find.byKey(const Key('rest-timer')), findsNothing);

    // Marcar de novo desfaz a série.
    await _tap(tester, find.byKey(const Key('check-0-0')));
    expect(find.textContaining('0 séries'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('check-0-0')));
    await _tap(tester, find.byKey(const Key('check-0-1')));

    // Entrada inválida não registra.
    await tester.enterText(find.byKey(const Key('r-0-2')), '');
    await _tap(tester, find.byKey(const Key('check-0-2')));
    expect(find.text('Informe carga e repetições válidas.'), findsOneWidget);
    expect(find.textContaining('2 séries'), findsOneWidget);

    // Finaliza: resumo com XP (50 + 2*5) e volta a Treinos com o XP somado.
    await _tap(tester, find.byKey(const Key('finish')));
    expect(find.text('Treino concluído!'), findsOneWidget);
    expect(find.textContaining('+60 XP'), findsOneWidget);
    expect(find.textContaining('Primeiro treino'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('summary-ok')));
    expect(find.textContaining('Nível 1 · Recruta · 60 XP'), findsOneWidget);

    final sessions = (await tester.runAsync(() => db.select(db.workoutSessions).get()))!;
    expect(sessions.single.finishedAt, isNotNull);
    expect(sessions.single.xpEarned, 60);

    container.dispose();
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('finalizar sem séries descarta o treino', (tester) async {
    final db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
        closeStreamsSynchronously: true));
    final seed = SeedService(db, loader: (p) => Future.value(File(p).readAsStringSync()));
    final container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      backgroundSyncEnabledProvider.overrideWithValue(false),
      seedServiceProvider.overrideWithValue(seed),
    ]);
    await tester.runAsync(() async {
      await container.read(bootstrapProvider.future);
      final ids = await seed.seedExercises();
      await seed.importTemplate((await seed.loadTemplates()).first, ids);
      await _profile(db);
    });
    await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AgogeApp()));
    await _settle(tester);
    container.read(appRouterProvider).go('/treinos'); // o app abre em /hoje
    await _settle(tester);
    await tester.tap(find.byType(ListTile).first);
    await _settle(tester);
    await _tap(tester, find.textContaining('Iniciar treino').first);
    await _tap(tester, find.byKey(const Key('finish')));
    expect(find.textContaining('Nenhuma série concluída'), findsOneWidget);
    final sessions = (await tester.runAsync(() => db.select(db.workoutSessions).get()))!;
    expect(sessions.single.deletedAt, isNotNull);
    expect(find.textContaining('Nível 1 · Recruta · 0 XP'), findsOneWidget);

    container.dispose();
    await tester.pump(const Duration(seconds: 1));
  });
}
