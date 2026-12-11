import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../core/text_utils.dart';

class ExerciseRepository {
  ExerciseRepository(this._db);
  final AppDatabase _db;

  SimpleSelectStatement<$ExercisesTable, Exercise> _active() =>
      _db.select(_db.exercises)..where((e) => e.deletedAt.isNull());

  /// Busca por nome (sem acento) e filtros opcionais.
  Stream<List<Exercise>> watch({
    String query = '',
    String? muscleGroup,
    String? equipment,
  }) {
    final q = normalizeText(query);
    final stmt = _active()
      ..where((e) {
        Expression<bool> cond = const Constant(true);
        if (q.isNotEmpty) cond = cond & e.nameNormalized.like('%$q%');
        if (muscleGroup != null) cond = cond & e.muscleGroup.equals(muscleGroup);
        if (equipment != null) cond = cond & e.equipment.equals(equipment);
        return cond;
      })
      ..orderBy([(e) => OrderingTerm.asc(e.name)]);
    return stmt.watch();
  }

  Future<Exercise?> byId(String id) =>
      (_active()..where((e) => e.id.equals(id))).getSingleOrNull();

  Future<Exercise?> byNormalizedName(String name) => (_active()
        ..where((e) => e.nameNormalized.equals(normalizeText(name))))
      .getSingleOrNull();

  Future<Exercise> addCustom({
    required String name,
    required String muscleGroup,
    String equipment = 'corpo',
    String instructions = '',
  }) {
    return _db.into(_db.exercises).insertReturning(ExercisesCompanion.insert(
          name: name,
          nameNormalized: normalizeText(name),
          muscleGroup: muscleGroup,
          equipment: Value(equipment),
          instructions: Value(instructions),
          isCustom: const Value(true),
        ));
  }

  Future<void> softDelete(String id) =>
      (_db.update(_db.exercises)..where((e) => e.id.equals(id))).write(
        ExercisesCompanion(deletedAt: Value(DateTime.now().toUtc())),
      );
}
