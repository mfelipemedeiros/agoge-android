import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';

/// Configurações locais chave/valor (tabela `AppSettings`).
class SettingsRepository {
  SettingsRepository(this._db);
  final AppDatabase _db;

  Future<String?> get(String key) async {
    final row = await (_db.select(_db.appSettings)
          ..where((s) => s.key.equals(key) & s.deletedAt.isNull()))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> set(String key, String value) => _db.into(_db.appSettings).insert(
        AppSettingsCompanion.insert(key: key, value: value),
        onConflict: DoUpdate(
          (_) => AppSettingsCompanion(
            value: Value(value),
            updatedAt: Value(DateTime.now().toUtc()),
            deletedAt: const Value(null),
          ),
          target: [_db.appSettings.key],
        ),
      );
}
