import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/work_study_state.dart';
import '../domain/pomodoro.dart';

/// Pomodoro (foco). Parâmetros opcionais: matéria e tarefa.
class FocusPage extends ConsumerStatefulWidget {
  const FocusPage({super.key, this.subjectId, this.taskId});
  final String? subjectId;
  final String? taskId;
  @override
  ConsumerState<FocusPage> createState() => _FocusPageState();
}

class _FocusPageState extends ConsumerState<FocusPage> {
  String _fmt(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(focusControllerProvider);
    final c = ref.read(focusControllerProvider.notifier);
    final t = Theme.of(context).textTheme;
    final total = FocusController.config.durationOf(f.phase).inSeconds;
    return Scaffold(
      appBar: AppBar(title: Text(f.active ? f.phase.label : 'Foco')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (!f.active) ...[
            Text('${FocusController.config.focusMin} min de foco, '
                '${FocusController.config.shortMin} de pausa.',
                style: t.titleMedium),
            const SizedBox(height: 8),
            const Text('O modo Foco liga os bloqueios enquanto você trabalha.', textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Começar'),
              onPressed: () => c.start(subjectId: widget.subjectId, taskId: widget.taskId),
            ),
          ] else ...[
            SizedBox(
              width: 220,
              height: 220,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: total == 0 ? 0 : 1 - f.remaining.inSeconds / total,
                    strokeWidth: 8,
                  ),
                ),
                Text(_fmt(f.remaining), style: t.displayMedium),
              ]),
            ),
            const SizedBox(height: 16),
            Text('Focos concluídos: ${f.completedFocus}'
                '${f.lastXp != null ? ' · +${f.lastXp} XP' : ''}'),
            const SizedBox(height: 24),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton.filledTonal(
                tooltip: f.running ? 'Pausar' : 'Retomar',
                icon: Icon(f.running ? Icons.pause : Icons.play_arrow),
                onPressed: f.running ? c.pause : c.resume,
              ),
              const SizedBox(width: 16),
              IconButton.outlined(
                tooltip: f.phase == PomodoroPhase.focus ? 'Pular para a pausa' : 'Pular pausa',
                icon: const Icon(Icons.skip_next),
                onPressed: c.skip,
              ),
              const SizedBox(width: 16),
              IconButton.outlined(
                tooltip: 'Encerrar',
                icon: const Icon(Icons.stop),
                onPressed: () async {
                  await c.stop();
                  if (context.mounted && context.canPop()) context.pop();
                },
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}
