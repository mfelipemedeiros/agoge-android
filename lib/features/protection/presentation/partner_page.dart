import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/blocking/protection_state.dart';
import '../../../data/launcher/launcher_state.dart';
import '../../../data/providers.dart';
import '../../../data/work_study_state.dart';
import '../../work/domain/weekly_goals.dart';
import '../domain/partner_report.dart';

const _kPartner = 'partner_name';
const _kPartnerRemind = 'partner_weekly_reminder';
const _remindId = 130;

final partnerNameProvider = FutureProvider.autoDispose<String>(
    (ref) async => await ref.read(settingsRepositoryProvider).get(_kPartner) ?? '');

/// Parceiro de responsabilidade: você escolhe quem recebe o relatório (por
/// compartilhamento do sistema, sem rede nem servidor).
class PartnerPage extends ConsumerStatefulWidget {
  const PartnerPage({super.key});
  @override
  ConsumerState<PartnerPage> createState() => _PartnerPageState();
}

class _PartnerPageState extends ConsumerState<PartnerPage> {
  final _name = TextEditingController();
  bool _remind = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = ref.read(settingsRepositoryProvider);
    _name.text = await s.get(_kPartner) ?? '';
    _remind = await s.get(_kPartnerRemind) == 'true';
    if (mounted) setState(() => _loaded = true);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<String> _report() async {
    final status = ref.read(protectionStatusProvider).value ??
        await ref.read(protectionServiceProvider).status();
    final now = ref.read(clockProvider)();
    final sessions = ref.read(focusSessionsProvider).value ?? const [];
    final done = (ref.read(tasksProvider).value ?? const []).where((t) =>
        t.completedAt != null && now.difference(t.completedAt!.toLocal()).inDays < 7).length;
    return buildPartnerReport(
      protectionOn: status.protectionEnabled,
      accessibilityOn: status.accessibility,
      vpnOn: status.vpnActive,
      adminOn: status.admin,
      tampered: status.tampered,
      focusMinutes: minutesThisWeek([for (final s in sessions) (at: s.startedAt, minutes: s.minutes)], now),
      tasksDone: done,
    );
  }

  Future<void> _share(String text) => ref.read(launcherServiceProvider).shareText(text);

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final settings = ref.read(settingsRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Parceiro de responsabilidade')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Escolha alguém de confiança para acompanhar sua caminhada. '
            'O Agoge só monta uma mensagem com números gerais; você decide como e para quem enviar. '
            'Nunca vai nela o que foi bloqueado.'),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Nome do parceiro', border: OutlineInputBorder()),
          onChanged: (v) => settings.set(_kPartner, v.trim()),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.send),
          label: const Text('Enviar relatório da semana'),
          onPressed: () async => _share(await _report()),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.favorite_border),
          label: const Text('Pedir oração e apoio'),
          onPressed: () => _share(helpMessage),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          title: const Text('Lembrete semanal (domingo, 20h)'),
          subtitle: const Text('Para lembrar de enviar o relatório'),
          value: _remind,
          onChanged: (v) async {
            final rem = ref.read(reminderServiceProvider);
            if (v) {
              if (!await rem.requestPermission()) return;
              await rem.scheduleAt(
                  id: _remindId,
                  title: 'Relatório semanal',
                  body: 'Envie seu relatório ao seu parceiro de responsabilidade.',
                  hour: 20,
                  minute: 0,
                  weekday: DateTime.sunday,
                  route: '/protecao/parceiro');
            } else {
              await rem.cancel(_remindId);
            }
            await settings.set(_kPartnerRemind, '$v');
            setState(() => _remind = v);
          },
        ),
      ]),
    );
  }
}
