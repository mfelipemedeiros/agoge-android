import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;

import '../../core/db/app_database.dart';

/// Baixa as imagens remotas dos exercícios para o aparelho (offline total,
/// ADR-004) e troca as URLs em `imagePaths` por caminhos locais.
class ExerciseImageStore {
  ExerciseImageStore(
    this._db,
    this._dir, {
    http.Client? client,
    this.delay = const Duration(milliseconds: 150),
  }) : _client = client ?? http.Client();

  final AppDatabase _db;
  final Directory _dir;
  final http.Client _client;
  final Duration delay;

  static bool isRemote(String p) => p.startsWith('http://') || p.startsWith('https://');

  /// Baixa até [limit] exercícios por chamada (execução em segundo plano em
  /// lotes). Falhas mantêm a URL para nova tentativa. Retorna arquivos salvos.
  Future<int> downloadPending({int limit = 50}) async {
    await _dir.create(recursive: true);
    final all = await (_db.select(_db.exercises)
          ..where((e) => e.deletedAt.isNull()))
        .get();
    var saved = 0, processed = 0;
    for (final ex in all) {
      final paths = (jsonDecode(ex.imagePaths) as List).cast<String>();
      if (!paths.any(isRemote)) continue;
      if (processed++ >= limit) break;
      final result = <String>[];
      for (var i = 0; i < paths.length; i++) {
        final p = paths[i];
        if (!isRemote(p)) {
          result.add(p);
          continue;
        }
        try {
          final res = await _client.get(Uri.parse(p));
          if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
          final ext = Uri.parse(p).path.split('.').last.toLowerCase();
          final file = File('${_dir.path}/${ex.id}_$i.${ext.length <= 5 ? ext : 'img'}');
          await file.writeAsBytes(res.bodyBytes);
          result.add(file.path);
          saved++;
        } catch (_) {
          result.add(p);
        }
        if (delay > Duration.zero) await Future<void>.delayed(delay);
      }
      await (_db.update(_db.exercises)..where((e) => e.id.equals(ex.id))).write(
        ExercisesCompanion(
          imagePaths: Value(jsonEncode(result)),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    }
    return saved;
  }
}
