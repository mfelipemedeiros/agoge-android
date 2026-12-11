import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';

final _planDetailProvider = FutureProvider.family((ref, String planId) async {
  ref.watch(plansProvider); // recarrega quando o plano é editado
  final repo = ref.watch(planRepositoryProvider);
  final plan = await repo.byId(planId);
  if (plan == null) return null;
  final days = await repo.days(planId);
  return (
    plan: plan,
    days: [for (final d in days) (day: d, items: await repo.dayItems(d.id))],
  );
});

/// Detalhe do plano: dias, exercícios e botão para iniciar o treino.
class PlanDetailPage extends ConsumerWidget {
  const PlanDetailPage({super.key, required this.planId});
  final String planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(_planDetailProvider(planId));
    return Scaffold(
      appBar: AppBar(
        title: Text(detail.value?.plan.name ?? 'Treino'),
        actions: [
          IconButton(
            key: const Key('edit-plan'),
            tooltip: 'Editar treino',
            icon: const Icon(Icons.edit),
            onPressed: () => context.push('/plano/$planId/editar'),
          ),
        ],
      ),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Text('Erro ao carregar o treino.')),
        data: (d) => d == null
            ? const Center(child: Text('Treino não encontrado.'))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final day in d.days)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(day.day.name,
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 8),
                            for (final i in day.items)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                    '${i.exercise.name} — ${i.item.sets}×${i.item.repsMin}-${i.item.repsMax}'),
                              ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              key: Key('start-${day.day.name}'),
                              onPressed: day.items.isEmpty
                                  ? null
                                  : () => context
                                      .push('/sessao/$planId/${day.day.id}'),
                              icon: const Icon(Icons.play_arrow),
                              label: const Text('Iniciar treino'),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
