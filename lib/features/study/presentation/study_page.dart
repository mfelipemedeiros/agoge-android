import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/providers.dart';
import '../../../data/work_study_state.dart';
import '../../work/domain/weekly_goals.dart';
import '../domain/spaced_repetition.dart';

/// Área Estudos: matérias com meta semanal, sessões e cartões.
class StudyPage extends ConsumerWidget {
  const StudyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final subjects = ref.watch(subjectsProvider).value ?? const [];
    final sessions = ref.watch(focusSessionsProvider).value ?? const [];
    final cards = ref.watch(flashcardsProvider).value ?? const [];
    final repo = ref.read(workStudyRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Estudos')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Matéria'),
        onPressed: () async {
          final c = TextEditingController();
          final name = await showDialog<String>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Nova matéria'),
              content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Nome')),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
                FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Salvar')),
              ],
            ),
          );
          if (name != null && name.trim().isNotEmpty) await repo.addSubject(name);
        },
      ),
      body: subjects.isEmpty
          ? const Center(child: Padding(padding: EdgeInsets.all(32), child: Text('Adicione uma matéria para começar a estudar.', textAlign: TextAlign.center)))
          : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
              for (final s in subjects)
                Builder(builder: (_) {
                  final mins = minutesThisWeek([
                    for (final x in sessions.where((x) => x.subjectId == s.id)) (at: x.startedAt, minutes: x.minutes),
                  ], now);
                  final due = cards.where((c) => c.subjectId == s.id && isDue(c.dueDay, now)).length;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(s.name, style: Theme.of(context).textTheme.titleMedium)),
                          PopupMenuButton<String>(
                            onSelected: (v) {
                              if (v == 'del') repo.deleteSubject(s.id);
                              if (v == 'meta') repo.setSubjectGoal(s.id, s.weeklyGoalMinutes >= 600 ? 60 : s.weeklyGoalMinutes + 60);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'meta', child: Text('Aumentar meta (+1 h)')),
                              PopupMenuItem(value: 'del', child: Text('Excluir')),
                            ],
                          ),
                        ]),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(value: goalProgress(mins, s.weeklyGoalMinutes), minHeight: 6),
                        const SizedBox(height: 4),
                        Text('$mins de ${s.weeklyGoalMinutes} min nesta semana'),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, children: [
                          FilledButton.tonalIcon(
                            icon: const Icon(Icons.timer),
                            label: const Text('Estudar'),
                            onPressed: () => context.push('/foco?subject=${s.id}'),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.style),
                            label: Text(due > 0 ? 'Cartões ($due)' : 'Cartões'),
                            onPressed: () => context.push('/estudos/cartoes/${s.id}'),
                          ),
                        ]),
                      ]),
                    ),
                  );
                }),
            ]),
    );
  }
}
