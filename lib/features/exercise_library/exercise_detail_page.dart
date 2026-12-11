import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../core/labels.dart';
import '../../data/providers.dart';
import '../progress/domain/progress_stats.dart';
import '../progress/progress_page.dart';
import 'exercise_image.dart';

final _exerciseProvider = FutureProvider.family<Exercise?, String>(
    (ref, id) => ref.watch(exerciseRepositoryProvider).byId(id));

/// Detalhe do exercício: imagens, músculos, instruções e sua evolução.
class ExerciseDetailPage extends ConsumerWidget {
  const ExerciseDetailPage({super.key, required this.exerciseId});
  final String exerciseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ex = ref.watch(_exerciseProvider(exerciseId));
    final sets = ref.watch(finishedSetsProvider).value ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text(ex.value?.name ?? 'Exercício')),
      body: ex.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Text('Erro ao carregar o exercício.')),
        data: (e) {
          if (e == null) return const Center(child: Text('Exercício não encontrado.'));
          final images = ExerciseImage.parse(e.imagePaths);
          final secondary = [
            for (final m in (jsonDecode(e.secondaryMuscles) as List)) muscleLabel('$m')
          ];
          final progress = exerciseProgress(sets, e.id);
          final mine = sets.where((s) => s.exerciseId == e.id);
          final bestWeight = mine.fold(0.0, (a, s) => s.weightKg > a ? s.weightKg : a);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (images.isNotEmpty)
                Center(
                  child: AlternatingExerciseImage(
                      key: const Key('detail-image'),
                      imagePaths: e.imagePaths,
                      size: 220),
                ),
              const SizedBox(height: 12),
              Text('${muscleLabel(e.muscleGroup)} · ${equipmentLabel(e.equipment)}',
                  style: Theme.of(context).textTheme.titleMedium),
              if (secondary.isNotEmpty) Text('Secundários: ${secondary.join(', ')}'),
              const SizedBox(height: 16),
              Text('Sua evolução', style: Theme.of(context).textTheme.titleMedium),
              if (progress.isEmpty)
                const Text('Sem registros ainda.', key: Key('no-history'))
              else ...[
                Text('Maior carga: ${fmtWeight(bestWeight)} kg · ${progress.length} treino(s)'),
                const SizedBox(height: 8),
                MiniBarChart(
                  values: [for (final p in progress.reversed.take(8).toList().reversed) p.value],
                  labels: [
                    for (final p in progress.reversed.take(8).toList().reversed)
                      fmtDate(p.at).substring(0, 5)
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Text('Como fazer', style: Theme.of(context).textTheme.titleMedium),
              Text(e.instructions.isEmpty ? 'Sem instruções cadastradas.' : e.instructions),
            ],
          );
        },
      ),
    );
  }

  static String fmtWeight(double w) =>
      w == w.roundToDouble() ? w.toInt().toString() : w.toString();
}
