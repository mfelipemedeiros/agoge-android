import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/blocking/protection_state.dart';
import '../../data/church/church_state.dart';

import '../../core/date_labels.dart';
import '../../core/db/app_database.dart';
import '../../data/launcher/launcher_service.dart';
import '../../data/launcher/launcher_state.dart';
import '../../data/providers.dart';
import '../../theme/app_theme.dart';
import '../checkin/presentation/wellbeing_cards.dart';
import '../church/presentation/church_page.dart';
import '../gamification/domain/gamification.dart';
import '../home/quick_capture.dart';
import '../home/today_page.dart';
import '../protection/presentation/protection_banner.dart';
import 'app_icon.dart';
import 'domain/app_mode.dart';

/// Tela inicial do launcher: três páginas (Rotina | Agora | Igreja), dock embaixo,
/// deslizar para cima abre a gaveta, segurar abre o menu.
class LauncherHomePage extends ConsumerStatefulWidget {
  const LauncherHomePage({super.key});

  @override
  ConsumerState<LauncherHomePage> createState() => _LauncherHomePageState();
}

class _LauncherHomePageState extends ConsumerState<LauncherHomePage> with WidgetsBindingObserver {
  final _pages = PageController(initialPage: 1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
    super.dispose();
  }

  /// Voltar à tela inicial atualiza o estado da proteção e o uso do dia.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(protectionStatusProvider);
      ref.invalidate(usageTodayProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Home pressionado de novo: volta à página central.
    ref.listen(launcherHomePressedProvider, (_, _) {
      if (_pages.hasClients) {
        _pages.animateToPage(1,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
    return PageView(
      key: const Key('launcher-pages'),
      controller: _pages,
      children: const [
        TodayPage(),
        _CenterPage(),
        ChurchPage(),
      ],
    );
  }
}

IconData modeIcon(AppMode m) => switch (m) {
      AppMode.normal => Icons.wb_sunny_outlined,
      AppMode.foco => Icons.center_focus_strong_outlined,
      AppMode.descanso => Icons.weekend_outlined,
      AppMode.dormir => Icons.bedtime_outlined,
    };

/// Escolhe o modo da tela inicial (Normal, Foco, Descanso, Dormir).
Future<void> pickAppMode(BuildContext context, WidgetRef ref) async {
  final picked = await showModalBottomSheet<AppMode>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final m in AppMode.values)
          ListTile(
            key: Key('mode-${m.name}'),
            leading: Icon(modeIcon(m)),
            title: Text(m.label),
            onTap: () => Navigator.pop(ctx, m),
          ),
      ]),
    ),
  );
  if (picked != null) await ref.read(launcherStateProvider.notifier).setMode(picked);
}

/// Emite quando o usuário aperta Home com o Agoge aberto.
final launcherHomePressedProvider =
    StreamProvider<void>((ref) => ref.watch(launcherServiceProvider).homePressed);

class _CenterPage extends ConsumerWidget {
  const _CenterPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(minuteTickProvider).value ?? ref.read(clockProvider)();
    final areas = ref.watch(areasProvider).value ?? const <Area>[];
    final blocks = ref.watch(dayBlocksProvider).value ?? const <DayBlock>[];
    final tasks = (ref.watch(tasksProvider).value ?? const <Task>[])
        .where((t) => t.completedAt == null)
        .take(3)
        .toList();
    final xp = ref.watch(gamificationProvider).value?.totalXp ?? 0;
    final mode = ref.watch(effectiveModeProvider);
    final routine = ref.read(routineRepositoryProvider);

