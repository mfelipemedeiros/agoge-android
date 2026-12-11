import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/church/church_state.dart';

/// Leituras e orações do dia.
class LiturgyPage extends ConsumerWidget {
  const LiturgyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = ref.watch(liturgyTodayProvider);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Liturgia do dia')),
      body: l.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const _Offline(),
        data: (lit) {
          if (lit == null) return const _Offline();
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text(lit.title, style: t.headlineSmall),
            for (final r in lit.readings) ...[
              const SizedBox(height: 24),
              Text(r.kindLabel.toUpperCase(), style: t.labelLarge),
              if (r.reference.isNotEmpty) Text(r.reference, style: t.titleMedium),
              if (r.title.isNotEmpty) Text(r.title, style: t.bodySmall),
              const SizedBox(height: 8),
              Text(r.text, style: t.bodyLarge?.copyWith(height: 1.5)),
            ],
            for (final e in lit.prayers.entries) ...[
              const SizedBox(height: 24),
              Text(_prayerLabel(e.key).toUpperCase(), style: t.labelLarge),
              const SizedBox(height: 8),
              Text(e.value, style: t.bodyLarge?.copyWith(height: 1.5)),
            ],
          ]);
        },
      ),
    );
  }

  String _prayerLabel(String k) => switch (k) {
        'coleta' => 'Oração do dia',
        'oferendas' => 'Sobre as oferendas',
        'comunhao' => 'Depois da comunhão',
        _ => k,
      };
}

class _Offline extends ConsumerWidget {
  const _Offline();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('As leituras de hoje ainda não foram baixadas. Conecte-se uma vez para guardá-las no aparelho.',
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => ref.invalidate(liturgyTodayProvider), child: const Text('Tentar de novo')),
          ]),
        ),
      );
}
