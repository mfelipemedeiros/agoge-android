import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../data/blocking/protection_state.dart';
import '../../../data/launcher/launcher_service.dart';
import '../../../data/launcher/launcher_state.dart';
import '../../../data/providers.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/components.dart';
import '../../routine/domain/day_plan.dart';
import '../domain/protection_config.dart';

const _dayLetters = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];
const _dayNames = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

const _kinds = <String, String>{
  'foco': 'Foco',
  'treino': 'Treino',
  'oracao': 'Oração',
  'descanso': 'Descanso',
  'dormir': 'Dormir',
};

/// "Todos os dias", "Seg a sex", "Sáb e dom" ou a lista ("Seg, Qua").
String daysLabel(Set<int>? days) {
  if (days == null || days.length == 7) return 'Todos os dias';
  final sorted = days.toList()..sort();
  if (sorted.join(',') == '1,2,3,4,5') return 'Seg a sex';
  if (sorted.join(',') == '6,7') return 'Sáb e dom';
  return sorted.map((d) => _dayNames[d - 1]).join(', ');
}

Color _lockColor(BlockLock l) => switch (l) {
      BlockLock.tudo => AppTheme.danger,
      BlockLock.distracoes => AppTheme.accent,
      BlockLock.nenhum => AppTheme.textMuted,
    };

/// Horários de bloqueio: os blocos da rotina com o nível de bloqueio de cada
/// um (ADR-024). Fora dos blocos (ex.: almoço) os apps ficam livres.
class LockSchedulePage extends ConsumerWidget {
  const LockSchedulePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocks = ref.watch(dayBlocksProvider).value ?? const <DayBlock>[];
    final now = ref.watch(minuteTickProvider).value ?? ref.read(clockProvider)();
    final liveNow = liveBlocks(blocks, now);
    final liveIds = {for (final b in liveNow) b.id};
    final config = ref.watch(protectionConfigProvider).value ?? const ProtectionConfig();
    final apps = ref.watch(installedAppsProvider).value ?? const [];
    final labelOf = {for (final a in apps) a.package: a.label};
    final totalNow = liveNow.any((b) => BlockLock.parse(b.lock) == BlockLock.tudo);
    final sorted = [...blocks]..sort((a, b) => a.startMinute.compareTo(b.startMinute));
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Horários de bloqueio')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('lock-add'),
        onPressed: () => showBlockEditor(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Novo horário'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
        Text(
          'Escolha o que fica bloqueado em cada horário da rotina. Fora dos horários '
          '(como o almoço), os apps ficam livres. Um horário em andamento só pode ser '
          'alterado depois que terminar.',
          style: t.bodyMedium?.copyWith(color: AppTheme.textMuted),
        ),
        if (!sorted.any((b) => BlockLock.parse(b.lock) == BlockLock.tudo)) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              key: const Key('lock-template'),
              avatar: const Icon(Icons.work_outline, size: 18),
              label: const Text('Expediente: 8h–12h e 14h–17h, seg a sex, tudo bloqueado'),
              onPressed: () => _applyWorkTemplate(context, ref, blocks),
            ),
          ),
        ],
        const SectionTitle('Horários'),
        if (sorted.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Text('Nenhum horário ainda.')),
          ),
        for (final b in sorted)
          ScheduleBlockCard(
            block: b,
            live: liveIds.contains(b.id),
            onTap: () => openBlockEditor(context, ref, b, live: liveIds.contains(b.id)),
          ),
        const SectionTitle('Liberados no bloqueio total'),
        Text(
          'Além dos essenciais (telefone, mensagens, câmera, relógio, teclado), ficam '
          'liberados estes apps e os apps fixados na área do horário '
          '(gaveta → segure o app → Favorito em ...).',
          style: t.bodySmall?.copyWith(color: AppTheme.textMuted),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in config.lockAllow)
            Chip(
              label: Text(labelOf[p] ?? p),
              onDeleted: totalNow
                  ? null
                  : () => ref.read(protectionConfigProvider.notifier).setLockAllowed(p, false),
            ),
          ActionChip(
            key: const Key('lock-allow-add'),
            avatar: const Icon(Icons.add, size: 18),
            label: const Text('Liberar app'),
            onPressed: totalNow
                ? null
                : () => _pickAllowed(context, ref, apps, config.lockAllow.toSet()),
          ),
        ]),
        if (totalNow)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Bloqueio total em andamento: a lista não muda até ele terminar.',
                style: t.bodySmall?.copyWith(color: AppTheme.danger)),
          ),
      ]),
    );
  }

  Future<void> _applyWorkTemplate(BuildContext context, WidgetRef ref, List<DayBlock> blocks) async {
    final repo = ref.read(routineRepositoryProvider);
    const weekdays = '1,2,3,4,5';
    for (final (start, end) in [(8 * 60, 12 * 60), (14 * 60, 17 * 60)]) {
      if (!context.mounted) return;
      if (!await confirmTotalLock(context, ref,
          start: start, end: end, days: {1, 2, 3, 4, 5}, areaKey: kAreaTrabalho)) {
        return;
      }
    }
    for (final (start, end) in [(8 * 60, 12 * 60), (14 * 60, 17 * 60)]) {
      final existing = blocks.where((b) =>
          b.areaId == areaIdFor(kAreaTrabalho) && b.startMinute == start && b.endMinute == end);
      if (existing.isNotEmpty) {
        final b = existing.first;
        await repo.updateBlock(b.id,
            areaKey: kAreaTrabalho,
            title: b.title,
            startMinute: start,
            endMinute: end,
            weekdays: weekdays,
            kind: b.kind,
            lock: BlockLock.tudo.wire);
      } else {
        await repo.addBlock(
            areaKey: kAreaTrabalho,
            title: 'Trabalho focado',
            startMinute: start,
            endMinute: end,
            weekdays: weekdays,
            lock: BlockLock.tudo.wire);
      }
    }
  }

  Future<void> _pickAllowed(
      BuildContext context, WidgetRef ref, List<InstalledApp> apps, Set<String> current) async {
    final list = [...apps]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.7,
        child: ListView(children: [
          for (final a in list)
            if (!current.contains(a.package))
              ListTile(
                title: Text(a.label),
                onTap: () => Navigator.pop(ctx, a.package),
              ),
        ]),
      ),
    );
    if (chosen != null) {
      await ref.read(protectionConfigProvider.notifier).setLockAllowed(chosen, true);
    }
  }
}

