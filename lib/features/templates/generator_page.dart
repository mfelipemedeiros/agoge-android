import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/labels.dart';
import '../../data/providers.dart';
import 'domain/generated_plan.dart';
import 'domain/workout_generator.dart';

/// Gera um treino a partir do perfil e deixa o usuário revisar antes de salvar.
class GeneratorPage extends ConsumerStatefulWidget {
  const GeneratorPage({super.key});

  @override
  ConsumerState<GeneratorPage> createState() => _GeneratorPageState();
}

class _GeneratorPageState extends ConsumerState<GeneratorPage> {
  static const _generator = WorkoutGenerator();

  GeneratorInput? _input;
  GeneratedPlan? _plan;
  int _variant = 0;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final profile = await ref.read(profileRepositoryProvider).get();
      if (profile == null) {
        if (mounted) context.go('/onboarding');
        return;
      }
      final exercises = await ref.read(exerciseRepositoryProvider).watch().first;
      final curated = await ref.read(seedServiceProvider).curatedNames();
      _input = GeneratorInput(
        goal: profile.goal,
        level: profile.level,
        daysPerWeek: profile.daysPerWeek,
        minutesPerSession: profile.minutesPerSession,
        equipment: (jsonDecode(profile.equipment) as List).cast<String>().toSet(),
        limitations: profile.limitations.isEmpty
            ? <String>{}
            : profile.limitations.split(',').toSet(),
        preferredNames: curated,
        catalog: [
          for (final e in exercises)
            GeneratorExercise(
              id: e.id,
              name: e.name,
              nameEn: e.nameEn,
              muscleGroup: e.muscleGroup,
              equipment: e.equipment,
              hasImages: e.imagePaths != '[]',
            )
        ],
      );
      _plan = _generator.generate(_input!, variant: _variant);
    } catch (e) {
      _error = 'Não foi possível gerar o treino.';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _regenerate() => setState(() {
        _variant++;
        _plan = _generator.generate(_input!, variant: _variant);
      });

  void _remove(int day, GeneratedExercise ex) {
    final plan = _plan!;
    setState(() {
      _plan = GeneratedPlan(
        name: plan.name,
        description: plan.description,
        days: [
          for (var i = 0; i < plan.days.length; i++)
            i == day
                ? GeneratedDay(
                    name: plan.days[i].name,
                    exercises: [
                      for (final e in plan.days[i].exercises)
                        if (e != ex) e
                    ])
                : plan.days[i]
        ],
      );
    });
  }

  Future<void> _save() async {
    final plan = _plan!;
    setState(() => _saving = true);
    await ref.read(planRepositoryProvider).createFromGenerated(plan);
    await ref.read(profileRepositoryProvider).markOnboarded();
    if (mounted) context.go('/treinos');
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    final hasExercises = plan != null && plan.days.any((d) => d.exercises.isNotEmpty);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Seu treino'),
        actions: [
          if (!_loading && _input != null)
            IconButton(
              tooltip: 'Gerar outro',
              onPressed: _saving ? null : _regenerate,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : !hasExercises
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Não encontramos exercícios para essas respostas. '
                          'Volte e inclua mais equipamentos.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : _Review(plan: plan, onRemove: _remove),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => context.go('/onboarding'),
                  child: const Text('Ajustar respostas', textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: (_saving || !hasExercises) ? null : _save,
                  child: const Text('Salvar treino'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Review extends StatelessWidget {
  const _Review({required this.plan, required this.onRemove});
  final GeneratedPlan plan;
  final void Function(int day, GeneratedExercise ex) onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(plan.name, style: theme.textTheme.headlineSmall),
        Text(plan.description, style: theme.textTheme.bodyMedium),
        for (var d = 0; d < plan.days.length; d++) ...[
          const SizedBox(height: 20),
          Text(plan.days[d].name, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Card(
            child: Column(
              children: [
                for (final e in plan.days[d].exercises)
                  ListTile(
                    title: Text(e.name),
                    subtitle: Text(
                      '${muscleLabel(e.muscleGroup)} · ${e.sets}×${e.repsMin}'
                      '${e.repsMax != e.repsMin ? '–${e.repsMax}' : ''} · ${e.restSeconds}s',
                    ),
                    trailing: IconButton(
                      tooltip: 'Remover',
                      icon: const Icon(Icons.close),
                      onPressed: () => onRemove(d, e),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
