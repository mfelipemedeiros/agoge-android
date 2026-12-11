import 'dart:io';

import 'package:agoge/app.dart';
import 'package:agoge/core/db/app_database.dart';
import 'package:agoge/data/notifications/reminder_service.dart';
import 'package:agoge/data/providers.dart';
import 'package:agoge/router.dart';
import 'package:agoge/data/seed/seed_service.dart';
import 'package:drift/drift.dart' show DatabaseConnection, Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// Lembretes sem plugin: registra chamadas para os testes verificarem.
class FakeReminderService implements ReminderService {
  bool permission = true;
  List<int>? scheduledWeekdays;
  int? hour, minute;
  int cancelCount = 0;

  @override
  Future<bool> requestPermission() async => permission;

  @override
  Future<void> schedule(
      {required List<int> weekdays, required int hour, required int minute}) async {
    scheduledWeekdays = weekdays;
    this.hour = hour;
    this.minute = minute;
  }

  @override
  Future<void> cancelAll() async => cancelCount++;

  final scheduledAt = <int, ({int hour, int minute, int? weekday})>{};
  final titles = <int, String>{};
  final wellbeingIds = <int>{};

  @override
  Future<void> scheduleAt({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    int? weekday,
    bool wellbeing = false,
    String? route,
  }) async {
    scheduledAt[id] = (hour: hour, minute: minute, weekday: weekday);
    if (route != null) routes[id] = route;
    if (wellbeing) wellbeingIds.add(id);
    titles[id] = title;
  }

  @override
  Future<void> cancel(int id) async {
    scheduledAt.remove(id);
    onceAt.remove(id);
  }

  final onceAt = <int, DateTime>{};
  final routes = <int, String>{};

  @override
  Future<void> scheduleOnce({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    String? route,
  }) async {
    onceAt[id] = when;
    if (route != null) routes[id] = route;
  }
}

/// O sqlite conclui em tempo real, não no relógio falso: alterna espera real e pump.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// Executa escritas no banco COM a árvore montada: os streams do Drift foram
/// criados na zona do relógio falso e só avançam com `pump`, então um
/// `runAsync` puro travaria. Alterna espera real e pump até concluir.
Future<T> act<T>(WidgetTester tester, Future<T> Function() body) async {
  T? result;
  Object? error;
  var done = false;
  body().then((v) {
    result = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  });
  for (var i = 0; i < 400 && !done; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (!done) throw StateError('act() não concluiu');
  if (error != null) throw error!;
  return result as T;
}

Future<void> tapAndSettle(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await settle(tester);
}

class AppHarness {
  AppHarness(this.db, this.container, this.seed, this.reminders);
  final FakeReminderService reminders;
  final AppDatabase db;
  final ProviderContainer container;
  final SeedService seed;
  late String planId;

  /// Abre o app com banco em memória, seed e perfil concluído (+ plano opcional).
  static Future<AppHarness> open(WidgetTester tester,
      {bool withPlan = true,
      bool withProfile = true,
      String startAt = '/treinos',
      DateTime Function()? clock,
      List<Override> overrides = const []}) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase(DatabaseConnection(NativeDatabase.memory(),
        closeStreamsSynchronously: true));
    final seed = SeedService(db, loader: (p) => Future.value(File(p).readAsStringSync()));
    final reminders = FakeReminderService();
    final container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      backgroundSyncEnabledProvider.overrideWithValue(false),
      seedServiceProvider.overrideWithValue(seed),
      reminderServiceProvider.overrideWithValue(reminders),
      if (clock != null) clockProvider.overrideWithValue(clock),
      ...overrides,
    ]);
    final h = AppHarness(db, container, seed, reminders);
    await tester.runAsync(() async {
      await container.read(bootstrapProvider.future);
      final ids = await seed.seedExercises();
      if (withPlan) {
        h.planId = await seed.importTemplate((await seed.loadTemplates()).first, ids);
        await container.read(planRepositoryProvider).setActive(h.planId);
      }
      if (withProfile) {
        await db.into(db.profiles).insert(ProfilesCompanion.insert(
            goal: 'hipertrofia',
            level: 'iniciante',
            daysPerWeek: 3,
            minutesPerSession: 60,
            equipment: '[]',
            onboarded: const Value(true)));
      }
    });
    await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AgogeApp()));
    await settle(tester);
    // O app abre em /hoje; os testes de treino começam em /treinos por padrão.
    if (withProfile && startAt != '/hoje') {
      container.read(appRouterProvider).go(startAt);
      await settle(tester);
    }
    return h;
  }

  Future<void> close(WidgetTester tester) async {
    container.dispose();
    await tester.pump(const Duration(seconds: 1));
  }
}
