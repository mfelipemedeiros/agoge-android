import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import 'domain/gamification.dart';

/// Missões da semana (treinos, séries e recorde), calculadas do histórico.
class MissionsCard extends ConsumerWidget {
  const MissionsCard({super.key, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(finishedSessionsProvider).value ?? const [];
    final sets = ref.watch(finishedSetsProvider).value ?? const [];
    final missions = weeklyMissions(
      now: _clock(),
      sessionDates: [for (final s in sessions) s.startedAt],
      sets: [for (final s in sets) (at: s.at, isPr: s.isPr)],
    );
    return Card(
      key: const Key('missions-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Missões da semana', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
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
          ],
        ),
      ),
    );
  }
}
