import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/blocking/protection_service.dart';
import '../../../data/blocking/protection_state.dart';
import '../../../theme/components.dart';
import '../domain/protection_config.dart';

/// Central da proteção: permissões, serviços e atalhos (ADR-015/017/018).
class ProtectionPage extends ConsumerStatefulWidget {
  const ProtectionPage({super.key});
  @override
  ConsumerState<ProtectionPage> createState() => _ProtectionPageState();
}

class _ProtectionPageState extends ConsumerState<ProtectionPage> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) ref.invalidate(protectionStatusProvider);
  }

  @override
  Widget build(BuildContext context) {
    final svc = ref.watch(protectionServiceProvider);
    final status = ref.watch(protectionStatusProvider).value ?? const ProtectionStatus();
    final config = ref.watch(protectionConfigProvider).value;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Proteção')),
      body: !svc.isSupported
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text('A proteção funciona apenas no Android.', textAlign: TextAlign.center),
              ))
          : ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                child: ListTile(
                  key: const Key('protection-sos'),
                  leading: const Icon(Icons.spa_outlined),
                  title: const Text('Está difícil agora? SOS'),
                  subtitle: const Text('Respirar, aterrar, rezar e pedir ajuda.'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/sos'),
                ),
              ),
              if (status.tampered)
                _Notice(
                  icon: Icons.warning_amber,
                  color: cs.error,
                  text: 'Uma proteção foi desligada fora do Agoge. Reative os itens abaixo.',
                ),
              if (status.strictPrivateDns && status.vpnActive)
                _Notice(
                  icon: Icons.dns,
                  color: cs.tertiary,
                  text: 'O DNS privado do Android está em modo estrito e substitui o filtro de sites. '
                      'Em Ajustes > Rede > DNS privado, escolha "Automático".',
                ),
              if (!status.protectionEnabled)
                _Notice(
                  icon: Icons.pause_circle,
                  color: cs.tertiary,
                  text: 'A proteção está desligada.',
                  action: TextButton(
                    onPressed: () async {
                      await svc.enable();
                      ref.invalidate(protectionStatusProvider);
                    },
                    child: const Text('Ligar'),
                  ),
                ),
              const SectionTitle('Permissões'),
              _Step(
                done: status.accessibility,
                title: 'Acessibilidade',
                why: 'Detecta qual app está aberto para bloquear distrações e vídeos curtos. '
                    'Nada sai do aparelho.',
                action: 'Abrir ajustes',
                onTap: svc.openAccessibilitySettings,
                hint: 'Se o Android disser "configuração restrita": em Informações do app > ⋮ > '
                    'Permitir configurações restritas.',
                hintAction: svc.openAppDetails,
              ),
              _Step(
                done: status.vpnActive,
                title: 'Filtro de sites (VPN local)',
                why: 'Bloqueia pornografia e anúncios por DNS, sem enviar seu tráfego a ninguém. '
                    'Só uma VPN pode ficar ativa por vez. Não bloqueia anúncios de vídeo do YouTube.',
                action: 'Ativar',
                onTap: () async {
                  await svc.startVpn();
                  await ref.read(protectionConfigProvider.notifier).setVpn(enabled: true);
                  ref.invalidate(protectionStatusProvider);
                },
              ),
              _Step(
                done: status.admin,
                title: 'Proteção contra desinstalação',
                why: 'Impede remover o Agoge sem passar pela espera de segurança.',
                action: 'Ativar',
                onTap: svc.requestAdmin,
              ),
              _Step(
                done: status.batteryUnrestricted,
                title: 'Bateria sem restrições',
                why: 'Alguns aparelhos (como Samsung) desligam serviços em segundo plano para '
                    'economizar bateria, e a proteção para sem avisar.',
                action: 'Permitir',
                onTap: () async {
                  await svc.requestBatteryUnrestricted();
                  ref.invalidate(protectionStatusProvider);
                },
              ),
              _Step(
                done: status.notificationAccess,
                optional: true,
                title: 'Notificações (opcional)',
                why: 'Silencia apps de distração durante o Foco e entrega um resumo depois.',
                action: 'Abrir ajustes',
                onTap: svc.openNotificationAccessSettings,
              ),
              const SectionTitle('Regras'),
              _DistractionLimitTile(minutes: config?.distractionDailyMinutes ?? kDefaultDistractionMinutes),
              _NightTile(config: config ?? const ProtectionConfig()),
              _Nav(
                icon: Icons.schedule,
                title: 'Horários de bloqueio',
                subtitle: 'Trabalho bloqueado, almoço livre...',
                onTap: () => context.push('/protecao/horarios'),
              ),
              _Nav(
                icon: Icons.apps,
                title: 'Apps e categorias',
                subtitle: '${config?.rules.length ?? 0} apps configurados',
                onTap: () => context.push('/protecao/apps'),
              ),
              _Nav(
                icon: Icons.slow_motion_video,
                title: 'Shorts e Reels',
                subtitle: 'Bloquear, limitar ou liberar só fora do Foco',
                onTap: () => context.push('/protecao/videos-curtos'),
              ),
              _Nav(
                icon: Icons.people_outline,
                title: 'Parceiro de responsabilidade',
                subtitle: 'Relatório semanal e pedido de apoio',
                onTap: () => context.push('/protecao/parceiro'),
              ),
              _Nav(
                icon: Icons.insights,
                title: 'Uso de hoje',
                subtitle: 'Tempo por app e vídeos curtos',
                onTap: () => context.push('/protecao/uso'),
              ),
              const SectionTitle('Extras'),
              SwitchListTile(
                title: const Text('Escala de cinza em Foco e Dormir'),
                subtitle: const Text('Requer conceder uma vez via adb: '
                    'pm grant br.com.agoge.agoge android.permission.WRITE_SECURE_SETTINGS'),
                value: ref.watch(grayscaleProvider).value ?? false,
                onChanged: (v) async {
                  final ok = await ref.read(grayscaleProvider.notifier).set(v);
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Permissão ausente. Veja as instruções abaixo do botão.')));
                  }
                },
              ),
              const SectionTitle('Desligar'),
              _Nav(
                icon: Icons.lock_open,
                title: 'Desligar a proteção',
                subtitle: 'Exige autenticação, 15 minutos de espera e uma frase',
                onTap: () => context.push('/protecao/desligar'),
              ),
              const SizedBox(height: 24),
              Text(
                'Os dados da proteção ficam só neste aparelho e não entram em backup.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ]),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.color, required this.text, this.action});
  final IconData icon;
  final Color color;
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Card(
        color: color.withValues(alpha: 0.12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
            ?action,
          ]),
        ),
      );
}

