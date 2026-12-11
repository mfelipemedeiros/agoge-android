import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/blocking/protection_state.dart';
import '../../../theme/app_theme.dart';

/// Aviso discreto quando a proteção está incompleta ou foi desligada à força.
class ProtectionBanner extends ConsumerWidget {
  const ProtectionBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final marked = ref.watch(newlyMarkedAppsProvider);
    if (marked.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          key: const Key('new-apps-banner'),
          color: AppTheme.surfaceHigh,
          child: ListTile(
            leading: const Icon(Icons.new_releases_outlined, color: AppTheme.accent),
            title: Text('App novo: ${marked.join(', ')}'),
            subtitle: const Text('Veja se ele deve ser distração, navegador ou livre. Toque para revisar.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              ref.read(newlyMarkedAppsProvider.notifier).set(const []);
              context.push('/protecao/apps');
            },
          ),
        ),
      );
    }
    final s = ref.watch(protectionStatusProvider).value;
    if (s == null || !s.supported || !(s.hasProblem || s.tampered)) return const SizedBox.shrink();
    final missing = [
      if (!s.accessibility) 'bloqueio de apps',
      if (!s.vpnActive) 'filtro de sites',
      if (!s.admin) 'proteção contra desinstalação',
    ];
    // Tom calmo (ADR-027/TAG): informa e mostra o caminho, sem alarme.
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        key: const Key('protection-banner'),
        color: AppTheme.surfaceHigh,
        child: ListTile(
          leading: const Icon(Icons.shield_outlined, color: AppTheme.accent),
          title: Text(s.tampered ? 'Uma proteção foi desligada' : 'Proteção incompleta'),
          subtitle: Text(missing.isEmpty
              ? 'Toque para revisar'
              : 'Falta ligar: ${missing.join(', ')}. Toque para revisar.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/protecao'),
        ),
      ),
    );
  }
}
