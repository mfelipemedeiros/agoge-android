import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/launcher/launcher_state.dart';
import '../../../data/providers.dart';
import '../../../theme/app_theme.dart';
import '../../church/domain/prayers.dart';
import '../../launcher/domain/app_mode.dart';
import '../../protection/presentation/partner_page.dart';
import '../domain/recovery.dart';
import '../recovery_state.dart';
import 'breathing_circle.dart';

/// Salmo 23 (texto tradicional resumido).
const psalm23 =
    'O Senhor é o meu pastor, nada me faltará.\nEm verdes pastagens me faz repousar, '
    'para águas tranquilas me conduz e restaura as minhas forças.\n'
    'Ainda que eu ande pelo vale escuro, não temerei mal algum, porque tu estás comigo.\n'
    'Bondade e misericórdia me acompanharão todos os dias da minha vida.';

const _grounding = [
  ('5', 'coisas que você vê', Icons.visibility_outlined),
  ('4', 'coisas que você pode tocar', Icons.pan_tool_outlined),
  ('3', 'sons que você ouve', Icons.hearing),
  ('2', 'cheiros que você sente', Icons.air),
  ('1', 'coisa boa sobre você hoje', Icons.favorite_border),
];

const sosActions = [
  'Sair do quarto ou do lugar onde estou',
  'Lavar o rosto ou tomar um banho frio',
  'Beber um copo de água',
  'Caminhar 5 minutos',
  'Deixar o celular em outro cômodo',
  'Falar com alguém de confiança',
];

/// SOS (ADR-028): para a vontade de recair e para a crise de ansiedade.
/// Guiado, no ritmo da pessoa, sem culpa.
class SosPage extends ConsumerStatefulWidget {
  const SosPage({super.key});
  @override
  ConsumerState<SosPage> createState() => _SosPageState();
}

class _SosPageState extends ConsumerState<SosPage> {
  int _step = 0;
  int _breaths = 0;
  int _ground = 0;
  final _done = <int>{};
  bool _focusOn = false;
  String? _result;

  static const _titles = ['Respire', 'Aterre no agora', 'Reze um pouco', 'Faça uma coisa', 'Como foi?'];

  void _next() => setState(() => _step = (_step + 1).clamp(0, _titles.length - 1));

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(recoveryEnabledProvider).value ?? false;
    final events = ref.watch(recoveryEventsProvider).value ?? const <RecoveryMark>[];
    final now = ref.watch(clockProvider)();
    final days = enabled ? cleanDays(events, now) : null;
    final until = ref.watch(launcherStateProvider).value?.modeUntil;