class _Step extends StatelessWidget {
  const _Step({
    required this.done,
    required this.title,
    required this.why,
    required this.action,
    required this.onTap,
    this.optional = false,
    this.hint,
    this.hintAction,
  });
  final bool done;
  final bool optional;
  final String title;
  final String why;
  final String action;
  final Future<void> Function() onTap;
  final String? hint;
  final Future<void> Function()? hintAction;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(done ? Icons.check_circle : (optional ? Icons.radio_button_unchecked : Icons.error_outline),
                color: done ? cs.primary : cs.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
          ]),
          const SizedBox(height: 8),
          Text(why, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          // Botão embaixo do texto: não espreme o título em telas estreitas ou fonte grande.
          if (!done) ...[
            const SizedBox(height: 8),
            FilledButton.tonal(onPressed: onTap, child: Text(action)),
          ],
          if (!done && hint != null) ...[
            const SizedBox(height: 8),
            Text(hint!, style: Theme.of(context).textTheme.bodySmall),
            if (hintAction != null)
              TextButton(onPressed: hintAction, child: const Text('Abrir informações do app')),
          ],
        ]),
      ),
    );
  }
}

class _Nav extends StatelessWidget {
  const _Nav({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      );
}

/// Limite diário somado das distrações (ADR-027). Aumentar o limite pede a
/// autenticação do aparelho; diminuir é livre.
class _DistractionLimitTile extends ConsumerWidget {
  const _DistractionLimitTile({required this.minutes});
  final int minutes;

