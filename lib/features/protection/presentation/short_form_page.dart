import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/blocking/protection_state.dart';
import '../domain/protection_config.dart';

/// Shorts/Reels: modo por app e modo diagnóstico dos ids de view.
class ShortFormPage extends ConsumerWidget {
  const ShortFormPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(protectionConfigProvider).value ?? const ProtectionConfig();
    final detectors = ref.watch(shortFormDetectorsProvider).value ?? const <ShortFormDetectorDef>[];
    final n = ref.read(protectionConfigProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Shorts e Reels')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
          'Ao detectar o feed de vídeos curtos, o Agoge volta para a tela anterior. '
          'O resto do app continua disponível.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        for (final d in detectors) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.label, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                SegmentedButton<ShortFormMode>(
                  showSelectedIcon: false,
                  segments: [
                    for (final m in ShortFormMode.values) ButtonSegment(value: m, label: Text(m.label)),
                  ],
                  selected: {config.shortFormFor(d.pkg).mode},
                  onSelectionChanged: (s) => n.setShortForm(d.pkg, s.first),
                ),
                if (config.shortFormFor(d.pkg).mode == ShortFormMode.limit)
                  Row(children: [
                    const Text('Limite diário:'),
                    Expanded(
                      child: Slider(
                        min: 5,
                        max: 60,
                        divisions: 11,
                        label: '${config.shortFormFor(d.pkg).limitMinutes} min',
                        value: config.shortFormFor(d.pkg).limitMinutes.clamp(5, 60).toDouble(),
                        onChanged: (v) =>
                            n.setShortForm(d.pkg, ShortFormMode.limit, limit: v.round()),
                      ),
                    ),
                    Text('${config.shortFormFor(d.pkg).limitMinutes} min'),
                  ]),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.bug_report),
          label: const Text('Diagnóstico'),
          onPressed: () => showDialog<void>(context: context, builder: (_) => const _DiagnosticDialog()),
        ),
      ]),
    );
  }
}

class _DiagnosticDialog extends ConsumerStatefulWidget {
  const _DiagnosticDialog();
  @override
  ConsumerState<_DiagnosticDialog> createState() => _DiagnosticDialogState();
}

class _DiagnosticDialogState extends ConsumerState<_DiagnosticDialog> {
  List<String>? _ids;
  bool _loading = false;

  Future<void> _capture() async {
    setState(() => _loading = true);
    // Dá tempo de abrir o app alvo antes de ler a janela ativa.
    await Future<void>.delayed(const Duration(seconds: 5));
    final ids = await ref.read(protectionServiceProvider).dumpIds();
    if (!mounted) return;
    setState(() {
      _ids = ids;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Diagnóstico de IDs'),
        content: SizedBox(
          width: double.maxFinite,
          child: _loading
              ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              : _ids == null
                  ? const Text('Toque em "Capturar", abra o YouTube ou o Instagram no feed de vídeos '
                      'curtos e volte em 5 segundos... Na prática: toque, vá ao app e aguarde.')
                  : SingleChildScrollView(child: SelectableText(_ids!.join('\n'))),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar')),
          FilledButton(onPressed: _loading ? null : _capture, child: const Text('Capturar')),
        ],
      );
}