/// Se o bloqueio total [start]–[end] já vai valer (agora ou em até 10 min),
/// mostra o que continua abrindo e pede confirmação: depois de começar, ele não
/// pode ser desfeito. Retorna `true` para seguir (ou se não começa logo).
Future<bool> confirmTotalLock(BuildContext context, WidgetRef ref,
    {required int start, required int end, required Set<int>? days, required String areaKey}) async {
  final now = ref.read(clockProvider)();
  final at = spanStartsWithin(start: start, end: end, days: days, now: now);
  if (at == null) return true;
  final config = ref.read(protectionConfigProvider).value ?? const ProtectionConfig();
  final areaApps = ref.read(launcherStateProvider).value?.areaApps[areaKey] ?? const <String>[];
  final labelOf = {
    for (final a in ref.read(installedAppsProvider).value ?? const <InstalledApp>[]) a.package: a.label
  };
  final allowed = {...config.lockAllow, ...areaApps}.map((p) => labelOf[p] ?? p).toList()..sort();
  final startsNow = !at.isAfter(DateTime(now.year, now.month, now.day, now.hour, now.minute));
  final when = startsNow ? 'já começa agora' : 'começa às ${formatMinutes(minutesOfDay(at))}';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final t = Theme.of(ctx).textTheme;
      return AlertDialog(
        key: const Key('lock-confirm'),
        title: const Text('Ativar bloqueio total?'),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Este bloqueio $when e vai até ${formatMinutes(end)}. Depois de começar, '
                'não dá para desfazer até ele terminar.'),
            const SizedBox(height: 12),
            Text('Vai continuar abrindo:', style: t.labelLarge),
            const SizedBox(height: 4),
            const Text('• Telefone, mensagens, câmera, relógio, teclado e Ajustes'),
            for (final a in allowed) Text('• $a'),
            if (allowed.isEmpty)
              Text('Nenhum outro app liberado. Se precisar do WhatsApp, do e-mail ou de '
                  'outro app no trabalho, libere antes.',
                  style: t.bodyMedium?.copyWith(color: AppTheme.danger)),
            const SizedBox(height: 12),
            Text('Todo o resto fica bloqueado. "Preciso abrir" continua valendo, com o '
                'limite de vezes por dia.',
                style: t.bodySmall?.copyWith(color: AppTheme.textMuted)),
          ]),
        ),
        actions: [
          TextButton(
            key: const Key('lock-confirm-cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Revisar'),
          ),
          FilledButton(
            key: const Key('lock-confirm-ok'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ativar bloqueio'),
          ),
        ],
      );
    },
  );
  return ok ?? false;
}

