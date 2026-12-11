import 'dart:io';

import 'package:flutter/foundation.dart';

import 'exercise_catalog/exercise_catalog_sync.dart';
import 'exercise_catalog/exercise_image_store.dart';
import 'exercise_catalog/image_fallback_resolver.dart';
import 'seed/seed_service.dart';

/// Inicialização do app: seed local (rápido, bloqueia a UI) e tarefas de rede
/// em segundo plano (catálogo wger, imagens), que nunca derrubam o app.
class AppBootstrap {
  AppBootstrap({
    required this.seed,
    required this.sync,
    required this.resolver,
    required this.imageStore,
  });

  final SeedService seed;
  final ExerciseCatalogSync sync;
  final ImageFallbackResolver resolver;
  final Future<ExerciseImageStore> Function() imageStore;

  /// Garante os exercícios base. Idempotente.
  Future<void> initLocal() async {
    await seed.seedExercises();
  }

  /// Sync do catálogo + imagens. Cada etapa é isolada: falha (ex.: offline)
  /// só é registrada e será tentada de novo na próxima abertura.
  Future<void> runBackground() async {
    await _safe('catálogo', () async {
      final r = await sync.sync();
      if (r.ranSync) {
        debugPrint('Catálogo: +${r.inserted} ~${r.updated} (ignorados ${r.skipped})');
      }
    });
    await _safe('imagens (fallback)', () async {
      final n = await resolver.fillMissingImages();
      if (n > 0) debugPrint('Imagens de fallback: $n');
    });
    await _safe('download de imagens', () async {
      final store = await imageStore();
      // Lotes até não haver mais progresso (falhas mantêm a URL e param o loop).
      while (await store.downloadPending() > 0) {}
    });
  }

  Future<void> _safe(String label, Future<void> Function() task) async {
    try {
      await task();
    } on SocketException catch (e) {
      debugPrint('Bootstrap [$label] offline: $e');
    } catch (e) {
      debugPrint('Bootstrap [$label] falhou: $e');
    }
  }
}
