import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../gamification/domain/gamification.dart';
import 'domain/progress_stats.dart';

String fmtDate(DateTime d) {
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year}';
}

String fmtVolume(double kg) =>
    kg >= 1000 ? '${(kg / 1000).toStringAsFixed(1)} t' : '${kg.round()} kg';

/// Barras simples (valor relativo ao maior), sem dependência de gráficos.
class MiniBarChart extends StatelessWidget {
  const MiniBarChart({super.key, required this.values, required this.labels});
  final List<double> values;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final max = values.fold(0.0, (a, b) => b > a ? b : a);
    final color = Theme.of(context).colorScheme.primary;
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    key: Key('bar-$i'),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: max == 0 ? 2 : 2 + 80 * values[i] / max,
                    color: values[i] == 0 ? color.withValues(alpha: 0.25) : color,
                  ),
                  const SizedBox(height: 4),
                  Text(labels[i], style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Aba "Progresso": totais, volume semanal, conquistas e histórico.
class ProgressPage extends ConsumerWidget {
  const ProgressPage({super.key, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sets = ref.watch(finishedSetsProvider).value ?? const [];
    final sessions = ref.watch(finishedSessionsProvider).value ?? const [];
    final dayNames = ref.watch(dayNamesProvider).value ?? const {};
    final unlocked = (ref.watch(unlockedProvider).value ?? const [])
        .map((u) => u.achievementKey)
        .toSet();
    final t = totals(sets);
    final weeks = weeklyVolume(sets, now: _clock());
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Progresso')),
      body: sessions.isEmpty
          ? const Center(
              child: Text('Conclua seu primeiro treino para ver o progresso.'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _Stat('Treinos', '${sessions.length}'),
                  _Stat('Séries', '${t.sets}'),
                  _Stat('Volume', fmtVolume(t.volumeKg)),
                  _Stat('Recordes', '${t.records}'),
                ]),
                const SizedBox(height: 16),
                Text('Volume por semana', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                MiniBarChart(
                  values: [for (final w in weeks) w.volumeKg],
                  labels: [
                    for (final w in weeks)
                      '${w.weekStart.day.toString().padLeft(2, '0')}/${w.weekStart.month.toString().padLeft(2, '0')}'
                  ],
                ),
                const SizedBox(height: 16),
                Text('Conquistas', style: theme.textTheme.titleMedium),
                for (final a in achievements)
                  ListTile(
                    dense: true,
                    leading: Icon(
                        unlocked.contains(a.key) ? Icons.emoji_events : Icons.lock_outline),
                    title: Text(a.title),
                    subtitle: Text(a.description),
                  ),
                const SizedBox(height: 8),
                Text('Histórico', style: theme.textTheme.titleMedium),
                for (final s in sessions)
                  ListTile(
                    key: Key('hist-${s.id}'),
                    title: Text('${dayNames[s.dayId] ?? 'Treino'} · ${fmtDate(s.startedAt)}'),
                    subtitle: Text(
                        '${sets.where((x) => x.sessionId == s.id).length} séries · +${s.xpEarned} XP'),
                  ),
              ],
            ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 160,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: Theme.of(context).textTheme.headlineSmall),
              Text(label),
            ]),
          ),
        ),
      );
}
