import 'dart:convert';

import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../core/text_utils.dart';
import 'wger_client.dart';
import 'wger_mapper.dart';

class CatalogSyncResult {
  const CatalogSyncResult({
    required this.inserted,
    required this.updated,
    required this.skipped,
    required this.ranSync,
  });
  final int inserted, updated, skipped;

  /// false quando o sync foi pulado por ser recente.
  final bool ranSync;
}

/// Sincroniza o catálogo do wger para o banco local (ADR-004).
class ExerciseCatalogSync {
  ExerciseCatalogSync(
    this._db,
    this._client, {
    this.minInterval = const Duration(days: 7),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  static const lastSyncKey = 'catalog_last_sync';

  final AppDatabase _db;
  final WgerClient _client;
  final Duration minInterval;
  final DateTime Function() _now;

  Future<DateTime?> lastSync() async {
    final row = await (_db.select(_db.appSettings)
          ..where((s) => s.key.equals(lastSyncKey)))
        .getSingleOrNull();
    return row == null ? null : DateTime.tryParse(row.value);
  }

  Future<void> _saveLastSync(DateTime t) async {
    await _db.into(_db.appSettings).insert(
          AppSettingsCompanion.insert(key: lastSyncKey, value: t.toUtc().toIso8601String()),
          onConflict: DoUpdate(
            (_) => AppSettingsCompanion(
              value: Value(t.toUtc().toIso8601String()),
              updatedAt: Value(_now().toUtc()),
            ),
            target: [_db.appSettings.key],
          ),
        );
  }

  Future<CatalogSyncResult> sync({bool force = false}) async {
    final last = await lastSync();
    if (!force && last != null && _now().difference(last) < minInterval) {
      return const CatalogSyncResult(inserted: 0, updated: 0, skipped: 0, ranSync: false);
    }

    final existing = await (_db.select(_db.exercises)
          ..where((e) => e.deletedAt.isNull()))
        .get();
    final byWger = {for (final e in existing) if (e.wgerId != null) e.wgerId!: e};
    // Exercícios do seed ainda não vinculados: indexados por nome PT e EN.
    final byName = <String, Exercise>{};
    for (final e in existing.where((e) => !e.isCustom && e.wgerId == null)) {
      byName[e.nameNormalized] = e;
      if (e.nameEn != null) byName[normalizeText(e.nameEn!)] = e;
    }
    Exercise? adopt(String? name) {
      if (name == null) return null;
      final e = byName[normalizeText(name)];
      if (e == null) return null;
      byName.removeWhere((_, v) => v.id == e.id);
      return e;
    }

    var inserted = 0, updated = 0, skipped = 0;
    await for (final page in _client.fetchPages()) {
      await _db.transaction(() async {
        for (final raw in page) {
          final item = mapWgerExercise(raw);
          if (item == null) {
            skipped++;
            continue;
          }
          final norm = normalizeText(item.name);
          final match = byWger[item.wgerId] ??
              adopt(item.name) ??
              adopt(item.nameEn);

          if (match == null) {
            await _db.into(_db.exercises).insert(ExercisesCompanion.insert(
                  wgerId: Value(item.wgerId),
                  name: item.name,
                  nameEn: Value(item.nameEn),
                  nameNormalized: norm,
                  muscleGroup: item.muscleGroup,
                  secondaryMuscles: Value(jsonEncode(item.secondaryMuscles)),
                  equipment: Value(item.equipment),
                  instructions: Value(item.instructions),
                  imagePaths: Value(jsonEncode(item.imageUrls)),
                ));
            inserted++;
          } else {
            // Nome e grupo muscular ficam estáveis (planos do usuário e seed em
            // PT-BR dependem deles). Mantém imagens já existentes (podem ser arquivos locais baixados).
            final keepImages = (jsonDecode(match.imagePaths) as List).isNotEmpty;
            await (_db.update(_db.exercises)..where((e) => e.id.equals(match.id))).write(
              ExercisesCompanion(
                wgerId: Value(item.wgerId),
                nameEn: Value(item.nameEn),
                secondaryMuscles: Value(jsonEncode(item.secondaryMuscles)),
                instructions: Value(item.instructions),
                imagePaths: keepImages ? const Value.absent() : Value(jsonEncode(item.imageUrls)),
                updatedAt: Value(_now().toUtc()),
              ),
            );
            updated++;
          }
        }
      });
    }
    await _saveLastSync(_now());
    return CatalogSyncResult(
        inserted: inserted, updated: updated, skipped: skipped, ranSync: true);
  }
}
