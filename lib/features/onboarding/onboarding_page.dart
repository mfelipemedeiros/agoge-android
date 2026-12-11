import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/notifications/reminder_settings.dart';
import '../../data/providers.dart';
import 'domain/profile_options.dart';

/// Questionário inicial. Salva o perfil (ainda não concluído) e abre o gerador.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key, this.editMode = false});

  /// Edição pelo Perfil: mantém `onboarded`, salva e volta (sem ir ao gerador).
  final bool editMode;

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _name = TextEditingController();
  String _goal = 'hipertrofia';
  String _level = 'iniciante';
  int _days = 3;
  int _minutes = 60;
  final _equipment = <String>{'academia'};
  final _limitations = <String>{};
  bool _saving = false;
  bool _prefilled = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// Se o usuário voltar aqui com perfil salvo, reaproveita as respostas.
  void _prefill() {
    if (_prefilled) return;
    final p = ref.read(profileProvider).value;
    if (p == null) return;
    _prefilled = true;
    _name.text = p.name;
    _goal = p.goal;
    _level = p.level;
    _days = p.daysPerWeek;
    _minutes = p.minutesPerSession;
    _equipment
      ..clear()
      ..addAll((jsonDecode(p.equipment) as List).cast<String>());
    _limitations
      ..clear()
      ..addAll(p.limitations.isEmpty ? const <String>[] : p.limitations.split(','));
  }

  Future<void> _submit() async {
    setState(() => _saving = true);
    await ref.read(profileRepositoryProvider).save(
          name: _name.text.trim(),
          goal: _goal,
          level: _level,
          daysPerWeek: _days,
          minutesPerSession: _minutes,
          equipmentJson: jsonEncode(_equipment.toList()),
          limitations: _limitations.join(','),
          // Primeira vez: só conclui ao salvar o primeiro treino (gerador).
          onboarded: ref.read(profileProvider).value?.onboarded ?? false,
        );
    if (widget.editMode) {
      // Lembretes seguem os dias por semana do perfil.
      await refreshReminders(
        settings: ref.read(settingsRepositoryProvider),
        service: ref.read(reminderServiceProvider),
        daysPerWeek: _days,
      );
    }
    if (!mounted) return;
    if (widget.editMode) {
      context.pop();
    } else {
      context.go('/gerador');
    }
  }

  @override
  Widget build(BuildContext context) {
    _prefill();
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.editMode ? 'Editar respostas' : 'Vamos montar seu treino')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _Section('Como podemos te chamar? (opcional)',
              child: TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(border: OutlineInputBorder()),
              )),
          _Section('Qual é o seu objetivo?',
              child: _single(ProfileOptions.goals, _goal, (v) => setState(() => _goal = v))),
          _Section('Qual é o seu nível?',
              child: _single(ProfileOptions.levels, _level, (v) => setState(() => _level = v))),
          _Section('Quantos dias por semana?',
              child: Wrap(spacing: 8, children: [
                for (final d in ProfileOptions.daysPerWeek)
                  ChoiceChip(
                    label: Text('$d'),
                    selected: _days == d,
                    onSelected: (_) => setState(() => _days = d),
                  ),
              ])),
          _Section('Quanto tempo por treino?',
              child: Wrap(spacing: 8, children: [
                for (final m in ProfileOptions.minutesPerSession)
                  ChoiceChip(
                    label: Text('$m min'),
                    selected: _minutes == m,
                    onSelected: (_) => setState(() => _minutes = m),
                  ),
              ])),
          _Section('Que equipamento você tem?',
              hint: 'Exercícios com o peso do corpo sempre entram.',
              child: _multi(ProfileOptions.equipment, _equipment)),
          _Section('Alguma limitação física?',
              hint: 'Vamos evitar exercícios sensíveis a ela. Não substitui orientação de um profissional.',
              child: _multi(ProfileOptions.limitations, _limitations)),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _saving ? null : _submit,
            icon: Icon(widget.editMode ? Icons.check : Icons.bolt),
            label: Text(widget.editMode ? 'Salvar' : 'Gerar meu treino'),
          ),
        ],
      ),
    );
  }

  Widget _single(Map<String, String> options, String current, ValueChanged<String> onPick) {
    return Wrap(spacing: 8, runSpacing: 4, children: [
      for (final e in options.entries)
        ChoiceChip(
          label: Text(e.value),
          selected: current == e.key,
          onSelected: (_) => onPick(e.key),
        ),
    ]);
  }

  Widget _multi(Map<String, String> options, Set<String> selected) {
    return Wrap(spacing: 8, runSpacing: 4, children: [
      for (final e in options.entries)
        FilterChip(
          label: Text(e.value),
          selected: selected.contains(e.key),
          onSelected: (on) => setState(() {
            on ? selected.add(e.key) : selected.remove(e.key);
          }),
        ),
    ]);
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {required this.child, this.hint});
  final String title;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(hint!, style: Theme.of(context).textTheme.bodySmall),
            ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
