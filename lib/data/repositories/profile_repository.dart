import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';

class ProfileRepository {
  ProfileRepository(this._db);
  final AppDatabase _db;

  Stream<Profile?> watch() => (_db.select(_db.profiles)
        ..where((p) => p.deletedAt.isNull())
        ..limit(1))
      .watchSingleOrNull();

  Future<Profile?> get() => (_db.select(_db.profiles)
        ..where((p) => p.deletedAt.isNull())
        ..limit(1))
      .getSingleOrNull();

  /// Cria ou atualiza o perfil único.
  Future<void> save({
    required String goal,
    required String level,
    required int daysPerWeek,
    required int minutesPerSession,
    required String equipmentJson,
    String name = '',
    String limitations = '',
    bool onboarded = true,
  }) async {
    final existing = await get();
    final now = DateTime.now().toUtc();
    if (existing == null) {
      await _db.into(_db.profiles).insert(ProfilesCompanion.insert(
            goal: goal,
            level: level,
            daysPerWeek: daysPerWeek,
            minutesPerSession: minutesPerSession,
            equipment: equipmentJson,
            name: Value(name),
            limitations: Value(limitations),
            onboarded: Value(onboarded),
          ));
    } else {
      await (_db.update(_db.profiles)..where((p) => p.id.equals(existing.id)))
          .write(ProfilesCompanion(
        goal: Value(goal),
        level: Value(level),
        daysPerWeek: Value(daysPerWeek),
        minutesPerSession: Value(minutesPerSession),
        equipment: Value(equipmentJson),
        name: Value(name),
        limitations: Value(limitations),
        onboarded: Value(onboarded),
        updatedAt: Value(now),
      ));
    }
  }

  Future<void> markOnboarded() async {
    final existing = await get();
    if (existing == null) return;
    await (_db.update(_db.profiles)..where((p) => p.id.equals(existing.id)))
        .write(ProfilesCompanion(
      onboarded: const Value(true),
      updatedAt: Value(DateTime.now().toUtc()),
    ));
  }

  /// Conclui o onboarding sem treino: perfil neutro (o questionário de treino
  /// pode ser respondido depois em Perfil).
  Future<void> completeWithoutTraining() async {
    if (await get() != null) return markOnboarded();
    await save(
      goal: 'saude',
      level: 'iniciante',
      daysPerWeek: 3,
      minutesPerSession: 45,
      equipmentJson: '[]',
      onboarded: true,
    );
  }
}