    return Scaffold(
      body: SwipeUpDetector(
        key: const Key('home-swipe'),
        onSwipeUp: () => context.push('/gaveta'),
        onLongPress: () => _menu(context, ref),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Relógio grande e leve: a âncora visual da tela inicial. Já é
              // grande: não cresce com a fonte do sistema (não empurra o resto).
              MediaQuery.withNoTextScaling(
                child: Text(
                  '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                  key: const Key('home-clock'),
                  style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      fontWeight: FontWeight.w200,
                      height: 1.0,
                      fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              const SizedBox(height: 4),
              Row(children: [
                // Cor litúrgica do dia (discreta).
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Icon(Icons.circle, size: 10, color: Color(ref.watch(liturgicalTodayProvider).color.argb)),
                ),
                // Data e nível empilhados: com fonte grande a data não vira uma coluna estreita.
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(longDate(now),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w400)),
                    Text('Nv ${levelForXp(xp)} · $xp XP',
                        key: const Key('home-xp'),
                        style: Theme.of(context).textTheme.labelMedium),
                  ]),
                ),
                IconButton(
                  key: const Key('open-sos'),
                  tooltip: 'SOS: respirar e pedir ajuda',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.spa_outlined, size: 20),
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  onPressed: () => context.push('/sos'),
                ),
                IconButton(
                  key: const Key('open-settings'),
                  tooltip: 'Ajustes',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.tune, size: 20),
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  onPressed: () => context.push('/ajustes'),
                ),
              ]),
              const SizedBox(height: 16),
              // O meio rola: em telas baixas (ou com aviso), nada estoura.
              Expanded(
                child: _OverscrollUp(
                  onPullUp: () => context.push('/gaveta'),
                  child: ListView(
                  key: const Key('home-middle'),
                  padding: EdgeInsets.zero,
                  children: [
                    const ProtectionBanner(),
                    CheckinCard(now: now),
                    CleanDaysCard(now: now),
                    AgoraSection(
                        now: now,
                        blocks: blocks,
                        areaKeyById: {for (final a in areas) a.id: a.key}),
                    const SizedBox(height: 16),
                    for (final t in tasks)
                      CheckboxListTile(
                        key: Key('home-task-${t.id}'),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: false,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(t.title),
                        onChanged: (_) => routine.setTaskDone(t.id, true),
                      ),
                  ],
                ),
                ),
              ),
              // Modo e "Todos os apps" lado a lado (quebram linha se a fonte for grande).
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    ActionChip(
                      key: const Key('mode-chip'),
                      avatar: Icon(modeIcon(mode), size: 18),
                      label: Text(_modeLabel(mode, ref.watch(launcherStateProvider).value?.modeUntil, now)),
                      onPressed: () => pickAppMode(context, ref),
                    ),
                    TextButton.icon(
                      key: const Key('open-drawer'),
                      onPressed: () => context.push('/gaveta'),
                      icon: const Icon(Icons.keyboard_arrow_up),
                      label: const Text('Todos os apps'),
                    ),
                  ],
                ),
              ),
              const _Dock(),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context, WidgetRef ref) async {
    final service = ref.read(launcherServiceProvider);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Ajustes e rotina'),
            onTap: () => Navigator.pop(ctx, 'ajustes'),
          ),
          ListTile(
            leading: const Icon(Icons.add),
            title: const Text('Captura rápida'),
            onTap: () => Navigator.pop(ctx, 'captura'),
          ),
          ListTile(
            leading: const Icon(Icons.dashboard_outlined),
            title: const Text('Abrir o Agoge completo'),
            onTap: () => Navigator.pop(ctx, 'app'),
          ),
          ListTile(
            leading: const Icon(Icons.work_outline),
            title: const Text('Trabalho'),
            onTap: () => Navigator.pop(ctx, 'trabalho'),
          ),
          ListTile(
            leading: const Icon(Icons.school_outlined),
            title: const Text('Estudos'),
            onTap: () => Navigator.pop(ctx, 'estudos'),
          ),
          ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: const Text('Proteção'),
            onTap: () => Navigator.pop(ctx, 'protecao'),
          ),
          if (service.isSupported)
            ListTile(
              leading: const Icon(Icons.home_outlined),
              title: const Text('Definir como tela inicial'),
              onTap: () => Navigator.pop(ctx, 'padrao'),
            ),
        ]),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'ajustes':
        context.push('/ajustes');
      case 'captura':
        await showQuickCapture(context, ref);
      case 'app':
        context.go('/hoje');
      case 'trabalho':
        context.push('/trabalho');
      case 'estudos':
        context.push('/estudos');
      case 'protecao':
        context.push('/protecao');
      case 'padrao':
        await service.openLauncherSettings();
    }
  }
}

