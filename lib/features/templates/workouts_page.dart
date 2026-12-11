import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../data/providers.dart';
import '../gamification/domain/gamification.dart';
import '../gamification/missions_card.dart';

final _planDaysProvider = FutureProvider.family<List<PlanDay>, String>((ref, planId) {
  ref.watch(plansProvider); // recarrega quando o plano é editado
  return ref.watch(planRepositoryProvider).days(planId);
});

/// Opções para criar um treino: gerador, treinos prontos ou do zero.
Future<void> _newWorkout(BuildContext context, WidgetRef ref) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          key: const Key('opt-generate'),
          leading: const Icon(Icons.bolt),
          title: const Text('Gerar treino'),
          subtitle: const Text('Montado com base nas suas respostas'),
          onTap: () => Navigator.pop(ctx, 'gerar'),
        ),
        ListTile(
          key: const Key('opt-templates'),
          leading: const Icon(Icons.collections_bookmark_outlined),
          title: const Text('Treinos prontos'),
          subtitle: const Text('Full Body, ABC, Push Pull Legs'),
          onTap: () => Navigator.pop(ctx, 'prontos'),
        ),
        ListTile(
          key: const Key('opt-scratch'),
          leading: const Icon(Icons.edit_note),
          title: const Text('Montar do zero'),
          onTap: () => Navigator.pop(ctx, 'zero'),
        ),
      ]),
    ),
  );
  if (!context.mounted || choice == null) return;
  switch (choice) {
    case 'gerar':
      context.push('/gerador');
    case 'prontos':
      await showModalBottomSheet<void>(
          context: context, builder: (_) => const _TemplatesSheet());
    case 'zero':
      final id = await ref.read(planRepositoryProvider).createEmpty('Meu treino');
      if (context.mounted) context.push('/plano/$id/editar');
  }
}

/// Lista os treinos prontos (assets) e importa o escolhido como plano.
class _TemplatesSheet extends ConsumerWidget {
  const _TemplatesSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seed = ref.read(seedServiceProvider);
    return SafeArea(
      child: FutureBuilder(
        future: seed.loadTemplates(),
        builder: (context, snap) {
          final list = snap.data;
          if (list == null) {
            return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
          }
          return ListView(shrinkWrap: true, children: [
            for (final t in list)
              ListTile(
                key: Key('tpl-${t.key}'),
                title: Text(t.name),
                subtitle: Text('${t.description}\n${t.daysPerWeek}x por semana'),
                isThreeLine: true,
                onTap: () async {
                  final nav = Navigator.of(context);
                  final router = GoRouter.of(context);
                  final ids = await seed.seedExercises();
                  final plans = ref.read(planRepositoryProvider);
                  final id = await seed.importTemplate(t, ids);
                  final hasActive = (await plans.watchPlans().first).any((p) => p.isActive);
                  if (!hasActive) await plans.setActive(id);
                  nav.pop();
                  router.push('/plano/$id');
                },
              ),
          ]);
        },
      ),
    );
  }
}

/// Aba "Treinos": planos salvos e acesso ao gerador.
class WorkoutsPage extends ConsumerWidget {
  const WorkoutsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(plansProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Treinos')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        key: const Key('new-workout'),
        onPressed: () => _newWorkout(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Novo treino'),
      ),
      body: plans.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Text('Erro ao carregar treinos.')),
        data: (list) => list.isEmpty
            ? const Center(child: Text('Nenhum treino ainda. Gere o seu!'))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  const _ProgressCard(),
                  const MissionsCard(),
                  for (final p in list) _PlanCard(plan: p),
                ],
              ),
      ),
    );
  }
}

class _PlanCard extends ConsumerWidget {
  const _PlanCard({required this.plan});
  final WorkoutPlan plan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(_planDaysProvider(plan.id)).value ?? const [];
    final repo = ref.read(planRepositoryProvider);
    return Card(
      child: ListTile(
        onTap: () => context.push('/plano/${plan.id}'),
        title: Text(plan.name),
        subtitle: Text([
          if (days.isNotEmpty) days.map((d) => d.name).join(' · '),
          if (plan.description.isNotEmpty) plan.description,
        ].join('\n')),
        isThreeLine: days.isNotEmpty && plan.description.isNotEmpty,
        leading: Icon(plan.isActive ? Icons.check_circle : Icons.circle_outlined,
            color: plan.isActive ? Theme.of(context).colorScheme.primary : null),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'editar') {
              context.push('/plano/${plan.id}/editar');
              return;
            }
            if (v == 'ativar') await repo.setActive(plan.id);
            if (v == 'duplicar') await repo.duplicate(plan.id);
            if (v == 'excluir') await repo.softDelete(plan.id);
          },
          itemBuilder: (_) => [
            if (!plan.isActive)
              const PopupMenuItem(value: 'ativar', child: Text('Definir como ativo')),
            const PopupMenuItem(value: 'editar', child: Text('Editar')),
            const PopupMenuItem(value: 'duplicar', child: Text('Duplicar e personalizar')),
            const PopupMenuItem(value: 'excluir', child: Text('Excluir')),
          ],
        ),
      ),
    );
  }
}

/// Nível, XP e sequência semanal.
class _ProgressCard extends ConsumerWidget {
  const _ProgressCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ref.watch(gamificationProvider).value;
    final xp = g?.totalXp ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nível ${levelForXp(xp)} · ${levelTitle(levelForXp(xp))} · $xp XP',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: levelProgress(xp)),
            const SizedBox(height: 8),
            Text('Sequência: ${g?.currentStreakWeeks ?? 0} semana(s)'),
          ],
        ),
      ),
    );
  }
}
