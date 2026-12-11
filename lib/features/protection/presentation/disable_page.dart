import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/blocking/protection_service.dart';
import '../../../data/blocking/protection_state.dart';
import '../../../data/launcher/launcher_state.dart';
import '../domain/partner_report.dart';

const kDisablePhrase = 'quero desligar a proteção';

/// Desligar a proteção: autenticação, espera de 15 min e frase (ADR-016).
class DisablePage extends ConsumerStatefulWidget {
  const DisablePage({super.key});
  @override
  ConsumerState<DisablePage> createState() => _DisablePageState();
}

class _DisablePageState extends ConsumerState<DisablePage> {
  FrictionStatus _f = const FrictionStatus();
  Timer? _timer;
  final _phrase = TextEditingController();
  bool _loaded = false;

  ProtectionService get _svc => ref.read(protectionServiceProvider);

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phrase.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final f = await _svc.friction();
    if (!mounted) return;
    setState(() {
      _f = f;
      _loaded = true;
    });
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _request() async {
    if (!await _svc.authenticate()) return;
    final f = await _svc.requestDisable();
    if (mounted) setState(() => _f = f);
  }

  Future<void> _confirm() async {
    final ok = await _svc.confirmDisable(_phrase.text.trim());
    if (!mounted) return;
    if (ok) {
      ref.invalidate(protectionStatusProvider);
      context.pop();
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Frase incorreta ou espera não concluída.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Desligar proteção')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Antes de desligar, respire.', style: t.headlineSmall),
                const SizedBox(height: 8),
                const Text('A espera existe para que a decisão seja sua, e não de um impulso. '
                    'Se mudar de ideia, basta cancelar.'),
                const SizedBox(height: 32),
                if (!_f.requested)
                  FilledButton(onPressed: _request, child: const Text('Iniciar a espera (15 min)'))
                else if (!_f.ready) ...[
                  Center(child: Text(_fmt(_f.remaining), style: t.displayMedium)),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: () async {
                      final f = await _svc.cancelDisable();
                      if (mounted) setState(() => _f = f);
                    },
                    child: const Text('Cancelar e manter a proteção'),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.people_outline),
                    label: const Text('Avisar meu parceiro'),
                    onPressed: () => ref.read(launcherServiceProvider).shareText(disableRequestMessage),
                  ),
                ] else ...[
                  Text('Digite: "$kDisablePhrase"'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _phrase,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: _confirm, child: const Text('Desligar')),
                  TextButton(
                    onPressed: () async {
                      final f = await _svc.cancelDisable();
                      if (mounted) setState(() => _f = f);
                    },
                    child: const Text('Cancelar'),
                  ),
                ],
              ]),
            ),
    );
  }
}
