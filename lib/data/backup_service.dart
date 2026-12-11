import 'dart:convert';

import 'package:drift/drift.dart' show Variable;

import '../core/db/app_database.dart';

/// Backup local em JSON. Genérico (lê as tabelas pelo SQL), na ordem de dependência.
/// Não inclui estado de proteção (vive só no armazenamento nativo, ADR-018) nem
/// a recuperação (`recovery_events`, privada, ADR-028).
class BackupService {
  BackupService(this._db);
  final AppDatabase _db;

  static const tables = [
    'areas', 'profiles', 'exercises', 'workout_plans', 'plan_days', 'plan_exercises',
    'workout_sessions', 'session_sets', 'gamification_states', 'unlocked_achievements',
    'app_settings', 'projects', 'subjects', 'tasks', 'habits', 'habit_logs', 'day_blocks',
    'activity_events', 'inbox_items', 'church_notes', 'focus_sessions', 'flashcards',
    'daily_checkins',
  ];

  /// Campos íntimos que nunca saem do aparelho (ADR-029): a caixa de
  /// preocupações e os tropeços do check-in da noite.
  static const privateFields = {'daily_checkins': ['worries', 'falls']};

  static Map<String, Object?> _redact(String table, Map<String, Object?> row) {
    final fields = privateFields[table];
    if (fields == null) return row;
    return {...row, for (final f in fields) f: ''};
  }

  Future<String> export() async {
    final out = <String, Object?>{'app': 'agoge', 'version': 1, 'tables': <String, Object?>{}};
    final t = out['tables']! as Map<String, Object?>;
    for (final name in tables) {
      final rows = await _db.customSelect('SELECT * FROM $name').get();
      t[name] = [for (final r in rows) _redact(name, r.data)];
    }
    return jsonEncode(out);
  }

  /// Restaura (substitui por id). Devolve o total de linhas, ou lança [FormatException].
  Future<int> restore(String json) async {
    final Object? o;
    try {
      o = jsonDecode(json);
    } on FormatException {
      throw const FormatException('Arquivo de backup inválido.');
    }
    if (o is! Map || o['app'] != 'agoge' || o['version'] != 1 || o['tables'] is! Map) {
      throw const FormatException('Arquivo de backup inválido.');
    }
    final data = o['tables'] as Map;
    var count = 0;
    await _db.customStatement('PRAGMA foreign_keys = OFF');
    try {
      await _db.transaction(() async {
        for (final name in tables) {
          final rows = data[name];
          if (rows is! List) continue;
          for (final r in rows.cast<Map>()) {
            final cols = r.keys.cast<String>().toList();
            if (cols.isEmpty) continue;
            // Campos íntimos vêm vazios no backup: não apagar o que já está aqui.
            final private = privateFields[name];
            if (private != null && r['id'] != null) {
              final local = await _db.customSelect('SELECT ${private.join(',')} FROM $name WHERE id = ?',
                  variables: [Variable(r['id'])]).getSingleOrNull();
              if (local != null) {
                for (final f in private) {
                  if ((r[f] ?? '') == '') r[f] = local.data[f];
                }
              }
            }
            await _db.customStatement(
              'INSERT OR REPLACE INTO $name (${cols.join(',')}) VALUES (${List.filled(cols.length, '?').join(',')})',
              [for (final c in cols) r[c]],
            );
            count++;
          }
        }
      });
    } finally {
      await _db.customStatement('PRAGMA foreign_keys = ON');
    }
    return count;
  }
}
