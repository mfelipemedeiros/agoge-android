import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../core/labels.dart';
import '../../data/providers.dart';
import 'exercise_image.dart';

/// Aba "Exercícios": busca, filtros e criação de exercício personalizado.
class ExerciseLibraryPage extends ConsumerStatefulWidget {
  const ExerciseLibraryPage({super.key});

  @override
  ConsumerState<ExerciseLibraryPage> createState() => _ExerciseLibraryPageState();
}

class _ExerciseLibraryPageState extends ConsumerState<ExerciseLibraryPage> {
  String _query = '';
  String? _muscle;
  String? _equipment;

  late Stream<List<Exercise>> _stream = _open();

  Stream<List<Exercise>> _open() => ref
      .read(exerciseRepositoryProvider)
      .watch(query: _query, muscleGroup: _muscle, equipment: _equipment);

  /// Recria o stream só quando um filtro muda (não a cada build).
  void _filter(void Function() change) => setState(() {
        change();
        _stream = _open();
      });

  Future<void> _addCustom() async {
    await showDialog<void>(
        context: context, builder: (_) => const _CustomExerciseDialog());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exercícios')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        key: const Key('new-exercise'),
        onPressed: _addCustom,
        icon: const Icon(Icons.add),
        label: const Text('Novo exercício'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              key: const Key('search'),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), hintText: 'Buscar exercício'),
              onChanged: (v) => _filter(() => _query = v),
            ),
          ),
          _ChipRow(
            keyPrefix: 'muscle',
            options: muscleLabels,
            selected: _muscle,
            onChanged: (v) => _filter(() => _muscle = v),
          ),
          _ChipRow(
            keyPrefix: 'equip',
            options: equipmentLabels,
            selected: _equipment,
            onChanged: (v) => _filter(() => _equipment = v),
          ),
          Expanded(
            child: StreamBuilder<List<Exercise>>(
              stream: _stream,
              builder: (context, snap) {
                final list = snap.data;
                if (list == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (list.isEmpty) {
                  return const Center(child: Text('Nenhum exercício encontrado.'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(bottom: 96),
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final e = list[i];
                    return ListTile(
                      key: Key('ex-${e.id}'),
                      leading: ExerciseImage(imagePaths: e.imagePaths),
                      title: Text(e.name),
                      subtitle: Text(
                          '${muscleLabel(e.muscleGroup)} · ${equipmentLabel(e.equipment)}'),
                      trailing: e.isCustom ? const Icon(Icons.person, size: 16) : null,
                      onTap: () => context.push('/exercicio/${e.id}'),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ChipRow extends StatelessWidget {
  const _ChipRow({
    required this.keyPrefix,
    required this.options,
    required this.selected,
    required this.onChanged,
  });
  final String keyPrefix;
  final Map<String, String> options;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final o in options.entries)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: FilterChip(
                key: Key('$keyPrefix-${o.key}'),
                label: Text(o.value),
                selected: selected == o.key,
                onSelected: (on) => onChanged(on ? o.key : null),
              ),
            ),
        ],
      ),
    );
  }
}

class _CustomExerciseDialog extends ConsumerStatefulWidget {
  const _CustomExerciseDialog();

  @override
  ConsumerState<_CustomExerciseDialog> createState() => _CustomExerciseDialogState();
}

class _CustomExerciseDialogState extends ConsumerState<_CustomExerciseDialog> {
  final _name = TextEditingController();
  String _muscle = 'peito';
  String _equipment = 'corpo';
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Informe um nome.');
      return;
    }
    final repo = ref.read(exerciseRepositoryProvider);
    if (await repo.byNormalizedName(name) != null) {
      setState(() => _error = 'Já existe um exercício com esse nome.');
      return;
    }
    await repo.addCustom(name: name, muscleGroup: _muscle, equipment: _equipment);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Novo exercício'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            key: const Key('custom-name'),
            controller: _name,
            decoration: InputDecoration(labelText: 'Nome', errorText: _error),
          ),
          DropdownButtonFormField<String>(
            key: const Key('custom-muscle'),
            initialValue: _muscle,
            decoration: const InputDecoration(labelText: 'Grupo muscular'),
            items: [
              for (final m in muscleLabels.entries)
                DropdownMenuItem(value: m.key, child: Text(m.value)),
            ],
            onChanged: (v) => setState(() => _muscle = v!),
          ),
          DropdownButtonFormField<String>(
            key: const Key('custom-equip'),
            initialValue: _equipment,
            decoration: const InputDecoration(labelText: 'Equipamento'),
            items: [
              for (final m in equipmentLabels.entries)
                DropdownMenuItem(value: m.key, child: Text(m.value)),
            ],
            onChanged: (v) => setState(() => _equipment = v!),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(
            key: const Key('custom-save'), onPressed: _save, child: const Text('Salvar')),
      ],
    );
  }
}
