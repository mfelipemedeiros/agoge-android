import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../data/providers.dart';
import '../../../theme/app_theme.dart';
import '../../recovery/domain/recovery.dart';
import '../../recovery/recovery_state.dart';
import '../domain/checkin.dart';

/// Cartão do check-in na hora certa (manhã até 12h; noite após 19h).
class CheckinCard extends ConsumerWidget {
  const CheckinCard({super.key, required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(checkinsProvider).value;
    if (rows == null) return const SizedBox.shrink();
    final day = dayKey(checkinDay(now));
    bool done(String p) => rows.any((DailyCheckin c) => c.day == day && c.period == p);
    final due = dueCheckin(now, morningDone: done(kCheckinMorning), eveningDone: done(kCheckinEvening));
    if (due == null) return const SizedBox.shrink();
    final morning = due == kCheckinMorning;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        key: const Key('checkin-card'),
        color: AppTheme.surfaceHigh,
        child: ListTile(
          leading: Icon(morning ? Icons.wb_sunny_outlined : Icons.nights_stay_outlined, color: AppTheme.accent),
          title: Text(morning ? 'Bom dia. Quais são suas 3 prioridades?' : 'Como foi o seu dia?'),
          subtitle: Text(morning ? 'Um minuto para começar com clareza.' : 'Um olhar curto e gentil antes de dormir.'),
          trailing: IconButton(
            key: const Key('checkin-card-routine'),
            tooltip: morning ? 'Rotina para acordar' : 'Rotina para dormir',
            icon: Icon(morning ? Icons.alarm : Icons.bedtime_outlined),
            onPressed: () => context.push('/rotina/$due'),
          ),
          onTap: () => context.push('/checkin/$due'),
        ),
      ),
    );
  }
}

/// Contador privado e discreto (só se ativado em Ajustes).
class CleanDaysCard extends ConsumerWidget {
  const CleanDaysCard({super.key, required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!(ref.watch(recoveryEnabledProvider).value ?? false)) return const SizedBox.shrink();
    final events = ref.watch(recoveryEventsProvider).value;
    if (events == null) return const SizedBox.shrink();
    final days = cleanDays(events, now);
    if (days == null) return const SizedBox.shrink();
    final next = nextMilestone(days);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        key: const Key('clean-days-card'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.push('/sos'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            const Icon(Icons.eco_outlined, size: 18, color: AppTheme.accentAlt),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                next == null ? '$days dias' : '$days ${days == 1 ? 'dia' : 'dias'} · próximo marco: $next',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.textMuted),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
