import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/church/church_state.dart';
import '../../../data/providers.dart';

const _titles = {
  'intention': 'Intenções de oração',
  'diary': 'Diário espiritual',
  'parish': 'Agenda paroquial',
};
const _hints = {
  'intention': 'Por quem ou pelo quê você quer rezar?',
  'diary': 'Uma linha sobre o dia diante de Deus',
  'parish': 'Missa, grupo, evento...',
};

/// Lista simples de anotações da Igreja (intenções, diário, agenda).
class ChurchNotesPage extends ConsumerStatefulWidget {
  const ChurchNotesPage({super.key, required this.kind});
  final String kind;
  @override
  ConsumerState<ChurchNotesPage> createState() => _ChurchNotesPageState();
}

class _ChurchNotesPageState extends ConsumerState<ChurchNotesPage> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final text = _c.text;
    _c.clear();
    await ref.read(churchRepositoryProvider).addNote(widget.kind, text, ref.read(clockProvider)());
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(churchNotesProvider(widget.kind)).value ?? const [];
    final repo = ref.read(churchRepositoryProvider);
    final checkable = widget.kind != 'diary';
    return Scaffold(
      appBar: AppBar(title: Text(_titles[widget.kind] ?? 'Anotações')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _c,
            decoration: InputDecoration(
              hintText: _hints[widget.kind],
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(icon: const Icon(Icons.add), tooltip: 'Adicionar', onPressed: _add),
            ),
            onSubmitted: (_) => _add(),
          ),
        ),
        Expanded(
          child: ListView(children: [
            for (final n in notes)
              Dismissible(
                key: ValueKey(n.id),
                onDismissed: (_) => repo.deleteNote(n.id),
                background: Container(color: Theme.of(context).colorScheme.errorContainer),
                child: ListTile(
                  leading: checkable
                      ? Checkbox(value: n.doneAt != null, onChanged: (v) => repo.toggleDone(n.id, v ?? false))
                      : null,
                  title: Text(n.content),
                  subtitle: Text(n.day),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}
