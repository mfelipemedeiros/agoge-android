import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../core/db/app_database.dart';
import 'bootstrap.dart';
import 'exercise_catalog/exercise_catalog_sync.dart';
import 'notifications/reminder_service.dart';
import 'repositories/settings_repository.dart';
import 'exercise_catalog/exercise_image_store.dart';
import 'exercise_catalog/image_fallback_resolver.dart';
import 'exercise_catalog/wger_client.dart';
import 'repositories/activity_repository.dart';
import 'repositories/exercise_repository.dart';
import 'repositories/plan_repository.dart';
import 'repositories/profile_repository.dart';
import 'repositories/routine_repository.dart';
import 'repositories/session_repository.dart';
import 'repositories/wellbeing_repository.dart';
import 'sync/sync_service.dart';
import 'seed/seed_service.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final exerciseRepositoryProvider =
    Provider((ref) => ExerciseRepository(ref.watch(databaseProvider)));
final planRepositoryProvider =
    Provider((ref) => PlanRepository(ref.watch(databaseProvider)));
final profileRepositoryProvider =
    Provider((ref) => ProfileRepository(ref.watch(databaseProvider)));
final sessionRepositoryProvider =
    Provider((ref) => SessionRepository(ref.watch(databaseProvider)));
/// Relógio injetável (testes fixam a hora; produção usa `DateTime.now`).
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Emite a hora atual a cada 30 s (modo efetivo, bloco "Agora").
final minuteTickProvider = StreamProvider<DateTime>((ref) async* {
  final clock = ref.watch(clockProvider);
  yield clock();
  yield* Stream.periodic(const Duration(seconds: 30), (_) => clock());
});

final activityRepositoryProvider =
    Provider((ref) => ActivityRepository(ref.watch(databaseProvider)));
final routineRepositoryProvider = Provider((ref) => RoutineRepository(
    ref.watch(databaseProvider), ref.watch(activityRepositoryProvider),
    clock: ref.watch(clockProvider)));

final wellbeingRepositoryProvider = Provider((ref) =>
    WellbeingRepository(ref.watch(databaseProvider), clock: ref.watch(clockProvider)));
final checkinsProvider =
    StreamProvider((ref) => ref.watch(wellbeingRepositoryProvider).watchCheckins());
final recoveryEventsProvider =
    StreamProvider((ref) => ref.watch(wellbeingRepositoryProvider).watchRecovery());

final areasProvider =
    StreamProvider((ref) => ref.watch(routineRepositoryProvider).watchAreas());
final tasksProvider =
    StreamProvider((ref) => ref.watch(routineRepositoryProvider).watchTasks());
final habitsProvider =
    StreamProvider((ref) => ref.watch(routineRepositoryProvider).watchHabits());
final habitLogsProvider = StreamProvider((ref) => ref
    .watch(routineRepositoryProvider)
    .watchLogs(since: DateTime.now().subtract(const Duration(days: 40))));
final dayBlocksProvider =
    StreamProvider((ref) => ref.watch(routineRepositoryProvider).watchBlocks());
final inboxProvider =
    StreamProvider((ref) => ref.watch(routineRepositoryProvider).watchInbox());
final activityEventsProvider =
    StreamProvider((ref) => ref.watch(activityRepositoryProvider).watchEvents());

/// Sync na nuvem: por ora só local (ver `sync_service.dart`).
final syncServiceProvider = Provider<SyncService>((ref) => const LocalOnlySyncService());

/// Planos salvos. Toda edição de plano atualiza `updatedAt` da linha, então
/// este stream emite e quem depende dele (dias, detalhe) recarrega.
final plansProvider =
    StreamProvider((ref) => ref.watch(planRepositoryProvider).watchPlans());

final settingsRepositoryProvider =
    Provider((ref) => SettingsRepository(ref.watch(databaseProvider)));

/// Troque (override) por um fake nos testes: não há canal de plugin lá.
final reminderServiceProvider =
    Provider<ReminderService>((ref) => LocalReminderService());
final gamificationProvider = StreamProvider(
    (ref) => ref.watch(sessionRepositoryProvider).watchGamification());
final finishedSessionsProvider = StreamProvider(
    (ref) => ref.watch(sessionRepositoryProvider).watchFinished());
final finishedSetsProvider = StreamProvider(
    (ref) => ref.watch(sessionRepositoryProvider).watchFinishedSets());
final dayNamesProvider = StreamProvider(
    (ref) => ref.watch(sessionRepositoryProvider).watchDayNames());
final unlockedProvider = StreamProvider(
    (ref) => ref.watch(sessionRepositoryProvider).watchUnlocked());
final seedServiceProvider =
    Provider((ref) => SeedService(ref.watch(databaseProvider)));

final exerciseCatalogSyncProvider = Provider((ref) =>
    ExerciseCatalogSync(ref.watch(databaseProvider), WgerClient()));
final imageFallbackResolverProvider =
    Provider((ref) => ImageFallbackResolver(ref.watch(databaseProvider)));

/// Desligue (override) em testes para não acessar a rede.
final backgroundSyncEnabledProvider = Provider<bool>((ref) => true);

final appBootstrapProvider = Provider((ref) => AppBootstrap(
      seed: ref.watch(seedServiceProvider),
      sync: ref.watch(exerciseCatalogSyncProvider),
      resolver: ref.watch(imageFallbackResolverProvider),
      imageStore: () async {
        final docs = await getApplicationDocumentsDirectory();
        return ExerciseImageStore(
            ref.read(databaseProvider), Directory('${docs.path}/exercise_images'));
      },
    ));

/// Prepara o banco (seed). A rede roda em segundo plano, sem bloquear a UI.
final bootstrapProvider = FutureProvider<void>((ref) async {
  final boot = ref.watch(appBootstrapProvider);
  await boot.initLocal();
  if (ref.read(backgroundSyncEnabledProvider)) {
    unawaited(boot.runBackground());
  }
});

final profileProvider = StreamProvider(
    (ref) => ref.watch(profileRepositoryProvider).watch());

/// `true` quando o onboarding foi concluído. Fica em loading/erro enquanto o
/// bootstrap (seed) não terminar; depois acompanha o perfil.
final onboardedProvider = Provider<AsyncValue<bool>>((ref) {
  final boot = ref.watch(bootstrapProvider);
  if (boot.hasError) return AsyncError(boot.error!, boot.stackTrace!);
  if (!boot.hasValue) return const AsyncLoading();
  return ref.watch(profileProvider).whenData((p) => p?.onboarded ?? false);
});
