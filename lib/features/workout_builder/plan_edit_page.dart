import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../data/providers.dart';
import '../exercise_library/exercise_image.dart';

/// Edição do plano: renomear, dias, exercícios (adicionar, remover, reordenar,
/// séries/reps/descanso/carga/notas).
class PlanEditPage extends ConsumerStatefulWidget {
  const PlanEditPage({super.key, required this.planId});
  final String planId;

  @override
  ConsumerState<PlanEditPage> createState() => _PlanEditPageState();
}

typedef _DayData = ({PlanDay day, List<({PlanExercise item, Exercise exercise})> items});

class _PlanEditPageState extends ConsumerState<PlanEditPage> {
  WorkoutPlan? _plan;
  List<_DayData> _days = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final repo = ref.read(planRepositoryProvider);
    final plan = await repo.byId(widget.planId);
    final days = await repo.days(widget.planId);
    final data = [for (final d in days) (day: d, items: await repo.dayItems(d.id))];
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _days = data;
      _loaded = true;
    });
  }

  Future<void> _run(Future<void> Function() op) async {
    await op();
    await _reload();
  }

  Future<String?> _askText(String title, String initial) => showDialog<String>(
        context: context,
        builder: (ctx) {
          final c = TextEditingController(text: initial);
          return AlertDialog(
            title: Text(title),
            content: TextField(
                key: const Key('text-dialog-field'),
                controller: c,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
              FilledButton(
                  key: const Key('text-dialog-ok'),
                  onPressed: () => Navigator.pop(ctx, c.text.trim()),
                  child: const Text('Salvar')),
            ],
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(planRepositoryProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_plan?.name ?? 'Editar treino'),
        actions: [
          IconButton(
            key: const Key('rename-plan'),
            tooltip: 'Renomear',
            icon: const Icon(Icons.edit),
            onPressed: _plan == null
                ? null
                : () async {
                    final n = await _askText('Nome do treino', _plan!.name);
                    if (n != null && n.isNotEmpty) await _run(() => repo.rename(widget.planId, n));
                  },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        key: const Key('add-day'),
        icon: const Icon(Icons.add),
        label: const Text('Novo dia'),
        onPressed: () async {
          final n = await _askText('Nome do dia', 'Treino ${String.fromCharCode(65 + _days.length % 26)}');
          if (n != null && n.isNotEmpty) await _run(() => repo.addDay(widget.planId, n));
        },
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : _plan == null
              ? const Center(child: Text('Treino não encontrado.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  children: [
                    for (final d in _days)
                      Card(
                        key: Key('day-${d.day.name}'),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                    child: Text(d.day.name, style: theme.textTheme.titleMedium)),
                                IconButton(
                                  tooltip: 'Renomear dia',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () async {
                                    final n = await _askText('Nome do dia', d.day.name);
                                    if (n != null && n.isNotEmpty) {
                                      await _run(() => repo.renameDay(d.day.id, n));
                                    }
                                  },
                                ),
                                IconButton(
                                  key: Key('remove-day-${d.day.name}'),
                                  tooltip: 'Remover dia',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: _days.length <= 1
                                      ? null
                                      : () => _run(() => repo.removeDay(d.day.id)),
                                ),
                              ]),
                              if (d.items.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Text('Nenhum exercício neste dia.'),
                                ),
                              for (var i = 0; i < d.items.length; i++)
                                _ExerciseRow(
                                  entry: d.items[i],
                                  isFirst: i == 0,
                                  isLast: i == d.items.length - 1,
                                  onUp: () => _run(() => repo.moveExercise(d.items[i].item.id, -1)),
                                  onDown: () => _run(() => repo.moveExercise(d.items[i].item.id, 1)),
                                  onRemove: () => _run(() => repo.removeExercise(d.items[i].item.id)),
                                  onEdit: () async {
                                    final ok = await showDialog<bool>(
                                        context: context,
                                        builder: (_) => _ExerciseParamsDialog(entry: d.items[i]));
                                    if (ok == true) await _reload();
                                  },
                                ),
                              TextButton.icon(
                                key: Key('add-exercise-${d.day.name}'),
                                icon: const Icon(Icons.add),
                                label: const Text('Adicionar exercício'),
                                onPressed: () async {
                                  final ex = await showModalBottomSheet<Exercise>(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) => const _ExercisePicker(),
                                  );
                                  if (ex != null) {
                                    await _run(() => repo.addExercise(d.day.id, ex.id));
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({
    required this.entry,
    required this.isFirst,
    required this.isLast,
    required this.onUp,
    required this.onDown,
    required this.onRemove,
    required this.onEdit,
  });
  final ({PlanExercise item, Exercise exercise}) entry;
  final bool isFirst, isLast;
  final VoidCallback onUp, onDown, onRemove, onEdit;

  @override
  Widget build(BuildContext context) {
    final it = entry.item;
    return ListTile(
      key: Key('row-${entry.exercise.name}'),
      contentPadding: EdgeInsets.zero,
      leading: ExerciseImage(imagePaths: entry.exercise.imagePaths, size: 44),
      title: Text(entry.exercise.name),
      subtitle: Text('${it.sets}×${it.repsMin}-${it.repsMax} · ${it.restSeconds}s'
          '${it.targetWeightKg != null ? ' · ${it.targetWeightKg} kg' : ''}'),
      onTap: onEdit,
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
            key: Key('up-${entry.exercise.name}'),
            tooltip: 'Subir',
            icon: const Icon(Icons.arrow_upward),
            onPressed: isFirst ? null : onUp),
        IconButton(
            key: Key('down-${entry.exercise.name}'),
            tooltip: 'Descer',
            icon: const Icon(Icons.arrow_downward),
            onPressed: isLast ? null : onDown),
        IconButton(
            key: Key('remove-${entry.exercise.name}'),
            tooltip: 'Remover',
            icon: const Icon(Icons.close),
            onPressed: onRemove),
      ]),
    );
  }
}

class _ExerciseParamsDialog extends ConsumerStatefulWidget {
  const _ExerciseParamsDialog({required this.entry});
  final ({PlanExercise item, Exercise exercise}) entry;

  @override
  ConsumerState<_ExerciseParamsDialog> createState() => _ExerciseParamsDialogState();
}

class _ExerciseParamsDialogState extends ConsumerState<_ExerciseParamsDialog> {
  late final _sets = TextEditingController(text: '${widget.entry.item.sets}');
  late final _min = TextEditingController(text: '${widget.entry.item.repsMin}');
  late final _max = TextEditingController(text: '${widget.entry.item.repsMax}');
  late final _rest = TextEditingController(text: '${widget.entry.item.restSeconds}');
  late final _weight = TextEditingController(
      text: widget.entry.item.targetWeightKg?.toString() ?? '');
  late final _notes = TextEditingController(text: widget.entry.item.notes);
  String? _error;

  @override
  void dispose() {
    for (final c in [_sets, _min, _max, _rest, _weight, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final sets = int.tryParse(_sets.text);
    final min = int.tryParse(_min.text);
    final max = int.tryParse(_max.text);
    final rest = int.tryParse(_rest.text);
    final weightText = _weight.text.trim().replaceAll(',', '.');
    final weight = weightText.isEmpty ? null : double.tryParse(weightText);
    if (sets == null || min == null || max == null || rest == null ||
        sets < 1 || min < 1 || max < min || rest < 0 ||
        (weightText.isNotEmpty && (weight == null || weight < 0))) {
      setState(() => _error = 'Confira os valores (repetições máx. ≥ mín.).');
      return;
    }
    await ref.read(planRepositoryProvider).updateExercise(
          widget.entry.item.id,
          sets: sets,
          repsMin: min,
          repsMax: max,
          restSeconds: rest,
          targetWeightKg: weight,
          notes: _notes.text.trim(),
        );
    if (mounted) Navigator.pop(context, true);
  }

  Widget _num(String label, TextEditingController c, Key key, {bool decimal = false}) =>
      TextField(
        key: key,
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        decoration: InputDecoration(labelText: label),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.entry.exercise.name),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _num('Séries', _sets, const Key('p-sets')),
          Row(children: [
            Expanded(child: _num('Reps mín.', _min, const Key('p-min'))),
            const SizedBox(width: 12),
            Expanded(child: _num('Reps máx.', _max, const Key('p-max'))),
          ]),
          _num('Descanso (s)', _rest, const Key('p-rest')),
          _num('Carga alvo (kg, opcional)', _weight, const Key('p-weight'), decimal: true),
          TextField(
              key: const Key('p-notes'),
              controller: _notes,
              decoration: const InputDecoration(labelText: 'Notas')),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(key: const Key('p-save'), onPressed: _save, child: const Text('Salvar')),
      ],
    );
  }
}

class _ExercisePicker extends ConsumerStatefulWidget {
  const _ExercisePicker();

  @override
  ConsumerState<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends ConsumerState<_ExercisePicker> {
  late Stream<List<Exercise>> _stream =
      ref.read(exerciseRepositoryProvider).watch();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              key: const Key('picker-search'),
              autofocus: true,
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: 'Buscar exercício'),
              onChanged: (v) => setState(
                  () => _stream = ref.read(exerciseRepositoryProvider).watch(query: v)),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Exercise>>(
              stream: _stream,
              builder: (context, snap) {
                final list = snap.data ?? const <Exercise>[];
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) => ListTile(
                    key: Key('pick-${list[i].name}'),
                    leading: ExerciseImage(imagePaths: list[i].imagePaths, size: 40),
                    title: Text(list[i].name),
                    onTap: () => Navigator.pop(context, list[i]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
