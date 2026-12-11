import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/work_study_state.dart';
import '../../theme/components.dart';
import '../../data/blocking/protection_state.dart';
import '../checkin/domain/checkin.dart';
import '../protection/domain/usage_trend.dart';
import '../recovery/domain/recovery.dart';
import 'weekly_review.dart';

/// Revisão semanal: números da semana e uma reflexão curta (vai para a captura rápida).
class ReviewPage extends ConsumerStatefulWidget {
  const ReviewPage({super.key});
  @override
  ConsumerState<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<ReviewPage> {
  final _controllers = [for (final _ in reviewPrompts) TextEditingController()];
  bool _saved = false;

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final areas = ref.watch(areasProvider).value ?? const <Area>[];
    final keyById = {for (final a in areas) a.id: a.key};
    final events = ref.watch(activityEventsProvider).value ?? const <ActivityEvent>[];
    final sessions = ref.watch(focusSessionsProvider).value ?? const <FocusSession>[];
    final r = buildWeeklyReview(
      now: now,
      events: [
        for (final e in events.where((e) => e.deletedAt == null))
          (at: e.occurredAt, areaKey: keyById[e.areaId] ?? '', xp: e.xp, kind: e.kind),
      ],
      focus: [for (final s in sessions) (at: s.startedAt, minutes: s.minutes)],
    );
    final names = {for (final a in areas) a.key: a.name};
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Revisão da semana')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${r.totalXp} XP', style: t.displaySmall),
        const SizedBox(height: 8),
        Text('${r.focusMinutes} min de foco · ${r.tasksDone} tarefas · '
            '${r.habitDays} hábitos · ${r.workouts} treinos'),
        const SectionTitle('XP por área'),
        if (r.xpByArea.isEmpty) const Text('Nada registrado ainda.'),
        for (final e in r.xpByArea.entries)
          ListTile(dense: true, title: Text(names[e.key] ?? e.key), trailing: Text('${e.value} XP')),
        const SectionTitle('Como você esteve'),
        _CheckinSummaryView(now: now),
        _UnlockTrendView(now: now),
        const SectionTitle('Reflexão'),
        for (var i = 0; i < reviewPrompts.length; i++) ...[
          Text(reviewPrompts[i], style: t.titleSmall),
          const SizedBox(height: 4),
          TextField(controller: _controllers[i], maxLines: 2, decoration: const InputDecoration(border: OutlineInputBorder())),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: _saved
              ? null
              : () async {
                  final text = [
                    for (var i = 0; i < reviewPrompts.length; i++)
                      if (_controllers[i].text.trim().isNotEmpty)
                        '${reviewPrompts[i]} ${_controllers[i].text.trim()}',
                  ].join('\n');
                  if (text.isNotEmpty) await ref.read(routineRepositoryProvider).addInbox('Revisão semanal:\n$text');
                  if (mounted) setState(() => _saved = true);
                },
          child: Text(_saved ? 'Salvo na captura rápida' : 'Salvar reflexão'),
        ),
      ]),
    );
  }
}

class _CheckinSummaryView extends ConsumerWidget {
  const _CheckinSummaryView({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final from = dayKey(now.subtract(const Duration(days: 7)));
    final rows = (ref.watch(checkinsProvider).value ?? const <DailyCheckin>[])
        .where((c) => c.day.compareTo(from) > 0);
    final s = summarize([
      for (final c in rows) (day: c.day, period: c.period, mood: c.mood, energy: c.energy, anxiety: c.anxiety),
    ]);
    if (s.count == 0) {
      return const Text('Faça o check-in da noite para ver aqui como você esteve.', key: Key('review-checkins'));
    }
    String f(double? v) => v == null ? '–' : v.toStringAsFixed(1).replaceAll('.', ',');
    final trend = anxietyTrendLabel(s.anxietyTrend);
    return Column(key: const Key('review-checkins'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${s.count} check-in(s) da noite · humor ${f(s.mood)} · energia ${f(s.energy)} · ansiedade ${f(s.anxiety)} (de 1 a 5)'),
      if (trend != null) ...[const SizedBox(height: 4), Text(trend)],
    ]);
  }
}

final _unlockHistoryProvider = FutureProvider.autoDispose(
    (ref) => ref.watch(protectionServiceProvider).unlockHistory());

class _UnlockTrendView extends ConsumerWidget {
  const _UnlockTrendView({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = ref.watch(_unlockHistoryProvider).value;
    final label = h == null ? null : unlockTrendLabel(summarizeUnlocks(h, now));
    if (label == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(label, key: const Key('review-unlocks')),
    );
  }
}
