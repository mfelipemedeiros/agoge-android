import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/backup_service.dart';
import '../../data/providers.dart';

/// Backup e restauração por área de transferência (sem permissões extras).
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});
  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  final _text = TextEditingController();
  String? _msg;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  BackupService get _svc => BackupService(ref.read(databaseProvider));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Backup')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('O backup inclui treinos, rotina, estudos e Igreja. '
              'Não inclui as configurações de proteção.'),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copiar backup'),
            onPressed: () async {
              final json = await _svc.export();
              await Clipboard.setData(ClipboardData(text: json));
              if (mounted) setState(() => _msg = 'Backup copiado (${json.length} caracteres). Cole em um lugar seguro.');
            },
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _text,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Cole o backup aqui', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.restore),
            label: const Text('Restaurar'),
            onPressed: () async {
              try {
                final n = await _svc.restore(_text.text.trim());
                setState(() => _msg = 'Restaurado: $n registros.');
              } on FormatException catch (e) {
                setState(() => _msg = e.message);
              } catch (_) {
                setState(() => _msg = 'Não foi possível restaurar este backup.');
              }
            },
          ),
          if (_msg != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_msg!)),
        ]),
      );
}
