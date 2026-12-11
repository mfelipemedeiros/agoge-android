import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/providers.dart';
import '../../../theme/app_theme.dart';
import '../../recovery/domain/recovery.dart';
import '../domain/checkin.dart';

/// Passos padrão (editáveis). Cada passo pode ter um atalho para uma tela.
const defaultRoutineSteps = <String, List<String>>{
  kCheckinMorning: [
    'Levantar sem pegar o celular',
    'Beber um copo de água',
    'Oração da manhã',
    'Check-in: 3 prioridades do dia',
    'Alongar ou caminhar 5 minutos',
  ],
  kCheckinEvening: [
    'Deixar o celular carregando longe da cama',
    'Check-in da noite e caixa de preocupações',
    'Exame de consciência ou terço',
    'Respirar devagar por 2 minutos',
    'Luz baixa, sem telas',
  ],
};

/// Atalho de um passo pelo texto (passos editados sem essas palavras não têm atalho).
String? routineStepRoute(String period, String step) {
  final s = step.toLowerCase();
  if (s.contains('check-in')) return '/checkin/$period';
  if (s.contains('exame')) return '/igreja/exame';
  if (s.contains('terço')) return '/igreja/terco';
  if (s.contains('oração')) return '/igreja/oracoes';
  if (s.contains('respirar')) return '/sos';
  return null;
}

String _stepsKey(String period) => 'routine_${period}_steps';
String _doneKey(String period, String day) => 'routine_${period}_done_$day';

/// Rotina para acordar (`/rotina/manha`) e para dormir (`/rotina/noite`), ADR-031.
/// Lista simples, sem pontos nem "sequência": só o progresso do dia.
class RoutineChecklistPage extends ConsumerStatefulWidget {
  const RoutineChecklistPage({super.key, required this.period});
  final String period;
  @override
  ConsumerState<RoutineChecklistPage> createState() => _RoutineChecklistPageState();
}

class _RoutineChecklistPageState extends ConsumerState<RoutineChecklistPage> {
  List<String>? _steps;
  Set<int> _done = {};
  bool _editing = false;

  bool get _morning => widget.period == kCheckinMorning;
  String get _day => dayKey(checkinDay(ref.read(clockProvider)()));

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = ref.read(settingsRepositoryProvider);
    final raw = await s.get(_stepsKey(widget.period));
    final done = await s.get(_doneKey(widget.period, _day));
    if (!mounted) return;
    setState(() {
      _steps = raw == null || raw.isEmpty
          ? [...defaultRoutineSteps[widget.period]!]
          : (jsonDecode(raw) as List).cast<String>();
      _done = done == null ? {} : (jsonDecode(done) as List).cast<int>().toSet();
    });
  }

  Future<void> _saveSteps() =>
      ref.read(settingsRepositoryProvider).set(_stepsKey(widget.period), jsonEncode(_steps));

  Future<void> _toggle(int i, bool on) async {
    setState(() => on ? _done.add(i) : _done.remove(i));
    await ref
        .read(settingsRepositoryProvider)
        .set(_doneKey(widget.period, _day), jsonEncode(_done.toList()..sort()));
  }

  Future<void> _add() async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Novo passo'),
        content: TextField(
          key: const Key('routine-step-text'),
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
              key: const Key('routine-step-ok'),
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('Adicionar')),
        ],
      ),
    );
    if (text == null || text.isEmpty) return;
    setState(() => _steps!.add(text));
    await _saveSteps();
  }

  Future<void> _remove(int i) async {
    setState(() {
      _steps!.removeAt(i);
      // Índices marcados depois do removido andam uma casa.
      _done = {for (final d in _done) if (d < i) d else if (d > i) d - 1};
    });
    await _saveSteps();
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return Scaffold(
      appBar: AppBar(
        title: Text(_morning ? 'Rotina para acordar' : 'Rotina para dormir'),
        actions: [
          IconButton(
            key: const Key('routine-edit'),
            tooltip: _editing ? 'Concluir edição' : 'Editar passos',
            icon: Icon(_editing ? Icons.check : Icons.edit_outlined),
            onPressed: () => setState(() => _editing = !_editing),
          ),
        ],
      ),
      body: steps == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              key: const Key('routine-list'),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Text(
                  _morning
                      ? 'Comece o dia sem tela. Um passo de cada vez, sem pressa.'
                      : 'Desacelere. O celular longe da cama protege a sua noite.',
                  style: const TextStyle(color: AppTheme.textMuted),
                ),
                const SizedBox(height: 8),
                Text('${_done.where((i) => i < steps.length).length} de ${steps.length}',
                    key: const Key('routine-progress')),
                const SizedBox(height: 8),
                for (var i = 0; i < steps.length; i++)
                  _editing
                      ? ListTile(
                          key: Key('routine-step-$i'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(steps[i]),
                          trailing: IconButton(
                            key: Key('routine-remove-$i'),
                            tooltip: 'Remover',
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () => _remove(i),
                          ),
                        )
                      : CheckboxListTile(
                          key: Key('routine-step-$i'),
                          contentPadding: EdgeInsets.zero,
                          value: _done.contains(i),
                          title: Text(steps[i]),
                          secondary: routineStepRoute(widget.period, steps[i]) == null
                              ? null
                              : IconButton(
                                  tooltip: 'Abrir',
                                  icon: const Icon(Icons.open_in_new, size: 20),
                                  onPressed: () => context.push(routineStepRoute(widget.period, steps[i])!),
                                ),
                          onChanged: (v) => _toggle(i, v ?? false),
                        ),
                if (_editing)
                  TextButton.icon(
                    key: const Key('routine-add-step'),
                    onPressed: _add,
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar passo'),
                  ),
              ],
            ),
    );
  }
}
