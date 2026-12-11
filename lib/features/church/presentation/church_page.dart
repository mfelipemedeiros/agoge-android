import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/church/church_state.dart';
import '../../../data/providers.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/components.dart';
import '../../../core/db/app_database.dart' show areaIdFor, kAreaIgreja;
import '../../routine/domain/day_plan.dart' show dayOf;
import '../domain/bible_plan.dart';
import '../domain/liturgical_calendar.dart';
import '../domain/saints.dart';

/// Área Igreja: dia litúrgico, liturgia, orações, terço, hábitos e anotações.
class ChurchPage extends ConsumerWidget {
  const ChurchPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = ref.watch(liturgicalTodayProvider);
    final liturgy = ref.watch(liturgyTodayProvider);
    final rem = ref.watch(churchRemindersProvider).value ?? const ChurchReminders();
    final notifier = ref.read(churchRemindersProvider.notifier);
    final t = Theme.of(context).textTheme;
    final color = Color(day.color.argb);
    final habits = (ref.watch(habitsProvider).value ?? const [])
        .where((h) => h.areaId == areaIdFor(kAreaIgreja))
        .toList();
    final logs = ref.watch(habitLogsProvider).value ?? const [];
    final today = dayOf(ref.watch(clockProvider)());

    return Scaffold(
      appBar: AppBar(title: const Text('Igreja')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Icon(Icons.circle, size: 14, color: color),
          const SizedBox(width: 8),
          Text('${day.season.label} · ${day.color.label}', style: t.labelLarge),
        ]),
        const SizedBox(height: 8),
        Text(day.title, style: t.headlineSmall),
        const SizedBox(height: 4),
        Text(
          'Ano ${day.sundayCycle} · semana ${day.weekdayCycle}'
          '${day.precept ? ' · Missa de preceito' : ''}',
          style: t.bodySmall,
        ),
        if (saintOfDay(day.date) != null && saintOfDay(day.date) != day.title)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Hoje também: ${saintOfDay(day.date)}', style: t.bodyMedium),
          ),
        if (day.fasting || day.abstinence)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              day.fasting ? 'Dia de jejum e abstinência de carne.' : 'Sexta-feira da Quaresma: abstinência de carne.',
              style: t.bodyMedium?.copyWith(color: AppTheme.lavender),
            ),
          ),
        const SectionTitle('Hoje'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.menu_book),
            title: const Text('Liturgia do dia'),
            subtitle: Text(liturgy.when(
              data: (l) => l == null ? 'Sem conexão: leituras indisponíveis' : l.title,
              loading: () => 'Carregando...',
              error: (_, _) => 'Leituras indisponíveis',
            )),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/igreja/liturgia'),
          ),
        ),
        _Nav(Icons.auto_awesome, 'Terço guiado', mysterySetFor(day.date).label, '/igreja/terco'),
        _Nav(
            Icons.notifications_none,
            day.season == LiturgicalSeason.easter ? 'Regina Caeli' : 'Angelus',
            day.season == LiturgicalSeason.easter ? 'Rainha do Céu, alegrai-vos' : 'O Anjo do Senhor anunciou a Maria',
            '/igreja/oracoes?abrir=${day.season == LiturgicalSeason.easter ? 'regina-caeli' : 'angelus'}'),
        _Nav(Icons.favorite_border, 'Orações', 'Angelus, Salve Rainha, São Miguel e mais', '/igreja/oracoes'),
        _Nav(Icons.fact_check_outlined, 'Exame de consciência', 'Preparar a confissão', '/igreja/exame'),
        Builder(builder: (_) {
          final start = ref.watch(biblePlanProvider).value;
          final idx = start == null ? null : planDayIndex(start, ref.watch(clockProvider)());
          final reading = idx == null ? null : gospelReading(idx);
          return Card(
            child: ListTile(
              leading: const Icon(Icons.auto_stories),
              title: const Text('Evangelhos em 89 dias'),
              subtitle: Text(start == null
                  ? 'Um capítulo por dia'
                  : reading != null
                      ? 'Hoje: $reading (dia ${idx! + 1} de $gospelPlanDays)'
                      : 'Plano concluído. Deus seja louvado!'),
              trailing: start == null
                  ? TextButton(
                      onPressed: () => ref.read(biblePlanProvider.notifier).start(),
                      child: const Text('Começar'))
                  : null,
            ),
          );
        }),
        if (habits.isNotEmpty) ...[
          const SectionTitle('Hábitos espirituais'),
          for (final h in habits)
            CheckboxListTile(
              value: logs.any((l) => l.habitId == h.id && l.day == today && l.deletedAt == null),
              title: Text(h.title),
              onChanged: (_) => ref.read(routineRepositoryProvider).toggleHabit(h.id, ref.read(clockProvider)()),
            ),
        ],
        const SectionTitle('Anotações'),
        _Nav(Icons.volunteer_activism, 'Intenções de oração', 'Pessoas e pedidos', '/igreja/notas/intention'),
        _Nav(Icons.edit_note, 'Diário espiritual', 'Uma linha por dia', '/igreja/notas/diary'),
        _Nav(Icons.event, 'Agenda paroquial', 'Missas, grupos e eventos', '/igreja/notas/parish'),
        const SectionTitle('Lembretes'),
        SwitchListTile(
          title: const Text('Angelus (6h, 12h e 18h)'),
          value: rem.angelus,
          onChanged: (v) async {
            if (!await notifier.setAngelus(v) && context.mounted) _denied(context);
          },
        ),
        SwitchListTile(
          title: const Text('Confissão (sábado, 9h)'),
          value: rem.confession,
          onChanged: (v) async {
            if (!await notifier.setConfession(v) && context.mounted) _denied(context);
          },
        ),
        const SizedBox(height: 16),
        Text('Jejum e preceitos conforme o calendário geral; confirme com sua diocese.', style: t.bodySmall),
      ]),
    );
  }

  void _denied(BuildContext c) => ScaffoldMessenger.of(c)
      .showSnackBar(const SnackBar(content: Text('Permita as notificações para usar os lembretes.')));
}

class _Nav extends StatelessWidget {
  const _Nav(this.icon, this.title, this.subtitle, this.route);
  final IconData icon;
  final String title;
  final String subtitle;
  final String route;
  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(route),
        ),
      );
}