/// Abre o editor do horário, exceto se ele estiver em andamento com bloqueio:
/// esse só muda depois que terminar (não dá para afrouxar no meio).
void openBlockEditor(BuildContext context, WidgetRef ref, DayBlock b, {required bool live}) {
  if (live && BlockLock.parse(b.lock) != BlockLock.nenhum) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Este horário está em andamento. Dá para alterar quando terminar.')));
    return;
  }
  showBlockEditor(context, ref, block: b);
}

/// Cartão de um horário: nome, faixa, dias, "AGORA" e o nível de bloqueio.
class ScheduleBlockCard extends StatelessWidget {
  const ScheduleBlockCard(
      {super.key, required this.block, required this.live, required this.onTap, this.areaName});
  final DayBlock block;
  final String? areaName;
  final bool live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final lock = BlockLock.parse(block.lock);
    final color = _lockColor(lock);
    final t = Theme.of(context).textTheme;
    return Card(
      key: Key('lock-block-${block.id}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(block.title, style: t.titleMedium)),
                  if (live) ...[
                    const SizedBox(width: 8),
                    const _Badge('AGORA', AppTheme.accentAlt),
                  ],
                ]),
                const SizedBox(height: 4),
                Text(
                  '${formatMinutes(block.startMinute)}–${formatMinutes(block.endMinute)} · '
                  '${daysLabel(blockDays(block))}${areaName == null ? '' : ' · $areaName'}',
                  style: t.bodyMedium?.copyWith(
                      color: AppTheme.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            _Badge(switch (lock) {
              BlockLock.tudo => 'Tudo bloqueado',
              BlockLock.distracoes => 'Distrações',
              BlockLock.nenhum => 'Livre',
            }, color),
          ]),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(text,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, letterSpacing: 0.4)),
      );
}

