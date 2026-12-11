import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/session_repository.dart';
import '../gamification/domain/gamification.dart';

typedef SessionKey = ({String planId, String dayId});

final sessionDataProvider = FutureProvider.autoDispose.family((ref, SessionKey k) async {
  final plans = ref.watch(planRepositoryProvider);
  final sessions = ref.watch(sessionRepositoryProvider);
  final session =
      await sessions.startOrResume(planId: k.planId, dayId: k.dayId);
  final items = await plans.dayItems(k.dayId);
  final last = <String, ({double weightKg, int reps})?>{
    for (final i in items)
      i.exercise.id: await sessions.lastPerformance(i.exercise.id),
  };
  return (session: session, items: items, last: last);
});

final sessionSetsProvider = StreamProvider.autoDispose.family(
    (ref, String sessionId) =>
        ref.watch(sessionRepositoryProvider).watchSets(sessionId));

double? _parseWeight(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

String fmtWeight(double w) =>
    w == w.roundToDouble() ? w.toInt().toString() : w.toString();

/// Execução do treino: séries com carga/reps, timer de descanso e resumo.
class SessionPage extends ConsumerStatefulWidget {
  const SessionPage({super.key, required this.planId, required this.dayId});
  final String planId;
  final String dayId;

  @override
  ConsumerState<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends ConsumerState<SessionPage> {
  Timer? _timer;
  int _rest = 0;

  void _startRest(int seconds) {
    _timer?.cancel();
    setState(() => _rest = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _rest = _rest - 1);
      if (_rest <= 0) {
        t.cancel();
        // Fim do descanso: vibra para avisar mesmo com a tela de lado.
        HapticFeedback.heavyImpact();
      }
    });
  }

  void _skipRest() {
    _timer?.cancel();
    setState(() => _rest = 0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _finish(String sessionId) async {
    final summary = await ref.read(sessionRepositoryProvider).finish(sessionId);
    if (!mounted) return;
    if (summary == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Nenhuma série concluída — treino descartado.')));
      context.go('/treinos');
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SummaryDialog(summary: summary),
    );
    if (mounted) context.go('/treinos');
  }

  Future<void> _discard(String sessionId) async {
    await ref.read(sessionRepositoryProvider).discard(sessionId);
    if (mounted) context.go('/treinos');
  }

  @override
  Widget build(BuildContext context) {
    final key = (planId: widget.planId, dayId: widget.dayId);
    final data = ref.watch(sessionDataProvider(key));
    return data.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => const Scaffold(body: Center(child: Text('Erro ao iniciar o treino.'))),
      data: (d) {
        final sets = ref.watch(sessionSetsProvider(d.session.id)).value ?? const [];
        return Scaffold(
          appBar: AppBar(
            title: Text('Treino · ${sets.length} séries'),
            actions: [
              PopupMenuButton<String>(
                onSelected: (_) => _discard(d.session.id),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'descartar', child: Text('Descartar treino')),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 160),
            children: [
              for (var i = 0; i < d.items.length; i++)
                _ExerciseCard(
                  index: i,
                  sessionId: d.session.id,
                  entry: d.items[i],
                  last: d.last[d.items[i].exercise.id],
                  logged: sets
                      .where((s) => s.exerciseId == d.items[i].exercise.id)
                      .toList(),
                  onSetDone: _startRest,
                ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_rest > 0)
                    ListTile(
                      key: const Key('rest-timer'),
                      leading: const Icon(Icons.timer),
                      title: Text('Descanso: ${_rest}s'),
                      trailing: TextButton(
                          onPressed: _skipRest, child: const Text('Pular')),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const Key('finish'),
                      onPressed: () => _finish(d.session.id),
                      child: const Text('Finalizar treino'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ExerciseCard extends ConsumerStatefulWidget {
  const _ExerciseCard({
    required this.index,
    required this.sessionId,
    required this.entry,
    required this.last,
    required this.logged,
    required this.onSetDone,
  });
  final int index;
  final String sessionId;
  final ({PlanExercise item, Exercise exercise}) entry;
  final ({double weightKg, int reps})? last;
  final List<SessionSet> logged;
  final void Function(int restSeconds) onSetDone;

  @override
  ConsumerState<_ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends ConsumerState<_ExerciseCard> {
  final _weight = <int, TextEditingController>{};
  final _reps = <int, TextEditingController>{};
  int _extra = 0;

  int get _total => widget.entry.item.sets + _extra;

  TextEditingController _w(int i) => _weight.putIfAbsent(
      i,
      () => TextEditingController(
          text: fmtWeight(_loggedAt(i)?.weightKg ?? widget.last?.weightKg ?? 0)));

  TextEditingController _r(int i) => _reps.putIfAbsent(
      i,
      () => TextEditingController(
          text: '${_loggedAt(i)?.reps ?? widget.last?.reps ?? widget.entry.item.repsMax}'));

  SessionSet? _loggedAt(int i) {
    for (final s in widget.logged) {
      if (s.setIndex == i) return s;
    }
    return null;
  }

  @override
  void dispose() {
    for (final c in [..._weight.values, ..._reps.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _toggle(int i) async {
    final repo = ref.read(sessionRepositoryProvider);
    final done = _loggedAt(i);
    if (done != null) {
      await repo.undoSet(done.id);
      return;
    }
    final reps = int.tryParse(_r(i).text.trim());
    final weight = _parseWeight(_w(i).text);
    if (reps == null || reps <= 0 || weight == null || weight < 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Informe carga e repetições válidas.')));
      }
      return;
    }
    await repo.logSet(
      sessionId: widget.sessionId,
      exerciseId: widget.entry.exercise.id,
      setIndex: i,
      reps: reps,
      weightKg: weight,
    );
    widget.onSetDone(widget.entry.item.restSeconds);
  }

  @override
  Widget build(BuildContext context) {
    final it = widget.entry.item;
    final last = widget.last;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.entry.exercise.name,
                style: Theme.of(context).textTheme.titleMedium),
            Text('${it.sets}×${it.repsMin}-${it.repsMax} · descanso ${it.restSeconds}s'
                '${last == null ? '' : ' · anterior: ${fmtWeight(last.weightKg)} kg × ${last.reps}'}'),
            const SizedBox(height: 8),
            for (var i = 0; i < _total; i++)
              Row(
                children: [
                  SizedBox(width: 28, child: Text('${i + 1}')),
                  Expanded(
                    child: TextField(
                      key: Key('w-${widget.index}-$i'),
                      controller: _w(i),
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'kg'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: Key('r-${widget.index}-$i'),
                      controller: _r(i),
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'reps'),
                    ),
                  ),
                  IconButton(
                    key: Key('check-${widget.index}-$i'),
                    onPressed: () => _toggle(i),
                    icon: Icon(
                      _loggedAt(i) == null
                          ? Icons.check_circle_outline
                          : Icons.check_circle,
                      color: _loggedAt(i) == null
                          ? null
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            TextButton.icon(
              key: Key('add-set-${widget.index}'),
              onPressed: () => setState(() => _extra++),
              icon: const Icon(Icons.add),
              label: const Text('Série extra'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryDialog extends StatelessWidget {
  const _SummaryDialog({required this.summary});
  final SessionSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return AlertDialog(
      title: const Text('Treino concluído!'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('+${s.xpEarned} XP · Nível ${s.level} (${levelTitle(s.level)})'
              '${s.leveledUp ? ' (subiu de nível!)' : ''}'),
          Text('${s.completedSets} séries · ${s.duration.inMinutes} min'),
          if (s.personalRecords > 0) Text('${s.personalRecords} recorde(s) pessoal(is)'),
          Text('Sequência: ${s.streakWeeks} semana(s)'),
          for (final a in s.newAchievements) Text('🏆 ${a.title}'),
        ],
      ),
      actions: [
        TextButton(
            key: const Key('summary-ok'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Ok')),
      ],
    );
  }
}
