import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';

/// Primeira tela: escolha das áreas. Treino leva ao questionário e ao gerador;
/// sem Treino o onboarding termina aqui (ADR-008 ajustado, ADR-014).
class WelcomePage extends ConsumerStatefulWidget {
  const WelcomePage({super.key});

  @override
  ConsumerState<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends ConsumerState<WelcomePage> {
  final _chosen = <String>{for (final a in defaultAreas) a.key};
  bool _template = true;
  bool _saving = false;

  static const _subtitles = {
    kAreaTreino: 'Treinos, exercícios e progresso',
    kAreaTrabalho: 'Tarefas, foco e metas',
    kAreaEstudos: 'Matérias, revisão e leitura',
    kAreaIgreja: 'Liturgia, orações e hábitos espirituais',
    kAreaHobby: 'Tempo livre para o que você gosta de fazer',
  };

  Future<void> _continue() async {
    setState(() => _saving = true);
    final routine = ref.read(routineRepositoryProvider);
    await routine.setEnabledAreas(_chosen);
    if (_template) {
      await routine.applyDiaUtilTemplate();
      await routine.addHabitTemplates({
        if (_chosen.contains(kAreaIgreja)) ...{'oracao_manha', 'terco', 'evangelho'},
        if (_chosen.contains(kAreaEstudos)) 'leitura',
        if (_chosen.contains(kAreaTrabalho)) 'planejar_dia',
        if (_chosen.contains(kAreaHobby)) 'hobby',
      });
    }
    if (_chosen.contains(kAreaTreino)) {
      if (mounted) context.go('/onboarding');
    } else {
      await ref.read(profileRepositoryProvider).completeWithoutTraining();
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 24),
            Text('AGOGE',
                style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 6)),
            const SizedBox(height: 8),
            Text('Sua rotina, com disciplina.', style: t.titleMedium),
            const SizedBox(height: 32),
            Text('Quais áreas você quer acompanhar?', style: t.titleLarge),
            const SizedBox(height: 4),
            Text('Você pode mudar isso depois.',
                style: t.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            for (final a in defaultAreas)
              CheckboxListTile(
                key: Key('area-${a.key}'),
                value: _chosen.contains(a.key),
                onChanged: (v) => setState(() {
                  v == true ? _chosen.add(a.key) : _chosen.remove(a.key);
                }),
                secondary: Icon(AppTheme.areaIcon(a.key), color: AppTheme.areaColor(a.key)),
                title: Text(a.name),
                subtitle: Text(_subtitles[a.key]!),
              ),
            const Divider(height: 32),
            SwitchListTile(
              key: const Key('use-template'),
              value: _template,
              onChanged: (v) => setState(() => _template = v),
              title: const Text('Começar com uma rotina modelo'),
              subtitle: const Text('Blocos do dia e hábitos sugeridos, editáveis depois.'),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('welcome-continue'),
              onPressed: _chosen.isEmpty || _saving ? null : _continue,
              child: const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
  }
}