    return Scaffold(
      appBar: AppBar(title: const Text('SOS')),
      body: SafeArea(
        child: ListView(
          key: const Key('sos-list'),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text('Tudo bem sentir isso. A vontade passa — geralmente em poucos minutos. Fique aqui comigo.',
                style: Theme.of(context).textTheme.bodyLarge),
            if (days != null) ...[
              const SizedBox(height: 8),
              Text(cleanDaysLabel(days),
                  key: const Key('sos-days'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.textMuted)),
            ],
            const SizedBox(height: 16),
            Row(children: [
              for (var i = 0; i < _titles.length; i++)
                Expanded(
                  child: Container(
                    height: 4,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: i <= _step ? AppTheme.accent : AppTheme.surfaceHighest,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            Text(_titles[_step], key: const Key('sos-step-title'), style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            if (_result == null) _body(context) else _closing(),
            const SizedBox(height: 24),
            const Divider(),
            ListTile(
              key: const Key('sos-focus'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(_focusOn ? Icons.check_circle : Icons.center_focus_strong, color: AppTheme.accent),
              title: Text(_focusOn ? 'Modo Foco ligado até ${_hhmm(until)}' : 'Ligar o modo Foco por 30 min'),
              subtitle: const Text('Distrações fechadas por um tempo. Depois volta sozinho ao modo Normal.'),
              onTap: _focusOn ? null : _focus,
            ),
            ListTile(
              key: const Key('sos-partner'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.forum_outlined, color: AppTheme.accent),
              title: const Text('Avisar alguém de confiança'),
              subtitle: const Text('Uma mensagem simples, você escolhe para quem.'),
              onTap: _share,
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) => switch (_step) {
        0 => Column(children: [
            const Text('Inspire pelo nariz enquanto o círculo cresce; solte pela boca, devagar, enquanto ele diminui.'),
            const SizedBox(height: 16),
            BreathingCircle(onCycle: () => setState(() => _breaths++)),
            const SizedBox(height: 8),
            Text(_breaths == 0 ? 'Faça umas 5 respirações.' : 'Respirações: $_breaths',
                style: const TextStyle(color: AppTheme.textMuted)),
            const SizedBox(height: 12),
            _nextButton(_breaths >= 5 ? 'Continuar' : 'Já estou mais calmo'),
          ]),
        1 => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Olhe ao redor, sem pressa. Diga para você mesmo, em voz baixa:'),
            const SizedBox(height: 12),
            for (var i = 0; i <= _ground && i < _grounding.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(_grounding[i].$3, color: i == _ground ? AppTheme.accent : AppTheme.textMuted),
                title: Text('${_grounding[i].$1} ${_grounding[i].$2}'),
              ),
            const SizedBox(height: 8),
            if (_ground < _grounding.length - 1)
              FilledButton.tonal(
                key: const Key('sos-ground-next'),
                onPressed: () => setState(() => _ground++),
                child: const Text('Feito'),
              )
            else
              _nextButton('Continuar'),
          ]),
        2 => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(prayers.firstWhere((p) => p.id == 'ave-maria').text),
            const SizedBox(height: 16),
            Text('Salmo 23', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text(psalm23),
            const SizedBox(height: 16),
            _nextButton('Amém'),
          ]),
        3 => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Mude o corpo de lugar. Marque o que fizer:'),
            for (var i = 0; i < sosActions.length; i++)
              CheckboxListTile(
                key: Key('sos-action-$i'),
                contentPadding: EdgeInsets.zero,
                value: _done.contains(i),
                title: Text(sosActions[i]),
                onChanged: (v) => setState(() => v == true ? _done.add(i) : _done.remove(i)),
              ),
            const SizedBox(height: 8),
            _nextButton('Continuar'),
          ]),
        _ => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Qualquer que seja a resposta, você está no caminho. Sem vergonha.'),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('sos-won'),
              onPressed: () => _finish('vitoria'),
              child: const Text('Passou. Venci esta'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const Key('sos-fell'),
              onPressed: () => _finish('recaida'),
              child: const Text('Caí. Quero recomeçar agora'),
            ),
          ]),
      };

  static String _hhmm(DateTime? t) =>
      t == null ? '' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Widget _nextButton(String label) => Align(
        alignment: Alignment.centerLeft,
        child: FilledButton(key: const Key('sos-next'), onPressed: _next, child: Text(label)),
      );

  Future<void> _focus() async {
    await ref.read(launcherStateProvider.notifier).setMode(AppMode.foco, duration: const Duration(minutes: 30));
    if (mounted) setState(() => _focusOn = true);
  }

  Future<void> _share() async {
    final name = await ref.read(partnerNameProvider.future);
    final hello = name.isEmpty ? 'Oi' : 'Oi, $name';
    await ref.read(launcherServiceProvider).shareText(
        '$hello. Estou passando por um momento difícil agora. Pode orar por mim ou me ligar quando puder?');
  }

  Future<void> _finish(String kind) async {
    if (ref.read(recoveryEnabledProvider).value ?? false) {
      await ref.read(wellbeingRepositoryProvider).addRecovery(kind);
    }
    if (mounted) setState(() => _result = kind);
  }

  Widget _closing() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          _result == 'vitoria'
              ? 'Muito bem. Cada vontade vencida fortalece você.'
              : 'Recomeçar também é coragem. Hoje é um novo dia 1.',
          key: const Key('sos-result'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('sos-close'),
          onPressed: () => context.canPop() ? context.pop() : context.go('/inicio'),
          child: const Text('Voltar'),
        ),
      ]);
}
