import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../protection/presentation/protection_banner.dart';

import '../../core/date_labels.dart';
import '../../core/db/app_database.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/components.dart';
import '../gamification/domain/gamification.dart';
import '../routine/domain/day_plan.dart';
import '../../data/launcher/launcher_state.dart';
import 'quick_capture.dart';

/// Aba "Hoje": o que fazer agora, tarefas, hábitos e missões da rotina.
class TodayPage extends ConsumerWidget {
  const TodayPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final areas = ref.watch(areasProvider).value ?? const <Area>[];
    final blocks = ref.watch(dayBlocksProvider).value ?? const <DayBlock>[];
    final g = ref.watch(gamificationProvider).value;
    final xp = g?.totalXp ?? 0;
    final level = levelForXp(xp);
    final areaKeyById = {for (final a in areas) a.id: a.key};

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        key: const Key('quick-capture-fab'),
        tooltip: 'Captura rápida',
        onPressed: () => showQuickCapture(context, ref),
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 96),
          children: [
            const ProtectionBanner(),
            Row(children: [
              Expanded(
                child: Text(longDate(now),
                    key: const Key('today-date'),
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              if (ref.watch(launcherServiceProvider).isSupported)
                IconButton(
                  key: const Key('go-launcher-home'),
                  tooltip: 'Tela inicial',
                  icon: const Icon(Icons.home_outlined),
                  onPressed: () => context.go('/inicio'),
                ),
              Chip(
                key: const Key('xp-chip'),
                avatar: const Icon(Icons.bolt, size: 16, color: AppTheme.highlight),
                label: Text('Nv $level · $xp XP'),
              ),
            ]),
            const SizedBox(height: 16),
            AgoraSection(now: now, blocks: blocks, areaKeyById: areaKeyById),
            const _TasksSection(),
            const _InboxSection(),
            const _HabitsSection(),
            const SectionTitle('Missões da semana'),
            _RoutineMissionsCard(now: now),
            const SectionTitle('Áreas'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in areas.where((a) => a.enabled))
                AreaChip(
                  areaKey: a.key,
                  label: a.name,
                  onTap: switch (a.key) {
                    kAreaTreino => () => context.go('/treinos'),
                    kAreaTrabalho => () => context.push('/trabalho'),
                    kAreaEstudos => () => context.push('/estudos'),
                    kAreaIgreja => () => context.push('/igreja'),
                    kAreaHobby => () => context.push('/ajustes/rotina'),
                    _ => null,
                  },
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

class AgoraSection extends ConsumerWidget {
  const AgoraSection(
      {super.key, required this.now, required this.blocks, required this.areaKeyById});
  final DateTime now;
  final List<DayBlock> blocks;
  final Map<String, String> areaKeyById;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:current, :next) = agoraBlocks(blocks, now);
    if (current != null) {
      final key = areaKeyById[current.areaId] ?? '';
      final left = formatDuration(minutesLeft(current, now));
      return AgoraCard(
        key: const Key('agora-card'),
        eyebrow: 'Agora',
        title: current.title,
        subtitle: 'até ${formatMinutes(current.endMinute)} · faltam $left'
            '${next == null ? '' : '\nDepois: ${next.title} às ${formatMinutes(next.startMinute)}'}',
        color: AppTheme.blockColor(current.kind, key),
        action: current.action == null
            ? null
            : FilledButton(
                onPressed: () => context.go(current.action!),
                child: const Text('Abrir'),
              ),
      );
    }
    if (next != null) {
      final key = areaKeyById[next.areaId] ?? '';
      return AgoraCard(
        key: const Key('agora-card'),
        eyebrow: 'Em seguida',
        title: next.title,
        subtitle: 'às ${formatMinutes(next.startMinute)}',
        color: AppTheme.blockColor(next.kind, key),
      );
    }
    return AgoraCard(
      key: const Key('agora-card'),
      eyebrow: 'Agora',
      title: blocks.isEmpty ? 'Monte sua rotina' : 'Sem blocos pelo resto do dia',
      subtitle: blocks.isEmpty
          ? 'Use a rotina modelo e ajuste depois.'
          : 'Aproveite para as tarefas abaixo.',
      action: blocks.isEmpty
          ? OutlinedButton(
              key: const Key('apply-template'),
              onPressed: () => ref.read(routineRepositoryProvider).applyDiaUtilTemplate(),
              child: const Text('Aplicar rotina modelo'),
            )
          : null,
    );
  }
}

class _TasksSection extends ConsumerWidget {
  const _TasksSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = (ref.watch(tasksProvider).value ?? const <Task>[])
        .where((t) => t.completedAt == null)
        .take(6)
        .toList();
    final repo = ref.read(routineRepositoryProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Tarefas'),
      if (tasks.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text('Nenhuma tarefa aberta. Use o + para adicionar.'),
        ),
      for (final t in tasks)
        Dismissible(
          key: Key('task-${t.id}'),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            color: Theme.of(context).colorScheme.errorContainer,
            child: const Icon(Icons.delete_outline),
          ),
          onDismissed: (_) => repo.deleteTask(t.id),
          child: CheckboxListTile(
            key: Key('task-check-${t.id}'),
            value: false,
            onChanged: (_) => repo.setTaskDone(t.id, true),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(t.title),
            secondary: t.priority > 0
                ? const Icon(Icons.flag, size: 18, color: AppTheme.danger)
                : null,
          ),
        ),
    ]);
  }
}

