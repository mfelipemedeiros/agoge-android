import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'data/blocking/protection_state.dart';
import 'data/church/church_state.dart';
import 'data/launcher/launcher_state.dart';
import 'features/checkin/checkin_reminders.dart';
import 'features/launcher/launcher_home_page.dart';
import 'router.dart';
import 'theme/app_theme.dart';

class AgogeApp extends ConsumerWidget {
  const AgogeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Home pressionado em qualquer tela: volta ao início do launcher (Android).
    ref.listen(launcherHomePressedProvider, (_, _) => ref.read(appRouterProvider).go('/inicio'));
    // Mantém o snapshot nativo em dia e atende rotas pedidas por telas nativas.
    ref.watch(protectionSyncProvider);
    ref.watch(protectionPresetsBootstrapProvider);
    ref.watch(modeExpiryProvider);
    ref.watch(grayscaleSyncProvider);
    ref.watch(launcherReadyProvider);
    ref.watch(widgetSyncProvider);
    // Reagendam os lembretes ligados (com a rota de cada um) ao abrir.
    ref.watch(checkinRemindersProvider);
    ref.watch(churchRemindersProvider);
    ref.listen(launcherRouteRequestsProvider, (_, next) {
      final r = next.value;
      if (r != null) ref.read(appRouterProvider).push(r);
    });
    return MaterialApp.router(
      title: 'Agoge',
      theme: AppTheme.dark,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: ref.watch(appRouterProvider),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