class _Dock extends ConsumerWidget {
  const _Dock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final installed = ref.watch(installedAppsProvider).value;
    final apps = {for (final a in installed ?? const <InstalledApp>[]) a.package: a};
    // App desinstalado some do dock (a escolha fica guardada se ele voltar).
    final dock = [
      for (final p in ref.watch(launcherStateProvider).value?.dock ?? const <String>[])
        if (installed == null || apps.containsKey(p)) p
    ];
    final service = ref.read(launcherServiceProvider);
    if (dock.isEmpty) {
      return Card(
        key: const Key('dock-empty'),
        color: AppTheme.surface,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text('Segure um app em "Todos os apps" para fixar aqui.',
              textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
        ),
      );
    }
    return Row(
      key: const Key('dock'),
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final pkg in dock)
          InkWell(
            key: Key('dock-$pkg'),
            borderRadius: BorderRadius.circular(16),
            onTap: () => service.launch(pkg),
            onLongPress: () => ref.read(launcherStateProvider.notifier).toggleDock(pkg),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                AppIcon(pkg, size: 52),
                const SizedBox(height: 4),
                SizedBox(
                  width: 64,
                  child: Text(apps[pkg]?.label ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall),
                ),
              ]),
            ),
          ),
      ],
    );
  }
}

/// Deslizar para cima abre a gaveta: basta um gesto rápido OU um arrasto de
/// ~80 dp para cima (um deslize lento também conta).
class SwipeUpDetector extends StatefulWidget {
  const SwipeUpDetector(
      {super.key, required this.child, required this.onSwipeUp, this.onLongPress});
  final Widget child;
  final VoidCallback onSwipeUp;
  final VoidCallback? onLongPress;

  static const distance = 80.0;
  static const velocity = 250.0;

  @override
  State<SwipeUpDetector> createState() => _SwipeUpDetectorState();
}

class _SwipeUpDetectorState extends State<SwipeUpDetector> {
  double _dy = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: widget.onLongPress,
        onVerticalDragStart: (_) => _dy = 0,
        onVerticalDragUpdate: (d) => _dy += d.primaryDelta ?? 0,
        onVerticalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v < -SwipeUpDetector.velocity || (_dy < -SwipeUpDetector.distance && v <= 0)) {
            widget.onSwipeUp();
          }
          _dy = 0;
        },
        child: widget.child,
      );
}

/// Continuar puxando para cima no fim da lista do meio abre a gaveta (o mesmo
/// gesto da tela inicial; o toque real chega em passos pequenos, então soma).
class _OverscrollUp extends StatefulWidget {
  const _OverscrollUp({required this.child, required this.onPullUp});
  final Widget child;
  final VoidCallback onPullUp;

  @override
  State<_OverscrollUp> createState() => _OverscrollUpState();
}

class _OverscrollUpState extends State<_OverscrollUp> {
  double _pull = 0;
  bool _fired = false;

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n is ScrollStartNotification) {
            _pull = 0;
            _fired = false;
          }
          if (n is OverscrollNotification &&
              n.dragDetails != null &&
              n.metrics.pixels >= n.metrics.maxScrollExtent) {
            _pull += n.overscroll;
            if (_pull > 60 && !_fired) {
              _fired = true;
              widget.onPullUp();
            }
          }
          return false;
        },
        child: widget.child,
      );
}

/// "Modo Foco até 14:30" quando o modo manual é temporário e ainda vale.
String _modeLabel(AppMode mode, DateTime? until, DateTime now) {
  if (until == null || !now.isBefore(until)) return 'Modo ${mode.label}';
  return 'Modo ${mode.label} até ${until.hour.toString().padLeft(2, '0')}:${until.minute.toString().padLeft(2, '0')}';
}
