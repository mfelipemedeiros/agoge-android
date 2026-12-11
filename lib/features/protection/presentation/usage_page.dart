import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/blocking/protection_state.dart';
import '../../../data/launcher/launcher_service.dart';
import '../../../data/launcher/launcher_state.dart';
import '../../../data/providers.dart';
import '../domain/usage_trend.dart';

final _usageProvider = FutureProvider.autoDispose((ref) async {
  final s = ref.watch(protectionServiceProvider);
  return (
    apps: await s.usageToday(),
    shorts: await s.shortUsageToday(),
    held: await s.digest(),
    unlocks: await s.unlockHistory(),
  );
});

/// Tempo de uso de hoje por app (contagem do próprio serviço, em segundos).
class UsagePage extends ConsumerWidget {
  const UsagePage({super.key});

  String _min(int minutes) => '$minutes min';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(_usageProvider).value;
    final labels = <String, String>{
      for (final a in ref.watch(installedAppsProvider).value ?? const <InstalledApp>[]) a.package: a.label,
    };
    Widget section(String title, Map<String, int> m) {
      final items = m.entries.where((e) => e.value > 0).toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (items.isEmpty) const ListTile(title: Text('Nada registrado hoje.')),
        for (final e in items)
          ListTile(title: Text(labels[e.key] ?? e.key), trailing: Text(_min(e.value))),
      ]);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Uso de hoje')),
      body: usage == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(children: [
              _UnlocksTile(history: usage.unlocks, now: ref.watch(clockProvider)()),
              section('Apps', usage.apps),
              section('Vídeos curtos', usage.shorts),
              _HeldTile(held: usage.held, labels: labels),
            ]),
    );
  }
}

class _UnlocksTile extends StatelessWidget {
  const _UnlocksTile({required this.history, required this.now});
  final Map<String, int> history;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final s = summarizeUnlocks(history, now);
    final trend = unlockTrendLabel(s);
    return ListTile(
      key: const Key('usage-unlocks'),
      leading: const Icon(Icons.lock_open_outlined),
      title: Text('Desbloqueios hoje: ${s.today}'),
      subtitle: Text(trend ?? 'A tendência aparece depois de alguns dias.'),
    );
  }
}

/// Notificações de distrações seguradas hoje (só a contagem; ADR-032).
class _HeldTile extends StatelessWidget {
  const _HeldTile({required this.held, required this.labels});
  final Map<String, int> held;
  final Map<String, String> labels;

  @override
  Widget build(BuildContext context) {
    final items = held.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    return Column(key: const Key('usage-held'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text('Notificações seguradas', style: Theme.of(context).textTheme.titleMedium),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Text('De distrações, enquanto estavam bloqueadas. Mensagens de pessoas nunca são seguradas.'),
      ),
      if (items.isEmpty) const ListTile(title: Text('Nenhuma hoje.')),
      for (final e in items) ListTile(title: Text(labels[e.key] ?? e.key), trailing: Text('${e.value}')),
    ]);
  }
}
