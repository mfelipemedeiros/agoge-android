import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/blocking/protection_state.dart';
import '../../../data/launcher/launcher_service.dart';
import '../../../data/launcher/launcher_state.dart';
import '../../../theme/app_theme.dart';
import '../../launcher/domain/app_mode.dart';
import '../domain/protection_config.dart';

/// Define a categoria de cada app instalado e o orçamento diário.
class ProtectionAppsPage extends ConsumerStatefulWidget {
  const ProtectionAppsPage({super.key});
  @override
  ConsumerState<ProtectionAppsPage> createState() => _ProtectionAppsPageState();
}

class _ProtectionAppsPageState extends ConsumerState<ProtectionAppsPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(protectionConfigProvider).value ?? const ProtectionConfig();
    final apps = ref.watch(installedAppsProvider).value ?? const <InstalledApp>[];
    final filtered = _query.isEmpty ? apps : searchApps(apps, _query);
    final installed = {for (final a in apps) a.package};
    final q = _query.trim().toLowerCase();
    // Regras de apps desinstalados ficam guardadas (valem se o app voltar).
    final gone = apps.isEmpty
        ? const <AppRule>[]
        : config.rules
            .where((r) => !installed.contains(r.pkg) && (q.isEmpty || r.label.toLowerCase().contains(q)))
            .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Bloquear apps')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search), hintText: 'Buscar app', border: OutlineInputBorder()),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const SizedBox(width: 8),
            PopupMenuButton<String>(
              tooltip: 'Sugestões',
              icon: const Icon(Icons.auto_fix_high),
              onSelected: (v) => _preset(v, apps, config),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'distracao', child: Text('Marcar redes sociais e streaming')),
                PopupMenuItem(value: 'navegador', child: Text('Marcar navegadores')),
              ],
            ),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: filtered.length + (gone.isEmpty ? 0 : gone.length + 1),
            itemBuilder: (_, i) {
              if (i < filtered.length) {
                final a = filtered[i];
                final r = config.rule(a.package);
                return ListTile(
                  key: Key('rule-${a.package}'),
                  leading: _CategoryDot(r?.category),
                  title: Text(a.label),
                  subtitle: Text(ruleLabel(r)),
                  onTap: () => editAppRule(context, ref, a.package, a.label),
                );
              }
              if (i == filtered.length) {
                return Padding(
                  key: const Key('rules-not-installed'),
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                  child: Text(
                    'Não instalados: a regra continua valendo se o app voltar.',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppTheme.textMuted),
                  ),
                );
              }
              final r = gone[i - filtered.length - 1];
              return ListTile(
                key: Key('rule-${r.pkg}'),
                leading: _CategoryDot(r.category),
                title: Text(r.label),
                subtitle: Text('${ruleLabel(r)} · não instalado'),
                onTap: () => editAppRule(context, ref, r.pkg, r.label),
              );
            },
          ),
        ),
      ]),
    );
  }

  Future<void> _preset(String kind, List<InstalledApp> apps, ProtectionConfig config) async {
    final presets = kind == 'navegador' ? browserPresets : distractionPresets;
    final cat = kind == 'navegador' ? AppCategory.navegador : AppCategory.distracao;
    final n = ref.read(protectionConfigProvider.notifier);
    for (final a in apps) {
      if (presets.containsKey(a.package) && config.rule(a.package) == null) {
        await n.setRule(a.package, a.label, cat);
      }
    }
  }

}

/// "Livre", "Distração · 30 min/dia", "Sempre bloqueado"...
String ruleLabel(AppRule? r) => r == null
    ? 'Livre'
    : '${r.category.label}${r.budgetMinutes != null ? ' · ${r.budgetMinutes} min/dia' : ''}';

/// O que cada categoria faz, em uma linha.
String categoryHint(AppCategory c) => switch (c) {
      AppCategory.bloqueado => 'Nunca abre, nem com "Preciso abrir"',
      AppCategory.distracao => 'Pausa para respirar; bloqueia no Foco e nos horários',
      AppCategory.navegador => 'Só abre com o filtro de sites ligado',
      AppCategory.adulto => 'Bloqueado sempre, sem desbloqueio',
      AppCategory.essencial => 'Nunca bloqueia',
    };

/// Escolhe a regra de um app (também usado pela gaveta). Afrouxar "Sempre
/// bloqueado" ou "Adulto" pede a senha/biometria do aparelho.
Future<void> editAppRule(BuildContext context, WidgetRef ref, String pkg, String label) async {
  final n = ref.read(protectionConfigProvider.notifier);
  final r = (ref.read(protectionConfigProvider).value ?? const ProtectionConfig()).rule(pkg);
  final choice = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        ListTile(title: Text(label), subtitle: Text(pkg)),
        ListTile(
          key: const Key('rule-free'),
          leading: const _CategoryDot(null),
          title: const Text('Livre'),
          subtitle: const Text('Sem regra'),
          selected: r == null,
          onTap: () => Navigator.pop(ctx, 'remove'),
        ),
        for (final c in AppCategory.values)
          ListTile(
            key: Key('rule-cat-${c.name}'),
            leading: _CategoryDot(c),
            title: Text(c.label),
            subtitle: Text(categoryHint(c)),
            selected: r?.category == c,
            onTap: () => Navigator.pop(ctx, c),
          ),
        if (r != null && r.category == AppCategory.distracao)
          ListTile(
            leading: const Icon(Icons.timer),
            title: const Text('Orçamento diário'),
            onTap: () => Navigator.pop(ctx, 'budget'),
          ),
      ]),
    ),
  );
  if (choice == null || !context.mounted) return;
  final strict = r?.category == AppCategory.adulto || r?.category == AppCategory.bloqueado;
  Future<bool> auth() async {
    final ok = await ref.read(protectionServiceProvider).authenticate();
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Autenticação necessária.')));
    }
    return ok;
  }

  if (choice is AppCategory) {
    if (choice == r?.category) return;
    if (strict && !await auth()) return;
    await n.setRule(pkg, label, choice, budget: r?.budgetMinutes);
  } else if (choice == 'remove') {
    if (r == null) return;
    if (strict && !await auth()) return;
    await n.setRule(pkg, label, null);
  } else if (choice == 'budget' && context.mounted) {
    final m = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Minutos por dia'), children: [
        for (final m in const [0, 10, 15, 30, 45, 60, 90])
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, m),
            child: Text(m == 0 ? 'Sem limite' : '$m min'),
          ),
      ]),
    );
    if (m != null) await n.setBudget(pkg, m == 0 ? null : m);
  }
}

class _CategoryDot extends StatelessWidget {
  const _CategoryDot(this.c);
  final AppCategory? c;
  @override
  Widget build(BuildContext context) {
    final color = switch (c) {
      AppCategory.bloqueado => AppTheme.danger,
      AppCategory.distracao => AppTheme.highlight,
      AppCategory.navegador => const Color(0xFF5AA7DE),
      AppCategory.adulto => AppTheme.lavender,
      AppCategory.essencial => AppTheme.accentAlt,
      null => Theme.of(context).colorScheme.outlineVariant,
    };
    return Icon(Icons.circle, color: color, size: 16);
  }
}
