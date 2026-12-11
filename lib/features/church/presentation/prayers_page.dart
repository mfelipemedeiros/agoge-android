import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/providers.dart';
import '../domain/liturgical_calendar.dart';
import '../domain/prayers.dart';

/// Lista de orações. Também é o destino do atalho da tela de bloqueio.
class PrayersPage extends StatelessWidget {
  const PrayersPage({super.key, this.open});

  /// Id da oração a abrir expandida.
  final String? open;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Orações')),
        body: ListView(children: [
          for (final p in prayers)
            ExpansionTile(
              title: Text(p.title),
              initiallyExpanded: p.id == (open ?? 'pureza'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(p.text, style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5))],
            ),
        ]),
      );
}

/// Terço guiado: um passo por tela, com a meditação do mistério.
class RosaryPage extends ConsumerStatefulWidget {
  const RosaryPage({super.key});
  @override
  ConsumerState<RosaryPage> createState() => _RosaryPageState();
}

class _RosaryPageState extends ConsumerState<RosaryPage> {
  int _i = 0;
  late MysterySet _set = mysterySetFor(ref.read(clockProvider)());

  @override
  Widget build(BuildContext context) {
    final steps = rosarySteps(_set);
    final step = steps[_i];
    final t = Theme.of(context).textTheme;
    final last = _i == steps.length - 1;
    return Scaffold(
      appBar: AppBar(
        title: Text(_set.label),
        actions: [
          PopupMenuButton<MysterySet>(
            tooltip: 'Trocar mistérios',
            icon: const Icon(Icons.swap_horiz),
            onSelected: (s) => setState(() {
              _set = s;
              _i = 0;
            }),
            itemBuilder: (_) => [for (final s in MysterySet.values) PopupMenuItem(value: s, child: Text(s.label))],
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LinearProgressIndicator(value: (_i + 1) / steps.length),
          const SizedBox(height: 24),
          Text(step.title, style: t.titleLarge),
          if (step.meditation != null) ...[
            const SizedBox(height: 8),
            Text(step.meditation!, style: t.bodyMedium),
          ],
          const SizedBox(height: 24),
          Expanded(
            child: SingleChildScrollView(
              child: Text(prayerById(step.prayerId).text, style: t.bodyLarge?.copyWith(height: 1.5)),
            ),
          ),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                  onPressed: _i == 0 ? null : () => setState(() => _i--), child: const Text('Voltar')),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: last ? () => Navigator.of(context).maybePop() : () => setState(() => _i++),
                child: Text(last ? 'Concluir' : 'Próxima'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Exame de consciência.
class ExamenPage extends StatefulWidget {
  const ExamenPage({super.key});
  @override
  State<ExamenPage> createState() => _ExamenPageState();
}

class _ExamenPageState extends State<ExamenPage> {
  final _marked = <int>{};
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Exame de consciência')),
        body: ListView(children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Marque o que quer levar à confissão. Nada é salvo neste aparelho.'),
          ),
          for (var i = 0; i < examenQuestions.length; i++)
            CheckboxListTile(
              value: _marked.contains(i),
              title: Text(examenQuestions[i]),
              onChanged: (v) => setState(() => v == true ? _marked.add(i) : _marked.remove(i)),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(prayerById('contricao').text),
          ),
        ]),
      );
}