class _InboxSection extends ConsumerWidget {
  const _InboxSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(inboxProvider).value ?? const <InboxItem>[];
    if (items.isEmpty) return const SizedBox.shrink();
    final areas = (ref.watch(areasProvider).value ?? const <Area>[]).where((a) => a.enabled);
    final repo = ref.read(routineRepositoryProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionTitle('Caixa de entrada (${items.length})'),
      for (final i in items.take(3))
        ListTile(
          key: Key('inbox-${i.id}'),
          dense: true,
          leading: const Icon(Icons.inbox_outlined),
          title: Text(i.content),
          trailing: PopupMenuButton<String>(
            key: Key('inbox-menu-${i.id}'),
            onSelected: (v) =>
                v == '_delete' ? repo.deleteInbox(i.id) : repo.inboxToTask(i.id, v),
            itemBuilder: (_) => [
              for (final a in areas)
                PopupMenuItem(value: a.key, child: Text('Virar tarefa em ${a.name}')),
              const PopupMenuItem(value: '_delete', child: Text('Descartar')),
            ],
          ),
        ),
    ]);
  }
}

class _HabitsSection extends ConsumerWidget {
  const _HabitsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final habits = ref.watch(habitsProvider).value ?? const <Habit>[];
    final logs = ref.watch(habitLogsProvider).value ?? const <HabitLog>[];
    final repo = ref.read(routineRepositoryProvider);
    if (habits.isEmpty) return const SizedBox.shrink();
    final today = dayOf(now);
    final start = weekStart(now);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Hábitos'),
      for (final h in habits)
        Builder(builder: (context) {
          final mine = logs.where((l) => l.habitId == h.id).map((l) => l.day).toList();
          final doneToday = mine.any((d) => dayOf(d) == today);
          final week = mine.where((d) => !dayOf(d).isBefore(start)).length;
          final streak = habitStreakDays(mine, now);
          return CheckboxListTile(
            key: Key('habit-${h.id}'),
            value: doneToday,
            onChanged: (_) => repo.toggleHabit(h.id, now),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(h.title),
            subtitle: Text('$week/${h.targetPerWeek} na semana'
                '${streak >= 2 ? ' · $streak dias seguidos' : ''}'),
          );
        }),
    ]);
  }
}

class _RoutineMissionsCard extends ConsumerWidget {
  const _RoutineMissionsCard({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider).value ?? const <Task>[];
    final logs = ref.watch(habitLogsProvider).value ?? const <HabitLog>[];
    final missions = routineMissions(
      now: now,
      taskCompletions: [for (final t in tasks) ?t.completedAt],
      habitDays: [for (final l in logs) l.day],
    );
    return Card(
      key: const Key('routine-missions'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          for (final m in missions)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Icon(m.done ? Icons.check_circle : Icons.radio_button_unchecked,
                    size: 20,
                    color: m.done ? Theme.of(context).colorScheme.primary : null),
                const SizedBox(width: 8),
                Expanded(child: Text(m.title)),
                Text('${m.current.clamp(0, m.goal)}/${m.goal}'),
              ]),
            ),
        ]),
      ),
    );
  }
}
