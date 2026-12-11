import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/app_database.dart';
import '../../data/providers.dart';
import '../../theme/components.dart';

/// Captura rápida: anota na caixa de entrada ou já cria a tarefa na área.
Future<void> showQuickCapture(BuildContext context, WidgetRef ref) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _QuickCaptureSheet(),
    );

class _QuickCaptureSheet extends ConsumerStatefulWidget {
  const _QuickCaptureSheet();

  @override
  ConsumerState<_QuickCaptureSheet> createState() => _QuickCaptureSheetState();
}

class _QuickCaptureSheetState extends ConsumerState<_QuickCaptureSheet> {
  final _controller = TextEditingController();
  String _target = '_inbox';
  bool _important = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final repo = ref.read(routineRepositoryProvider);
    if (_target == '_inbox') {
      await repo.addInbox(text);
    } else {
      await repo.addTask(areaKey: _target, title: text, priority: _important ? 1 : 0);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final areas = (ref.watch(areasProvider).value ?? const <Area>[]).where((a) => a.enabled);
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(
          key: const Key('quick-field'),
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          decoration: const InputDecoration(hintText: 'O que você precisa registrar?'),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChip(
            key: const Key('target-inbox'),
            label: const Text('Caixa de entrada'),
            selected: _target == '_inbox',
            onSelected: (_) => setState(() => _target = '_inbox'),
          ),
          for (final a in areas)
            AreaChip(
              key: Key('target-${a.key}'),
              areaKey: a.key,
              label: a.name,
              selected: _target == a.key,
              onTap: () => setState(() => _target = a.key),
            ),
        ]),
        if (_target != '_inbox')
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Importante'),
            value: _important,
            onChanged: (v) => setState(() => _important = v),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            key: const Key('quick-save'),
            onPressed: _save,
            child: const Text('Salvar'),
          ),
        ),
      ]),
    );
  }
}
