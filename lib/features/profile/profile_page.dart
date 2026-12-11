import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../gamification/domain/gamification.dart';
import '../onboarding/domain/profile_options.dart';
import 'reminders_tile.dart';

/// Aba "Perfil": respostas do questionário, nível, lembretes e créditos.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(profileProvider).value;
    final g = ref.watch(gamificationProvider).value;
    final xp = g?.totalXp ?? 0;
    final level = levelForXp(xp);
    final theme = Theme.of(context);

    String labelOf(Map<String, String> m, String k) => m[k] ?? k;
    final equipment = p == null
        ? ''
        : [
            for (final e in (jsonDecode(p.equipment) as List))
              labelOf(ProfileOptions.equipment, '$e')
          ].join(', ');
    final limitations = p == null || p.limitations.isEmpty
        ? 'Nenhuma'
        : p.limitations
            .split(',')
            .map((l) => labelOf(ProfileOptions.limitations, l))
            .join(', ');

    return Scaffold(
      appBar: AppBar(title: const Text('Perfil'), actions: [
        IconButton(
          key: const Key('profile-settings'),
          tooltip: 'Ajustes e rotina',
          icon: const Icon(Icons.tune),
          onPressed: () => context.push('/ajustes'),
        ),
      ]),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      (p?.name.isNotEmpty ?? false) ? p!.name : 'Atleta',
                      style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('Nível $level · ${levelTitle(level)} · $xp XP',
                      key: const Key('profile-level')),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: levelProgress(xp)),
                  const SizedBox(height: 8),
                  Text('Sequência: ${g?.currentStreakWeeks ?? 0} semana(s) '
                      '(melhor: ${g?.bestStreakWeeks ?? 0})'),
                ],
              ),
            ),
          ),
          if (p != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Suas respostas', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text('Objetivo: ${labelOf(ProfileOptions.goals, p.goal)}'),
                    Text('Nível: ${labelOf(ProfileOptions.levels, p.level)}'),
                    Text('${p.daysPerWeek} dias por semana · ${p.minutesPerSession} min'),
                    Text('Equipamento: $equipment'),
                    Text('Limitações: $limitations'),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      key: const Key('edit-profile'),
                      onPressed: () => context.push('/perfil/editar'),
                      icon: const Icon(Icons.edit),
                      label: const Text('Editar respostas'),
                    ),
                  ],
                ),
              ),
            ),
          const RemindersTile(),
          Card(
            child: ListTile(
              leading: const Icon(Icons.insights),
              title: const Text('Revisão da semana'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/revisao'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: const Text('Proteção'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/protecao'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: const Text('Backup'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/backup'),
            ),
          ),
          Card(
            child: ListTile(
              key: const Key('open-credits'),
              leading: const Icon(Icons.info_outline),
              title: const Text('Créditos e licenças'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/creditos'),
            ),
          ),
        ],
      ),
    );
  }
}
