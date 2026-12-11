import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;

import '../../core/db/app_database.dart';
import '../../core/text_utils.dart';

/// Entrada do free-exercise-db (apenas o que usamos).
class FallbackEntry {
  const FallbackEntry(this.name, this.muscle, this.images);
  final String name;
  final String muscle; // grupo muscular do app
  final List<String> images;
}

const _fedbMuscle = {
  'abdominals': 'abdomen',
  'biceps': 'biceps',
  'calves': 'panturrilha',
  'chest': 'peito',
  'forearms': 'biceps',
  'glutes': 'gluteos',
  'hamstrings': 'posterior',
  'lats': 'costas',
  'lower back': 'costas',
  'middle back': 'costas',
  'quadriceps': 'quadriceps',
  'shoulders': 'ombros',
  'traps': 'costas',
  'triceps': 'triceps',
};

/// Resolve imagens ausentes via free-exercise-db (match por nome normalizado).
/// Só aceita match com nome igual ou muito parecido (Jaccard >= [threshold]) e
/// mesmo grupo muscular; sem match, a UI usa o ícone do grupo muscular.
class ImageFallbackResolver {
  ImageFallbackResolver(
    this._db, {
    http.Client? client,
    this.threshold = 0.6,
    this.indexUrl =
        'https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/dist/exercises.json',
    this.imageBase =
        'https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/',
  }) : _client = client ?? http.Client();

  final AppDatabase _db;
  final http.Client _client;
  final double threshold;
  final String indexUrl, imageBase;

  static List<FallbackEntry> parseIndex(String json, String imageBase) {
    final out = <FallbackEntry>[];
    for (final raw in (jsonDecode(json) as List).cast<Map<String, dynamic>>()) {
      final muscles = (raw['primaryMuscles'] as List? ?? const []).cast<String>();
      final images = (raw['images'] as List? ?? const []).cast<String>();
      if (muscles.isEmpty || images.isEmpty) continue;
      out.add(FallbackEntry(
        raw['name'] as String,
        _fedbMuscle[muscles.first] ?? '',
        [for (final i in images) '$imageBase$i'],
      ));
    }
    return out;
  }

  static double _jaccard(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0;
    return a.intersection(b).length / a.union(b).length;
  }

  /// Melhor entrada para [names] (candidatos em en/pt) no grupo [muscle].
  FallbackEntry? match(
      List<FallbackEntry> index, Iterable<String> names, String muscle) {
    FallbackEntry? best;
    var bestScore = 0.0;
    for (final n in names) {
      final tokens = normalizeText(n).split(' ').where((t) => t.isNotEmpty).toSet();
      for (final e in index) {
        if (e.muscle != muscle) continue;
        final score = _jaccard(
            tokens, normalizeText(e.name).split(' ').where((t) => t.isNotEmpty).toSet());
        if (score > bestScore) {
          bestScore = score;
          best = e;
        }
      }
    }
    return bestScore >= threshold ? best : null;
  }

  /// Preenche `imagePaths` dos exercícios sem imagem. Retorna quantos receberam.
  Future<int> fillMissingImages() async {
    final res = await _client.get(Uri.parse(indexUrl));
    if (res.statusCode != 200) return 0;
    final index = parseIndex(utf8.decode(res.bodyBytes), imageBase);

    final all = await (_db.select(_db.exercises)
          ..where((e) => e.deletedAt.isNull() & e.isCustom.equals(false)))
        .get();
    var filled = 0;
    await _db.transaction(() async {
      for (final ex in all) {
        if ((jsonDecode(ex.imagePaths) as List).isNotEmpty) continue;
        final hit = match(index, [if (ex.nameEn != null) ex.nameEn!, ex.name], ex.muscleGroup);
        if (hit == null) continue;
        await (_db.update(_db.exercises)..where((e) => e.id.equals(ex.id))).write(
          ExercisesCompanion(
            imagePaths: Value(jsonEncode(hit.images)),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
        filled++;
      }
    });
    return filled;
  }
}