/// Editor de um horário (novo ou existente).
Future<void> showBlockEditor(BuildContext context, WidgetRef ref, {DayBlock? block}) async {
  final areas = (ref.read(areasProvider).value ?? const <Area>[]).where((a) => a.enabled).toList();
  final keyById = {for (final a in areas) a.id: a.key};
  final title = TextEditingController(text: block?.title ?? '');
  var area = block == null ? kAreaTrabalho : (keyById[block.areaId] ?? kAreaTrabalho);
  if (areas.isNotEmpty && !areas.any((a) => a.key == area)) area = areas.first.key;
  var days = blockDays(block ?? _blank) ?? {1, 2, 3, 4, 5, 6, 7};
  if (block == null) days = {1, 2, 3, 4, 5};
  var start = block?.startMinute ?? 8 * 60;
  var end = block?.endMinute ?? 12 * 60;
  var kind = block?.kind ?? 'foco';
  var lock = block == null ? BlockLock.tudo : BlockLock.parse(block.lock);

  Future<int?> pickTime(BuildContext ctx, int minutes) async {
    final t = await showTimePicker(
      context: ctx,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
      builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    return t == null ? null : t.hour * 60 + t.minute;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final repo = ref.read(routineRepositoryProvider);
      Future<void> save() async {
        final name = title.text.trim().isEmpty ? 'Horário' : title.text.trim();
        final wd = encodeDays(days);
        final wasTotal = block != null && BlockLock.parse(block.lock) == BlockLock.tudo &&
            block.startMinute == start && block.endMinute == end && encodeDays(blockDays(block)) == wd;
        if (lock == BlockLock.tudo && !wasTotal &&
            !await confirmTotalLock(ctx, ref, start: start, end: end, days: days, areaKey: area)) {
          return;
        }
        if (block == null) {
          await repo.addBlock(
              areaKey: area,
              title: name,
              startMinute: start,
              endMinute: end,
              kind: kind,
              weekdays: wd,
              lock: lock.wire);
        } else {
          await repo.updateBlock(block.id,
              areaKey: area,
              title: name,
              startMinute: start,
              endMinute: end,
              weekdays: wd,
              kind: kind,
              lock: lock.wire);
        }
        if (ctx.mounted) Navigator.pop(ctx);
      }

      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(block == null ? 'Novo horário' : 'Editar horário',
                style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              key: const Key('lock-title'),
              controller: title,
              decoration: const InputDecoration(hintText: 'Nome (ex.: Trabalho)'),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('lock-start'),
                  onPressed: () async {
                    final m = await pickTime(ctx, start);
                    if (m != null) set(() => start = m);
                  },
                  child: Text('Início ${formatMinutes(start)}'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  key: const Key('lock-end'),
                  onPressed: () async {
                    final m = await pickTime(ctx, end);
                    if (m != null) set(() => end = m);
                  },
                  child: Text('Fim ${formatMinutes(end)}'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (var d = 1; d <= 7; d++)
                SizedBox(
                  width: 40,
                  height: 40,
                  child: FilterChip(
                    key: Key('lock-day-$d'),
                    padding: EdgeInsets.zero,
                    labelPadding: EdgeInsets.zero,
                    showCheckmark: false,
                    shape: const CircleBorder(),
                    label: SizedBox(width: 32, child: Center(child: Text(_dayLetters[d - 1]))),
                    selected: days.contains(d),
                    onSelected: (on) => set(() {
                      final next = {...days};
                      on ? next.add(d) : next.remove(d);
                      if (next.isNotEmpty) days = next;
                    }),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            Text('Bloquear', style: Theme.of(ctx).textTheme.labelLarge),
            const SizedBox(height: 4),
            RadioGroup<BlockLock>(
              groupValue: lock,
              onChanged: (v) => set(() => lock = v ?? lock),
              child: Column(children: [
                for (final l in BlockLock.values)
                  RadioListTile<BlockLock>(
                    key: Key('lock-level-${l.name}'),
                    contentPadding: EdgeInsets.zero,
                    value: l,
                    title: Text(l.label),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: area,
                  decoration: const InputDecoration(labelText: 'Área'),
                  items: [
                    for (final a in areas) DropdownMenuItem(value: a.key, child: Text(a.name)),
                  ],
                  onChanged: (v) => set(() => area = v ?? area),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _kinds.containsKey(kind) ? kind : 'foco',
                  decoration: const InputDecoration(labelText: 'Tipo'),
                  items: [
                    for (final e in _kinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => set(() => kind = v ?? kind),
                ),
              ),
            ]),
            const SizedBox(height: 20),
            FilledButton(key: const Key('lock-save'), onPressed: save, child: const Text('Salvar')),
            if (block != null) ...[
              const SizedBox(height: 8),
              TextButton(
                key: const Key('lock-delete'),
                style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
                onPressed: () async {
                  await repo.deleteBlock(block.id);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Excluir horário'),
              ),
            ],
          ]),
        ),
      );
    }),
  );
  // O controller não é descartado aqui: a folha ainda anima a saída com ele.
}

final _blank = DayBlock(
  id: '',
  updatedAt: DateTime(2026),
  areaId: '',
  title: '',
  startMinute: 0,
  endMinute: 0,
  kind: 'foco',
);