  static const _options = [10, 15, 20, 30, 45, 60, 0];

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
        key: const Key('distraction-limit'),
        leading: const Icon(Icons.hourglass_bottom),
        title: const Text('Limite diário das distrações'),
        subtitle: Text(minutes == 0
            ? 'Sem limite: só a pausa com intenção'
            : '$minutes min por dia somando todas as distrações'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          final picked = await showDialog<int>(
            context: context,
            builder: (ctx) => SimpleDialog(title: const Text('Minutos por dia'), children: [
              for (final m in _options)
                SimpleDialogOption(
                  key: Key('distraction-limit-$m'),
                  onPressed: () => Navigator.pop(ctx, m),
                  child: Text(m == 0 ? 'Sem limite' : '$m min'),
                ),
            ]),
          );
          if (picked == null || picked == minutes) return;
          final loosening = picked == 0 || (minutes != 0 && picked > minutes);
          if (loosening && !await ref.read(protectionServiceProvider).authenticate()) {
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Autenticação necessária para aumentar o limite.')));
            }
            return;
          }
          await ref.read(protectionConfigProvider.notifier).setDistractionLimit(picked);
        },
      );
}

String _hm(int m) => '${(m ~/ 60 % 24).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// Noite protegida (ADR-031): opt-in; afrouxar pede autenticação.
class _NightTile extends ConsumerWidget {
  const _NightTile({required this.config});
  final ProtectionConfig config;

  static const _starts = [21 * 60, 22 * 60, 23 * 60, 0];
  static const _ends = [5 * 60, 6 * 60, 7 * 60];

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
        key: const Key('night-tile'),
        leading: const Icon(Icons.bedtime_outlined),
        title: const Text('Noite protegida'),
        subtitle: Text(config.nightEnabled
            ? '${_hm(config.nightStart)}–${_hm(config.nightEnd)} · só essenciais e liberados'
            : 'Desligada · protege a madrugada, a hora de mais risco'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _edit(context, ref),
      );

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    var on = true; // abrir o diálogo é para ligar ou ajustar
    var start = config.nightStart, end = config.nightEnd;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Noite protegida'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              SwitchListTile(
                key: const Key('night-on'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Ligada'),
                value: on,
                onChanged: (v) => set(() => on = v),
              ),
              const Text('Começa'),
              Wrap(spacing: 6, children: [
                for (final m in _starts)
                  ChoiceChip(
                    key: Key('night-start-$m'),
                    label: Text(_hm(m)),
                    selected: start == m,
                    onSelected: on ? (_) => set(() => start = m) : null,
                  ),
              ]),
              const SizedBox(height: 8),
              const Text('Termina'),
              Wrap(spacing: 6, children: [
                for (final m in _ends)
                  ChoiceChip(
                    key: Key('night-end-$m'),
                    label: Text(_hm(m)),
                    selected: end == m,
                    onSelected: on ? (_) => set(() => end = m) : null,
                  ),
              ]),
              const SizedBox(height: 12),
              const Text('Nesse horário, só abrem os apps essenciais (telefone, mensagens, despertador, câmera), '
                  'os liberados em Horários de bloqueio e o próprio Agoge (Igreja, SOS). '
                  'Navegadores e distrações ficam fechados.'),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(key: const Key('night-save'), onPressed: () => Navigator.pop(ctx, true), child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (nightLoosens(config, enabled: on, start: start, end: end) &&
        !await ref.read(protectionServiceProvider).authenticate()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Autenticação necessária para afrouxar a noite protegida.')));
      }
      return;
    }
    await ref.read(protectionConfigProvider.notifier).setNight(enabled: on, start: start, end: end);
  }
}
