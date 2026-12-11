import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/wellbeing_repository.dart';
import '../../../theme/app_theme.dart';
import '../../recovery/domain/recovery.dart';
import '../domain/checkin.dart';

/// Check-in da manhã (3 prioridades + intenção) ou da noite (exame curto,
/// humor/energia/ansiedade e caixa de preocupações). ADR-029.
class CheckinPage extends ConsumerStatefulWidget {
  const CheckinPage({super.key, required this.period});
  final String period;
  @override
  ConsumerState<CheckinPage> createState() => _CheckinPageState();
}

class _CheckinPageState extends ConsumerState<CheckinPage> {
  final _p = List.generate(3, (_) => TextEditingController());
  final _intention = TextEditingController();
  final _wins = TextEditingController();
  final _falls = TextEditingController();
  final _gratitude = TextEditingController();
  final _worries = TextEditingController();
  int? _mood, _energy, _anxiety;
  String _area = kAreaTrabalho;
  bool _loaded = false;
  bool _hadPriorities = false;

  bool get _morning => widget.period == kCheckinMorning;
  String get _day => dayKey(checkinDay(ref.read(clockProvider)()));

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await ref.read(wellbeingRepositoryProvider).checkin(_day, widget.period);
    if (!mounted) return;
    if (c != null) {
      final ps = WellbeingRepository.prioritiesOf(c);
      for (var i = 0; i < ps.length && i < 3; i++) {
        _p[i].text = ps[i];
      }
      _hadPriorities = ps.isNotEmpty;
      _intention.text = c.intention;
      _wins.text = c.wins;
      _falls.text = c.falls;
      _gratitude.text = c.gratitude;
      _worries.text = c.worries;
      _mood = c.mood;
      _energy = c.energy;
      _anxiety = c.anxiety;
    }
    setState(() => _loaded = true);
  }

  @override
  void dispose() {
    for (final c in [..._p, _intention, _wins, _falls, _gratitude, _worries]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final repo = ref.read(wellbeingRepositoryProvider);
    final priorities = [for (final c in _p) c.text.trim()]..removeWhere((t) => t.isEmpty);
    await repo.saveCheckin(
      day: _day,
      period: widget.period,
      priorities: priorities,
      intention: _intention.text,
      wins: _wins.text,
      falls: _falls.text,
      gratitude: _gratitude.text,
      worries: _worries.text,
      mood: _mood,
      energy: _energy,
      anxiety: _anxiety,
    );
    // As prioridades viram tarefas importantes do dia (só na primeira vez).
    if (_morning && !_hadPriorities) {
      final routine = ref.read(routineRepositoryProvider);
      final today = ref.read(clockProvider)();
      for (final t in priorities) {
        await routine.addTask(areaKey: _area, title: t, dueDate: today, priority: 1);
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_morning ? 'Bom dia. Suas prioridades estão na lista.' : 'Obrigado. Descanse bem.')));
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/inicio');
    }
  }

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(areasProvider).value ?? const <Area>[];
    return Scaffold(
      appBar: AppBar(title: Text(_morning ? 'Check-in da manhã' : 'Check-in da noite')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              key: const Key('checkin-list'),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: _morning ? _morningFields(areas) : _eveningFields(context),
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(key: const Key('checkin-save'), onPressed: _loaded ? _save : null, child: const Text('Salvar')),
        ),
      ),
    );
  }

  List<Widget> _morningFields(List<Area> areas) => [
        const Text('Três coisas que, feitas hoje, já fazem o dia valer. Pode ser menos.'),
        const SizedBox(height: 12),
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(
              key: Key('checkin-p$i'),
              controller: _p[i],
              enabled: !_hadPriorities,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: 'Prioridade ${i + 1}'),
            ),
          ),
        if (!_hadPriorities && areas.isNotEmpty)
          Wrap(spacing: 8, children: [
            for (final a in areas.where((a) => a.enabled))
              ChoiceChip(
                key: Key('checkin-area-${a.key}'),
                label: Text(a.name),
                selected: _area == a.key,
                onSelected: (_) => setState(() => _area = a.key),
              ),
          ]),
        if (_hadPriorities)
          const Text('As prioridades de hoje já estão na lista de tarefas.',
              style: TextStyle(color: AppTheme.textMuted)),
        const SizedBox(height: 16),
        TextField(
          key: const Key('checkin-intention'),
          controller: _intention,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Intenção do dia', hintText: 'Ex.: ter paciência; estar presente'),
        ),
      ];

  List<Widget> _eveningFields(BuildContext context) => [
        const Text('Um olhar curto e gentil sobre o dia.'),
        const SizedBox(height: 12),
        _field('checkin-wins', _wins, 'O que deu certo hoje?'),
        _field('checkin-falls', _falls, 'Onde tropecei? (sem culpa)'),
        _field('checkin-gratitude', _gratitude, 'Sou grato por…'),
        const SizedBox(height: 8),
        _scale('Humor', 'mood', _mood, (v) => setState(() => _mood = v)),
        _scale('Energia', 'energy', _energy, (v) => setState(() => _energy = v)),
        _scale('Ansiedade', 'anxiety', _anxiety, (v) => setState(() => _anxiety = v), low: 'calmo', high: 'muito'),
        const SizedBox(height: 16),
        Text('Caixa de preocupações', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        const Text('Escreva o que está preocupando. Fica guardado aqui; amanhã, num horário calmo, você olha de novo. Não precisa resolver agora.',
            style: TextStyle(color: AppTheme.textMuted)),
        const SizedBox(height: 8),
        _field('checkin-worries', _worries, 'Preocupações', lines: 4),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.self_improvement, color: AppTheme.accent),
          title: const Text('Exame de consciência'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/igreja/exame'),
        ),
      ];

  Widget _field(String key, TextEditingController c, String label, {int lines = 2}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: TextField(
          key: Key(key),
          controller: c,
          minLines: 1,
          maxLines: lines,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label),
        ),
      );

  Widget _scale(String label, String key, int? value, ValueChanged<int> onChanged,
          {String low = 'baixo', String high = 'alto'}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$label  ·  1 = $low, 5 = $high'),
          const SizedBox(height: 4),
          Wrap(spacing: 6, children: [
            for (var i = 1; i <= 5; i++)
              ChoiceChip(
                key: Key('checkin-$key-$i'),
                label: Text('$i'),
                selected: value == i,
                onSelected: (_) => onChanged(i),
              ),
          ]),
        ]),
      );
}
