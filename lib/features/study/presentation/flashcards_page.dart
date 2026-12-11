import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../data/providers.dart';
import '../../../data/work_study_state.dart';
import '../domain/spaced_repetition.dart';

/// Cartões de uma matéria: revisar os vencidos e cadastrar novos.
class FlashcardsPage extends ConsumerStatefulWidget {
  const FlashcardsPage({super.key, required this.subjectId});
  final String subjectId;
  @override
  ConsumerState<FlashcardsPage> createState() => _FlashcardsPageState();
}

class _FlashcardsPageState extends ConsumerState<FlashcardsPage> {
  bool _reviewing = false;
  bool _showBack = false;
  final _front = TextEditingController();
  final _back = TextEditingController();

  @override
  void dispose() {
    _front.dispose();
    _back.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(clockProvider)();
    final all = (ref.watch(flashcardsProvider).value ?? const <Flashcard>[])
        .where((c) => c.subjectId == widget.subjectId)
        .toList();
    final due = all.where((c) => isDue(c.dueDay, now)).toList();
    final repo = ref.read(workStudyRepositoryProvider);

    if (_reviewing) {
      if (due.isEmpty) {
        return Scaffold(
          appBar: AppBar(title: const Text('Revisão')),
          body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Tudo revisado por hoje.'),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => setState(() => _reviewing = false), child: const Text('Voltar')),
            ]),
          ),
        );
      }
      final c = due.first;
      return Scaffold(
        appBar: AppBar(title: Text('Revisão · ${due.length} restantes')),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Expanded(
              child: Center(
                child: Text(_showBack ? c.back : c.front,
                    textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
              ),
            ),
            if (!_showBack)
              FilledButton(onPressed: () => setState(() => _showBack = true), child: const Text('Mostrar resposta'))
            else
              Row(children: [
                for (final g in Grade.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FilledButton.tonal(
                        onPressed: () async {
                          await repo.reviewCard(c, g);
                          if (mounted) setState(() => _showBack = false);
                        },
                        child: Text(g.label),
                      ),
                    ),
                  ),
              ]),
          ]),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Cartões')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: Text('Revisar (${due.length})'),
          onPressed: due.isEmpty ? null : () => setState(() => _reviewing = true),
        ),
        const SizedBox(height: 16),
        TextField(controller: _front, decoration: const InputDecoration(labelText: 'Frente', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        TextField(controller: _back, decoration: const InputDecoration(labelText: 'Verso', border: OutlineInputBorder())),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () async {
              await repo.addCard(widget.subjectId, _front.text, _back.text);
              _front.clear();
              _back.clear();
            },
            child: const Text('Adicionar cartão'),
          ),
        ),
        for (final c in all)
          Dismissible(
            key: ValueKey(c.id),
            onDismissed: (_) => repo.deleteCard(c.id),
            background: Container(color: Theme.of(context).colorScheme.errorContainer),
            child: ListTile(title: Text(c.front), subtitle: Text('Próxima revisão: ${c.dueDay}')),
          ),
      ]),
    );
  }
}
