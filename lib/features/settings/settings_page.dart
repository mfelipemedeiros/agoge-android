import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../data/launcher/launcher_state.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/components.dart';
import '../launcher/launcher_home_page.dart';
import '../profile/reminders_tile.dart';
import '../protection/presentation/lock_schedule_page.dart';
import '../checkin/checkin_reminders.dart';
import '../recovery/recovery_state.dart';
import '../routine/domain/day_plan.dart';
import '../routine/domain/routine_templates.dart';

/// Ajustes: um lugar só para mexer na rotina, nas áreas, na tela inicial, na
/// proteção, no treino e nos dados. Cada item leva à tela que já faz o trabalho.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocks = ref.watch(dayBlocksProvider).value ?? const <DayBlock>[];
    final habits = ref.watch(habitsProvider).value ?? const <Habit>[];
    final areas = ref.watch(areasProvider).value ?? const <Area>[];
    final mode = ref.watch(effectiveModeProvider);
    final launcher = ref.read(launcherServiceProvider);
    final repo = ref.read(routineRepositoryProvider);

    Widget nav(String key, IconData icon, String title, String? subtitle, String path) => ListTile(
          key: Key('settings-$key'),
          leading: Icon(icon),
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(path),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
        const SectionTitle('Rotina'),
        Card(
          child: Column(children: [
            nav('rotina', Icons.view_agenda_outlined, 'Horários e hábitos',
                '${blocks.length} horário(s) · ${habits.length} hábito(s)', '/ajustes/rotina'),
            nav('bloqueio', Icons.lock_clock_outlined, 'Horários de bloqueio',
                'O que fica bloqueado em cada horário', '/protecao/horarios'),
            nav('revisao', Icons.insights, 'Revisão da semana', null, '/revisao'),
          ]),
        ),
        const SectionTitle('Bem-estar'),
        Card(
          child: Column(children: [
            nav('sos', Icons.spa_outlined, 'SOS', 'Respirar, aterrar, rezar e pedir ajuda', '/sos'),
            nav('rotina-manha', Icons.alarm, 'Rotina para acordar', 'Começar o dia sem tela', '/rotina/manha'),
            nav('rotina-noite', Icons.bedtime_outlined, 'Rotina para dormir', 'Celular longe da cama', '/rotina/noite'),
            nav('checkin-manha', Icons.wb_sunny_outlined, 'Check-in da manhã', '3 prioridades e a intenção do dia', '/checkin/manha'),
            nav('checkin-noite', Icons.nights_stay_outlined, 'Check-in da noite', 'Exame curto e caixa de preocupações', '/checkin/noite'),
            SwitchListTile(
              key: const Key('settings-checkin-reminders'),
              secondary: const Icon(Icons.notifications_none),
              title: const Text('Lembrar do check-in'),
              subtitle: const Text('7h30 e 21h, sem som de alerta. Opcional.'),
              value: ref.watch(checkinRemindersProvider).value ?? false,
              onChanged: (v) => ref.read(checkinRemindersProvider.notifier).set(v),
            ),
            const CleanDaysSwitch(),
          ]),
        ),
        const SectionTitle('Áreas'),
        Card(
          child: Column(children: [
            for (final a in areas)
              SwitchListTile(
                key: Key('settings-area-${a.key}'),
                secondary: Icon(AppTheme.areaIcon(a.key), color: AppTheme.areaColor(a.key)),
                title: Text(a.name),
                value: a.enabled,
                onChanged: (on) => repo.setAreaEnabled(a.key, on),
              ),
          ]),
        ),
        const SectionTitle('Tela inicial'),
        Card(
          child: Column(children: [
            ListTile(
              key: const Key('settings-mode'),
              leading: Icon(modeIcon(mode)),
              title: const Text('Modo'),
              subtitle: Text(mode.label),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => pickAppMode(context, ref),
            ),
            nav('gaveta', Icons.apps, 'Apps e dock', 'Segure um app para fixar no dock', '/gaveta'),
            if (launcher.isSupported)
              ListTile(
                key: const Key('settings-default-home'),
                leading: const Icon(Icons.home_outlined),
                title: const Text('Definir como tela inicial'),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: launcher.openLauncherSettings,
              ),
          ]),
        ),
        const SectionTitle('Proteção'),
        Card(
          child: Column(children: [
            nav('protecao', Icons.shield_outlined, 'Proteção', 'Status, filtro e permissões', '/protecao'),
            nav('apps', Icons.block, 'Apps bloqueados', null, '/protecao/apps'),
            nav('videos', Icons.smart_display_outlined, 'Vídeos curtos', null, '/protecao/videos-curtos'),
            nav('uso', Icons.hourglass_bottom, 'Uso do celular', null, '/protecao/uso'),
          ]),
        ),
        const SectionTitle('Treino'),
        Card(
          child: Column(children: [
            // /treinos é aba do shell: `go`, não `push` (evita o shell duas vezes na pilha).
            ListTile(
              key: const Key('settings-treinos'),
              leading: const Icon(Icons.fitness_center),
              title: const Text('Treinos'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/treinos'),
            ),
            nav('perfil', Icons.edit_outlined, 'Editar respostas do treino', null, '/perfil/editar'),
          ]),
        ),
        const RemindersTile(),
        const SectionTitle('Dados'),
        Card(
          child: Column(children: [
            nav('backup', Icons.backup_outlined, 'Backup', null, '/backup'),
            nav('creditos', Icons.info_outline, 'Créditos e licenças', null, '/creditos'),
          ]),
        ),
      ]),
    );
  }
}

