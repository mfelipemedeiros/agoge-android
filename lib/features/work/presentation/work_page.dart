import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../data/providers.dart';
import '../../../data/work_study_state.dart';
import '../../../theme/components.dart';
import '../domain/weekly_goals.dart';

/// Área Trabalho: meta semanal de foco, projetos e tarefas.
class WorkPage extends ConsumerWidget {
  const WorkPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final sessions = ref.watch(focusSessionsProvider).value ?? const [];
    final workId = areaIdFor(kAreaTrabalho);
    final minutes = minutesThisWeek(
        [for (final s in sessions.where((s) => s.areaId == workId)) (at: s.startedAt, minutes: s.minutes)], now);
    final goal = ref.watch(workGoalProvider).value ?? 600;
    final projects = ref.watch(projectsProvider).value ?? const [];
    final tasks = (ref.watch(tasksProvider).value ?? const []).where((t) => t.areaId == workId).toList();
    final repo = ref.read(workStudyRepositoryProvider);
    final routine = ref.read(routineRepositoryProvider);
    final t = Theme.of(context).textTheme;

    Widget taskTile(Task k) => CheckboxListTile(
          value: k.completedAt != null,
          title: Text(k.title),
          onChanged: (v) => routine.setTaskDone(k.id, v ?? false),
          secondary: IconButton(
            tooltip: 'Focar nesta tarefa',
            icon: const Icon(Icons.timer_outlined),
            onPressed: () => context.push('/foco?task=${k.id}'),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Trabalho')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.timer),
        label: const Text('Foco'),
        onPressed: () => context.push('/foco'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
        Text('Foco da semana', style: t.titleMedium),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: goalProgress(minutes, goal), minHeight: 8),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: Text('$minutes de $goal min')),
          TextButton(onPressed: () => _editGoal(context, ref, goal), child: const Text('Meta')),
        ]),
        SectionTitle('Projetos', trailing: IconButton(
          tooltip: 'Novo projeto',
          icon: const Icon(Icons.add),
          onPressed: () async {
            final n = await _ask(context, 'Novo projeto', 'Nome');
            if (n != null && n.trim().isNotEmpty) await repo.addProject(n);
          },
        )),
        for (final p in projects)
          ExpansionTile(
            title: Text(p.name),
            subtitle: Text('${tasks.where((k) => k.projectId == p.id && k.completedAt == null).length} abertas'),
            children: [
              for (final k in tasks.where((k) => k.projectId == p.id)) taskTile(k),
              ListTile(
                leading: const Icon(Icons.add),
                title: const Text('Nova tarefa'),
                onTap: () async {
                  final n = await _ask(context, 'Nova tarefa', 'Título');
                  if (n != null && n.trim().isNotEmpty) {
                    await routine.addTask(areaKey: kAreaTrabalho, title: n, projectId: p.id);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Excluir projeto'),
                onTap: () => repo.deleteProject(p.id),
              ),
            ],
          ),
        const SectionTitle('Sem projeto'),
        for (final k in tasks.where((k) => k.projectId == null)) taskTile(k),
        ListTile(
          leading: const Icon(Icons.add),
          title: const Text('Nova tarefa'),
          onTap: () async {
            final n = await _ask(context, 'Nova tarefa', 'Título');
            if (n != null && n.trim().isNotEmpty) await routine.addTask(areaKey: kAreaTrabalho, title: n);
          },
        ),
      ]),
    );
  }

  Future<void> _editGoal(BuildContext context, WidgetRef ref, int current) async {
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Meta semanal de foco'), children: [
        for (final m in const [180, 300, 600, 900, 1200, 1800])
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, m), child: Text('${m ~/ 60} h')),
      ]),
    );
    if (v != null) await ref.read(workGoalProvider.notifier).set(v);
  }
}

Future<String?> _ask(BuildContext context, String title, String hint) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Salvar')),
      ],
    ),
  );
}