/// Rotina: horários do dia (com edição) e hábitos (adicionar/remover).
class RoutineSettingsPage extends ConsumerWidget {
  const RoutineSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocks = ref.watch(dayBlocksProvider).value ?? const <DayBlock>[];
    final habits = ref.watch(habitsProvider).value ?? const <Habit>[];
    final areas = ref.watch(areasProvider).value ?? const <Area>[];
    final now = ref.watch(minuteTickProvider).value ?? ref.read(clockProvider)();
    final liveIds = {for (final b in liveBlocks(blocks, now)) b.id};
    final sorted = [...blocks]..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    final areaName = {for (final a in areas) a.id: a.name};
    final repo = ref.read(routineRepositoryProvider);
    final missing = habitTemplates.where((t) => !habits.any((h) => h.templateKey == t.key)).toList();
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Horários e hábitos')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('routine-add-block'),
        onPressed: () => showBlockEditor(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Novo horário'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 96), children: [
        const SectionTitle('Horários do dia'),
        if (sorted.isEmpty) ...[
          Text('Nenhum horário ainda.', style: t.bodyMedium?.copyWith(color: AppTheme.textMuted)),
          const SizedBox(height: 8),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            key: const Key('routine-template'),
            avatar: const Icon(Icons.auto_awesome_outlined, size: 18),
            label: const Text('Completar com a rotina modelo'),
            onPressed: repo.applyDiaUtilTemplate,
          ),
        ),
        if (areas.any((a) => a.key == kAreaHobby && a.enabled) &&
            !blocks.any((b) => b.areaId == areaIdFor(kAreaHobby)))
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              key: const Key('routine-hobby'),
              avatar: Icon(AppTheme.areaIcon(kAreaHobby), size: 18),
              label: const Text('Hobby: sáb e dom, 15h–17h'),
              onPressed: () => repo.addBlock(
                  areaKey: kAreaHobby,
                  title: 'Hobby',
                  startMinute: 15 * 60,
                  endMinute: 17 * 60,
                  kind: 'descanso',
                  weekdays: '6,7'),
            ),
          ),
        const SizedBox(height: 8),
        for (final b in sorted)
          ScheduleBlockCard(
            block: b,
            live: liveIds.contains(b.id),
            areaName: areaName[b.areaId],
            onTap: () => openBlockEditor(context, ref, b, live: liveIds.contains(b.id)),
          ),
        const SectionTitle('Hábitos'),
        Card(
          child: Column(children: [
            for (final h in habits)
              ListTile(
                key: Key('routine-habit-${h.id}'),
                title: Text(h.title),
                subtitle: Text('${areaName[h.areaId] ?? ''} · meta ${h.targetPerWeek}x por semana'),
                trailing: IconButton(
                  key: Key('routine-habit-del-${h.id}'),
                  tooltip: 'Remover',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => repo.deleteHabit(h.id),
                ),
              ),
            ListTile(
              key: const Key('routine-habit-add'),
              leading: const Icon(Icons.add),
              title: const Text('Novo hábito'),
              onTap: () => _addHabit(context, ref, areas.where((a) => a.enabled).toList()),
            ),
          ]),
        ),
        if (missing.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Sugestões', style: t.labelLarge),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in missing)
              ActionChip(
                key: Key('routine-suggest-${m.key}'),
                avatar: const Icon(Icons.add, size: 16),
                label: Text(m.title),
                onPressed: () => repo.addHabitTemplates([m.key]),
              ),
          ]),
        ],
      ]),
    );
  }

  Future<void> _addHabit(BuildContext context, WidgetRef ref, List<Area> areas) async {
    final title = TextEditingController();
    var area = areas.isEmpty ? kAreaIgreja : areas.first.key;
    var target = 7;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text('Novo hábito', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              key: const Key('habit-title'),
              controller: title,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Ex.: Ler 10 páginas'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: area,
              decoration: const InputDecoration(labelText: 'Área'),
              items: [for (final a in areas) DropdownMenuItem(value: a.key, child: Text(a.name))],
              onChanged: (v) => set(() => area = v ?? area),
            ),
            const SizedBox(height: 12),
            Row(children: [
              const Expanded(child: Text('Vezes por semana')),
              IconButton(
                onPressed: target > 1 ? () => set(() => target--) : null,
                icon: const Icon(Icons.remove),
              ),
              Text('$target', key: const Key('habit-target')),
              IconButton(
                key: const Key('habit-target-plus'),
                onPressed: target < 7 ? () => set(() => target++) : null,
                icon: const Icon(Icons.add),
              ),
            ]),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('habit-save'),
              onPressed: () async {
                if (title.text.trim().isEmpty) return;
                await ref
                    .read(routineRepositoryProvider)
                    .addHabit(areaKey: area, title: title.text, targetPerWeek: target);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Salvar'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Liga/desliga o contador privado de dias limpos (ADR-028).
class CleanDaysSwitch extends ConsumerWidget {
  const CleanDaysSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(recoveryEnabledProvider).value ?? false;
    return SwitchListTile(
      key: const Key('settings-clean-days'),
      secondary: const Icon(Icons.eco_outlined),
      title: const Text('Contador de dias limpos'),
      subtitle: const Text('Privado: só neste aparelho, fora do backup, sem pontos.'),
      value: on,
      onChanged: (v) async {
        if (!v) {
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Desligar o contador?'),
              content: const Text('O histórico de dias será apagado deste aparelho.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
                TextButton(
                    key: const Key('clean-days-off-ok'),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Desligar')),
              ],
            ),
          );
          if (ok != true) return;
        }
        await ref.read(recoveryEnabledProvider.notifier).set(v);
      },
    );
  }
}
