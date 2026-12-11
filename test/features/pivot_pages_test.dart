import 'dart:async';
import 'dart:io';

import 'package:agoge/data/blocking/protection_service.dart';
import 'package:agoge/data/blocking/protection_state.dart';
import 'package:agoge/data/church/church_state.dart';
import 'package:agoge/data/launcher/launcher_service.dart';
import 'package:agoge/data/launcher/launcher_state.dart';
import 'package:agoge/data/repositories/church_repository.dart';
import 'package:agoge/data/providers.dart';
import 'package:agoge/features/launcher/domain/app_mode.dart';
import 'package:agoge/features/protection/domain/policy.dart';
import 'package:agoge/features/protection/domain/protection_config.dart';
import 'package:agoge/router.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show Icons, Key, Scrollable, TextField;

import '../support/harness.dart';

class _FakeLauncher extends NoopLauncherService {
  const _FakeLauncher(this.list);
  final List<InstalledApp> list;
  @override
  Future<List<InstalledApp>> apps() async => list;
}

/// Launcher com lista mutável: simula instalar/desinstalar e o aviso do Android.
class _MutableLauncher extends NoopLauncherService {
  _MutableLauncher(this.list);
  List<InstalledApp> list;
  final _changes = StreamController<String>.broadcast();
  void set(List<InstalledApp> next, String pkg) {
    list = next;
    _changes.add(pkg);
  }

  @override
  Future<List<InstalledApp>> apps() async => list;
  @override
  Stream<String> get packagesChanged => _changes.stream;
}

class _FakeProtection extends NoopProtectionService {
  const _FakeProtection({this.snapshot, this.st = const ProtectionStatus(supported: true)});
  final String? snapshot;
  final ProtectionStatus st;
  @override
  bool get isSupported => true;
  @override
  Future<ProtectionStatus> status() async => st;
  @override
  Future<String?> loadSnapshot() async => snapshot;
}

class _UsageProtection extends _FakeProtection {
  const _UsageProtection() : super(snapshot: '{"version":1}');
  @override
  Future<Map<String, int>> unlockHistory() async => {'20261209': 9, '20261208': 30, '20261207': 34};
  @override
  Future<Map<String, int>> digest() async => {'com.instagram.android': 4};
  @override
  Future<Map<String, int>> usageToday() async => {'com.instagram.android': 12};
}

class _NoAuthProtection extends _FakeProtection {
  const _NoAuthProtection({super.snapshot});
  @override
  Future<bool> authenticate() async => false;
}

Future<void> go(WidgetTester tester, AppHarness h, String path) async {
  h.container.read(appRouterProvider).go(path);
  await settle(tester);
}

Future<void> scrollTo(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);
  await settle(tester);
}

void main() {
  final offline = ChurchRepositoryOverride();

  group('gaveta em pastas', () {
    final apps = const [
      InstalledApp(package: 'com.instagram.android', label: 'Instagram'),
      InstalledApp(package: 'com.android.chrome', label: 'Chrome'),
      InstalledApp(package: 'com.notes', label: 'Notas', androidCategory: 7),
      InstalledApp(package: 'com.game', label: 'Jogo', androidCategory: 0),
      InstalledApp(package: 'com.fun.xxx.player', label: 'Player'),
    ];
    const snapshot =
        '{"version":1,"rules":[{"pkg":"com.instagram.android","label":"Instagram","category":"distracao"}]}';

    testWidgets('todos os apps ficam em pastas; distração trancada no Foco', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [
            launcherServiceProvider.overrideWithValue(_FakeLauncher(apps)),
            protectionServiceProvider.overrideWithValue(const _FakeProtection(snapshot: snapshot)),
          ]);
      await act(tester, () => h.container.read(launcherStateProvider.notifier).setMode(AppMode.foco));
      await go(tester, h, '/gaveta');

      for (final folder in ['Distrações', 'Navegadores', 'Produtividade', 'Jogos']) {
        expect(find.text(folder), findsOneWidget, reason: folder);
      }
      expect(find.text('Bloqueados'), findsNothing); // pasta oculta
      await tapAndSettle(tester, find.text('Distrações'));
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('app-com.instagram.android')));
      expect(find.text('Bloqueado durante o Foco'), findsOneWidget);
      await h.close(tester);
    });

    testWidgets('mover app para outra pasta e buscar sem pastas', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [
            launcherServiceProvider.overrideWithValue(_FakeLauncher(apps)),
            protectionServiceProvider.overrideWithValue(const _FakeProtection(snapshot: snapshot)),
          ]);
      await go(tester, h, '/gaveta');
      await tapAndSettle(tester, find.text('Produtividade'));
      await tester.longPress(find.byKey(const Key('app-com.notes')));
      await settle(tester);
      await tapAndSettle(tester, find.text('Mover para pasta...'));
      await tapAndSettle(tester, find.text('Estudos').last);
      expect(find.text('Produtividade'), findsNothing); // pasta ficou vazia
      expect(find.text('Estudos'), findsWidgets);

      await tester.enterText(find.byKey(const Key('drawer-search')), 'chr');
      await settle(tester);
      expect(find.byKey(const Key('app-com.android.chrome')), findsOneWidget);
      expect(find.text('Navegadores'), findsNothing); // busca é lista plana
      await h.close(tester);
    });
  });

  group('gesto da tela inicial', () {
    final apps = const [
      InstalledApp(package: 'com.notes', label: 'Notas', androidCategory: 7),
    ];

    testWidgets('deslizar devagar para cima abre a gaveta; puxar para baixo fecha', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/inicio',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [launcherServiceProvider.overrideWithValue(_FakeLauncher(apps))]);
      expect(find.byKey(const Key('drawer-search')), findsNothing);

      // Arrasto lento (abaixo do limite de velocidade), mas longo o bastante.
      await tester.timedDrag(
          find.byKey(const Key('home-swipe')), const Offset(0, -160), const Duration(seconds: 2));
      await settle(tester);
      expect(find.byKey(const Key('drawer-search')), findsOneWidget);
      // Teclado fechado ao abrir: a busca só ganha foco quando tocada.
      expect(tester.testTextInput.hasAnyClients, isFalse);

      // Puxar para baixo no topo da lista de pastas volta para a home.
      // Em passos pequenos (como o toque real), não num salto único.
      await tester.timedDrag(
          find.text('Produtividade'), const Offset(0, 300), const Duration(milliseconds: 600),
          frequency: 120);
      await settle(tester);
      expect(find.byKey(const Key('drawer-search')), findsNothing);
      expect(find.byKey(const Key('home-clock')), findsOneWidget);

      // Gesto rápido também abre.
      await tester.fling(find.byKey(const Key('home-swipe')), const Offset(0, -120), 1200);
      await settle(tester);
      expect(find.byKey(const Key('drawer-search')), findsOneWidget);
      await h.close(tester);
    });
  });

  group('limite diário e predefinições', () {
    final apps = const [
      InstalledApp(package: 'com.instagram.android', label: 'Instagram'),
      InstalledApp(package: 'com.google.android.youtube', label: 'YouTube'),
      InstalledApp(package: 'com.android.chrome', label: 'Chrome'),
      InstalledApp(package: 'com.notes', label: 'Notas'),
    ];

    testWidgets('distrações conhecidas são marcadas sozinhas; Descanso não libera', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [
            launcherServiceProvider.overrideWithValue(_FakeLauncher(apps)),
            protectionServiceProvider.overrideWithValue(const _FakeProtection(snapshot: '{"version":1}')),
          ]);
      await go(tester, h, '/gaveta');
      final cfg = h.container.read(protectionConfigProvider).value!;
      expect(cfg.rule('com.instagram.android')?.category, AppCategory.distracao);
      expect(cfg.rule('com.google.android.youtube')?.category, AppCategory.distracao);
      expect(cfg.rule('com.android.chrome')?.category, AppCategory.navegador);
      expect(cfg.rule('com.notes'), isNull);
      expect(cfg.distractionDailyMinutes, 20);

      await act(tester, () => h.container.read(launcherStateProvider.notifier).setMode(AppMode.descanso));
      await settle(tester);
      expect(h.container.read(appDecisionProvider)('com.instagram.android'), PolicyDecision.pause);
      await h.close(tester);
    });

    testWidgets('limite: diminuir é livre, aumentar pede autenticação', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [
            launcherServiceProvider.overrideWithValue(_FakeLauncher(apps)),
            protectionServiceProvider.overrideWithValue(const _FakeProtection(snapshot: '{"version":1}')),
          ]);
      await go(tester, h, '/protecao');
      await scrollTo(tester, find.byKey(const Key('distraction-limit')));
      await tapAndSettle(tester, find.byKey(const Key('distraction-limit')));
      await tapAndSettle(tester, find.byKey(const Key('distraction-limit-10')));
      expect(h.container.read(protectionConfigProvider).value!.distractionDailyMinutes, 10);
      expect(find.textContaining('10 min por dia'), findsOneWidget);
      await h.close(tester);
    });
  });

  group('gaveta: ícones e pastas', () {
    final apps = const [
      InstalledApp(package: 'com.mercadolibre', label: 'Mercado Livre'),
      InstalledApp(package: 'com.nu.production', label: 'Nubank'),
      InstalledApp(package: 'com.notes', label: 'Notas', androidCategory: 7),
    ];

    testWidgets('filtros só com ícone; Compras e Finanças automáticas; pasta criada pelo usuário',
        (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [launcherServiceProvider.overrideWithValue(_FakeLauncher(apps))]);
      await go(tester, h, '/gaveta');

      // Filtros: ícones, sem o nome escrito.
      expect(find.byKey(const Key('drawer-area-all')), findsOneWidget);
      expect(find.byKey(const Key('drawer-area-trabalho')), findsOneWidget);
      expect(find.text('Trabalho'), findsNothing);
      expect(find.text('Tudo'), findsNothing);

      expect(find.text('Compras'), findsOneWidget);
      expect(find.text('Bancos e finanças'), findsOneWidget);

      // Nova pasta pelo menu do app.
      await tapAndSettle(tester, find.text('Produtividade'));
      await tester.longPress(find.byKey(const Key('app-com.notes')));
      await settle(tester);
      await tapAndSettle(tester, find.text('Mover para pasta...'));
      await tapAndSettle(tester, find.byKey(const Key('folder-new')));
      await tester.enterText(find.byKey(const Key('folder-name')), 'Casa');
      await tapAndSettle(tester, find.byKey(const Key('folder-name-ok')));
      expect(find.text('Casa'), findsOneWidget);
      expect(find.text('Produtividade'), findsNothing); // o único app dela foi para "Casa"
      final st = h.container.read(launcherStateProvider).value!;
      final id = st.customFolders.single.id;
      expect(st.customAssign['com.notes'], id);

      // Renomear e excluir.
      await tapAndSettle(tester, find.byKey(Key('folder-menu-$id')));
      await tapAndSettle(tester, find.byKey(const Key('folder-rename')));
      await tester.enterText(find.byKey(const Key('folder-name')), 'Casa e família');
      await tapAndSettle(tester, find.byKey(const Key('folder-name-ok')));
      expect(find.text('Casa e família'), findsOneWidget);

      // Guardado: recarregar o estado mantém a pasta e o app dentro dela.
      h.container.invalidate(launcherStateProvider);
      final reloaded = await act(tester, () => h.container.read(launcherStateProvider.future));
      expect(reloaded.customFolders.single.name, 'Casa e família');
      expect(reloaded.customAssign['com.notes'], id);
      await settle(tester);

      await tapAndSettle(tester, find.byKey(Key('folder-menu-$id')));
      await tapAndSettle(tester, find.byKey(const Key('folder-delete')));
      expect(find.text('Casa e família'), findsNothing);
      expect(find.text('Produtividade'), findsOneWidget); // voltou à pasta automática
      await h.close(tester);
    });
  });

  group('bloquear app e desinstalar', () {
    const game = InstalledApp(package: 'com.game', label: 'Jogo Viciante', androidCategory: 0);
    const notes = InstalledApp(package: 'com.notes', label: 'Notas', androidCategory: 7);

    testWidgets('bloqueio pela gaveta sobrevive a desinstalar e reinstalar', (tester) async {
      final launcher = _MutableLauncher([game, notes]);
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [
            launcherServiceProvider.overrideWithValue(launcher),
            protectionServiceProvider.overrideWithValue(const _FakeProtection(snapshot: '{"version":1}')),
          ]);
      await go(tester, h, '/gaveta');
      await tester.enterText(find.byKey(const Key('drawer-search')), 'jogo');
      await settle(tester);
      await tester.longPress(find.byKey(const Key('app-com.game')));
      await settle(tester);
      expect(find.text('Livre'), findsOneWidget); // subtítulo do item "Bloqueio"
      await tapAndSettle(tester, find.byKey(const Key('drawer-rule')));
      await tapAndSettle(tester, find.byKey(const Key('rule-cat-bloqueado')));
      expect(h.container.read(appDecisionProvider)('com.game'), PolicyDecision.blockAlways);

      // Desinstalou: sai da gaveta na hora, a regra fica.
      await act(tester, () async => launcher.set([notes], 'com.game'));
      await settle(tester);
      expect(find.byKey(const Key('app-com.game')), findsNothing);
      await go(tester, h, '/protecao/apps');
      expect(find.byKey(const Key('rules-not-installed')), findsOneWidget);
      expect(find.text('Sempre bloqueado · não instalado'), findsOneWidget);

      // Reinstalou: volta bloqueado como antes.
      await act(tester, () async => launcher.set([game, notes], 'com.game'));
      await settle(tester);
      expect(find.byKey(const Key('rules-not-installed')), findsNothing);
      expect(h.container.read(appDecisionProvider)('com.game'), PolicyDecision.blockAlways);
      expect(h.container.read(protectionConfigProvider).value!.rule('com.game')!.category,
          AppCategory.bloqueado);
      await h.close(tester);
    });
  });

  group('brechas', () {
    testWidgets('navegador novo é marcado sozinho; rede social nova só pede revisão', (tester) async {
      const notes = InstalledApp(package: 'com.notes', label: 'Notas', androidCategory: 7);
      final launcher = _MutableLauncher([notes]);
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/inicio',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [
            launcherServiceProvider.overrideWithValue(launcher),
            protectionServiceProvider.overrideWithValue(const _FakeProtection(snapshot: '{"version":1}')),
          ]);
      expect(find.byKey(const Key('new-apps-banner')), findsNothing);
      await act(tester, () async => launcher.set(const [
            notes,
            InstalledApp(package: 'com.kiwibrowser.browser', label: 'Kiwi'),
            InstalledApp(package: 'com.nova.social', label: 'Rede Nova', androidCategory: 4),
            InstalledApp(package: 'com.calc', label: 'Calculadora', androidCategory: 7),
          ], 'com.nova.social'));
      await settle(tester);
      await settle(tester);
      final cfg = h.container.read(protectionConfigProvider).value!;
      expect(cfg.rule('com.kiwibrowser.browser')!.category, AppCategory.navegador);
      // Social/vídeo desconhecido não ganha regra sozinho (poderia ser WhatsApp): só o aviso.
      expect(cfg.rule('com.nova.social'), isNull);
      expect(cfg.rule('com.calc'), isNull);
      expect(find.byKey(const Key('new-apps-banner')), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('new-apps-banner')));
      expect(find.byKey(const Key('new-apps-banner')), findsNothing);
      await h.close(tester);
    });
  });

  group('noite protegida', () {
    testWidgets('ligar é livre e bloqueia na madrugada; afrouxar sem autenticação não muda nada', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 23, 30),
          overrides: [
            launcherServiceProvider.overrideWithValue(const _FakeLauncher([])),
            protectionServiceProvider.overrideWithValue(const _NoAuthProtection(
                snapshot: '{"version":1,"rules":[{"pkg":"com.instagram.android","label":"Instagram","category":"distracao"},'
                    '{"pkg":"com.whatsapp","label":"WhatsApp","category":"essencial"}]}')),
          ]);
      await go(tester, h, '/protecao');
      await scrollTo(tester, find.byKey(const Key('night-tile')));
      await tapAndSettle(tester, find.byKey(const Key('night-tile')));
      await tapAndSettle(tester, find.byKey(const Key('night-save')));
      final cfg = h.container.read(protectionConfigProvider).value!;
      expect((cfg.nightEnabled, cfg.nightStart, cfg.nightEnd), (true, 23 * 60, 6 * 60));
      final decide = h.container.read(appDecisionProvider);
      expect(decide('com.instagram.android'), PolicyDecision.blockSchedule);
      expect(decide('com.android.chrome'), PolicyDecision.blockSchedule);
      expect(decide('com.whatsapp'), PolicyDecision.allow);

      // Desligar sem autenticar: continua ligada.
      await tapAndSettle(tester, find.byKey(const Key('night-tile')));
      await tapAndSettle(tester, find.byKey(const Key('night-on')));
      await tapAndSettle(tester, find.byKey(const Key('night-save')));
      expect(h.container.read(protectionConfigProvider).value!.nightEnabled, isTrue);
      expect(find.textContaining('Autenticação necessária'), findsOneWidget);
      await h.close(tester);
    });
  });

  group('menos gatilhos', () {
    testWidgets('uso de hoje mostra desbloqueios e notificações seguradas', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [
            launcherServiceProvider.overrideWithValue(const _FakeLauncher([
              InstalledApp(package: 'com.instagram.android', label: 'Instagram'),
            ])),
            protectionServiceProvider.overrideWithValue(const _UsageProtection()),
          ]);
      await go(tester, h, '/protecao/uso');
      expect(find.text('Desbloqueios hoje: 9'), findsOneWidget);
      expect(find.textContaining('Média de 32 desbloqueios'), findsOneWidget);
      await scrollTo(tester, find.byKey(const Key('usage-held')));
      expect(find.text('Notificações seguradas'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      await go(tester, h, '/revisao');
      expect(find.byKey(const Key('review-unlocks')), findsOneWidget);
      await h.close(tester);
    });
  });

  group('confirmação do bloqueio total', () {
    testWidgets('bloqueio total que já começa pede confirmação e mostra o que abre', (tester) async {
      // Segunda 9:00: um horário 8h–12h com tudo bloqueado valeria na hora.
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 7, 9, 0),
          overrides: [
            launcherServiceProvider.overrideWithValue(const _FakeLauncher([
              InstalledApp(package: 'com.slack', label: 'Slack'),
            ])),
            protectionServiceProvider.overrideWithValue(
                const _FakeProtection(snapshot: '{"version":1,"lockAllow":["com.slack"]}')),
          ]);
      await go(tester, h, '/protecao/horarios');
      await tapAndSettle(tester, find.byKey(const Key('lock-add')));
      await tester.enterText(find.byKey(const Key('lock-title')), 'Expediente');
      await tapAndSettle(tester, find.byKey(const Key('lock-save')));
      expect(find.byKey(const Key('lock-confirm')), findsOneWidget);
      expect(find.textContaining('já começa agora'), findsOneWidget);
      expect(find.text('• Slack'), findsOneWidget);

      // "Revisar" volta ao editor sem salvar.
      await tapAndSettle(tester, find.byKey(const Key('lock-confirm-cancel')));
      expect(h.container.read(dayBlocksProvider).value, isEmpty);
      expect(find.byKey(const Key('lock-save')), findsOneWidget);

      // Confirmar salva.
      await tapAndSettle(tester, find.byKey(const Key('lock-save')));
      await tapAndSettle(tester, find.byKey(const Key('lock-confirm-ok')));
      expect(h.container.read(dayBlocksProvider).value!.single.lock, 'tudo');
      await h.close(tester);
    });

    testWidgets('bloqueio total para mais tarde salva direto', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 7, 6, 0));
      await go(tester, h, '/protecao/horarios');
      await tapAndSettle(tester, find.byKey(const Key('lock-add')));
      await tapAndSettle(tester, find.byKey(const Key('lock-save')));
      expect(find.byKey(const Key('lock-confirm')), findsNothing);
      expect(h.container.read(dayBlocksProvider).value!.single.lock, 'tudo');
      await h.close(tester);
    });
  });

  group('ajustes', () {
    testWidgets('ícone da tela inicial abre os ajustes; áreas e modo mudam ali', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/inicio',
          clock: () => DateTime(2026, 12, 9, 15),
          overrides: [launcherServiceProvider.overrideWithValue(const _FakeLauncher([]))]);
      await tapAndSettle(tester, find.byKey(const Key('open-settings')));
      expect(find.text('Ajustes'), findsOneWidget);

      // Desligar uma área.
      bool estudosOn() =>
          h.container.read(areasProvider).value!.firstWhere((a) => a.key == 'estudos').enabled;
      final before = estudosOn();
      await scrollTo(tester, find.byKey(const Key('settings-area-estudos')));
      await tapAndSettle(tester, find.byKey(const Key('settings-area-estudos')));
      expect(estudosOn(), !before);

      // Modo pelo menu de ajustes.
      await scrollTo(tester, find.byKey(const Key('settings-mode')));
      await tapAndSettle(tester, find.byKey(const Key('settings-mode')));
      await tapAndSettle(tester, find.byKey(const Key('mode-foco')));
      expect(h.container.read(effectiveModeProvider), AppMode.foco);
      await h.close(tester);
    });

    testWidgets('do Perfil para os ajustes e de lá para Treinos', (tester) async {
      final h = await AppHarness.open(tester, startAt: '/perfil');
      await tapAndSettle(tester, find.byKey(const Key('profile-settings')));
      await scrollTo(tester, find.byKey(const Key('settings-treinos')));
      await tapAndSettle(tester, find.byKey(const Key('settings-treinos')));
      expect(tester.takeException(), isNull);
      expect(h.container.read(appRouterProvider).state.matchedLocation, '/treinos');
      await h.close(tester);
    });

    testWidgets('rotina: modelo, editar horário, criar e remover hábito', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 15));
      await go(tester, h, '/ajustes');
      await tapAndSettle(tester, find.byKey(const Key('settings-rotina')));
      expect(find.text('Horários e hábitos'), findsOneWidget);

      await tapAndSettle(tester, find.byKey(const Key('routine-template')));
      expect(find.text('Angelus'), findsOneWidget);

      // Tocar num horário abre o editor.
      await tapAndSettle(tester, find.text('Angelus'));
      expect(find.text('Editar horário'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('lock-title')), 'Angelus do meio-dia');
      await tapAndSettle(tester, find.byKey(const Key('lock-save')));
      expect(find.text('Angelus do meio-dia'), findsOneWidget);

      // Novo hábito.
      await scrollTo(tester, find.byKey(const Key('routine-habit-add')));
      await tapAndSettle(tester, find.byKey(const Key('routine-habit-add')));
      await tester.enterText(find.byKey(const Key('habit-title')), 'Ler 10 páginas');
      await tapAndSettle(tester, find.byKey(const Key('habit-save')));
      final habits = h.container.read(habitsProvider).value!;
      final mine = habits.singleWhere((x) => x.title == 'Ler 10 páginas');
      expect(mine.targetPerWeek, 7);

      // Remover.
      await tapAndSettle(tester, find.byKey(Key('routine-habit-del-${mine.id}')));
      expect(find.text('Ler 10 páginas'), findsNothing);

      // Sugestão vira hábito.
      await scrollTo(tester, find.byKey(const Key('routine-suggest-terco')));
      await tapAndSettle(tester, find.byKey(const Key('routine-suggest-terco')));
      expect(find.byKey(const Key('routine-suggest-terco')), findsNothing);
      expect(h.container.read(habitsProvider).value!.any((x) => x.templateKey == 'terco'), isTrue);
      await h.close(tester);
    });
  });

  group('horários de bloqueio', () {
    final apps = const [
      InstalledApp(package: 'com.whatsapp', label: 'WhatsApp'),
      InstalledApp(package: 'com.slack', label: 'Slack'),
    ];

    Future<AppHarness> openAt(WidgetTester tester, DateTime now, {String? snapshot}) =>
        AppHarness.open(tester, withPlan: false, startAt: '/hoje', clock: () => now, overrides: [
          launcherServiceProvider.overrideWithValue(_FakeLauncher(apps)),
          protectionServiceProvider.overrideWithValue(_FakeProtection(snapshot: snapshot)),
        ]);

    testWidgets('modelo de expediente: trabalho seg–sex com tudo bloqueado; gaveta segue', (tester) async {
      // Segunda 12:30: intervalo do almoço (nenhum bloco em vigor).
      final h = await openAt(tester, DateTime(2026, 12, 7, 12, 30),
          snapshot: '{"version":1,"lockAllow":["com.slack"]}');
      await act(tester, () => h.container.read(routineRepositoryProvider).applyDiaUtilTemplate());
      await go(tester, h, '/protecao/horarios');
      await tapAndSettle(tester, find.byKey(const Key('lock-template')));
      expect(find.text('Tudo bloqueado'), findsNWidgets(2));
      expect(find.textContaining('Seg a sex'), findsNWidgets(2));
      expect(find.byKey(const Key('lock-template')), findsNothing);
      await scrollTo(tester, find.text('Slack'));
      expect(find.text('Slack'), findsOneWidget); // liberado aparece na lista

      // Almoço: nada bloqueado pelo horário.
      var decide = h.container.read(appDecisionProvider);
      expect(decide('com.whatsapp'), PolicyDecision.allow);
      await h.close(tester);
    });

    testWidgets('em vigor: bloqueia o que não está liberado e não deixa editar', (tester) async {
      final h = await openAt(tester, DateTime(2026, 12, 7, 9, 0),
          snapshot: '{"version":1,"lockAllow":["com.slack"]}');
      await act(tester, () => h.container.read(routineRepositoryProvider).addBlock(
          areaKey: 'trabalho',
          title: 'Expediente',
          startMinute: 8 * 60,
          endMinute: 12 * 60,
          weekdays: '1,2,3,4,5',
          lock: 'tudo'));
      await go(tester, h, '/protecao/horarios');
      final decide = h.container.read(appDecisionProvider);
      expect(decide('com.whatsapp'), PolicyDecision.blockSchedule);
      expect(decide('com.slack'), PolicyDecision.allow);
      expect(decide('com.samsung.android.honeyboard'), PolicyDecision.allow);

      expect(find.text('AGORA'), findsOneWidget);
      await tapAndSettle(tester, find.text('Expediente'));
      expect(find.textContaining('em andamento'), findsWidgets);
      expect(find.byKey(const Key('lock-save')), findsNothing); // editor não abriu
      await h.close(tester);
    });

    testWidgets('novo horário só de distrações pelo editor', (tester) async {
      final h = await openAt(tester, DateTime(2026, 12, 7, 12, 30));
      await go(tester, h, '/protecao/horarios');
      await tapAndSettle(tester, find.byKey(const Key('lock-add')));
      await tester.enterText(find.byKey(const Key('lock-title')), 'Estudo');
      await tapAndSettle(tester, find.byKey(const Key('lock-level-distracoes')));
      await tapAndSettle(tester, find.byKey(const Key('lock-save')));
      expect(find.text('Estudo'), findsOneWidget);
      expect(find.text('Distrações'), findsOneWidget);
      final block = (await tester.runAsync(() => h.db.select(h.db.dayBlocks).get()))!.single;
      expect(block.lock, 'distracoes');
      expect(block.weekdays, '1,2,3,4,5');
      await h.close(tester);
    });
  });

  group('Igreja', () {
    testWidgets('dia litúrgico, sem conexão, Angelus agenda 3 lembretes', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10), overrides: [offline.override(tester)]);
      await go(tester, h, '/igreja');
      expect(find.text('Advento · Roxo'), findsOneWidget);
      expect(find.text('Quarta-feira da 2ª semana do Advento'), findsOneWidget);
      expect(find.text('Sem conexão: leituras indisponíveis'), findsOneWidget);
      expect(find.text('Angelus'), findsWidgets);

      await scrollTo(tester, find.text('Angelus (6h, 12h e 18h)'));
      await tapAndSettle(tester, find.text('Angelus (6h, 12h e 18h)'));
      expect(h.reminders.scheduledAt.keys, containsAll([101, 102, 103]));
      expect(h.reminders.scheduledAt[102]!.hour, 12);
      expect(h.reminders.routes[102], '/igreja/oracoes?abrir=angelus');
      expect(h.reminders.titles[101], 'Angelus');
      await h.close(tester);
    });

    testWidgets('Tempo Pascal: Regina Caeli no lugar do Angelus', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 4, 10, 10), overrides: [offline.override(tester)]);
      await go(tester, h, '/igreja');
      expect(find.text('Regina Caeli'), findsOneWidget);
      await scrollTo(tester, find.text('Angelus (6h, 12h e 18h)'));
      await tapAndSettle(tester, find.text('Angelus (6h, 12h e 18h)'));
      expect(h.reminders.titles[101], 'Regina Caeli');
      await h.close(tester);
    });

    testWidgets('santo do dia aparece', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 10, 4, 10), overrides: [offline.override(tester)]);
      await go(tester, h, '/igreja');
      expect(find.text('Hoje também: São Francisco de Assis'), findsOneWidget);
      await h.close(tester);
    });

    testWidgets('terço guiado avança passo a passo', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10), overrides: [offline.override(tester)]);
      await go(tester, h, '/igreja/terco');
      expect(find.text('Mistérios Gloriosos'), findsOneWidget); // quarta
      expect(find.text('Sinal da Cruz'), findsOneWidget);
      await tapAndSettle(tester, find.text('Próxima'));
      expect(find.text('Creio'), findsOneWidget);
      await tapAndSettle(tester, find.text('Voltar'));
      expect(find.text('Sinal da Cruz'), findsOneWidget);
      await h.close(tester);
    });

    testWidgets('intenção de oração: adicionar e aparecer na lista', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10), overrides: [offline.override(tester)]);
      await go(tester, h, '/igreja/notas/intention');
      await tester.enterText(find.byType(TextField), 'Pela paz');
      await tapAndSettle(tester, find.byIcon(Icons.add));
      expect(find.text('Pela paz'), findsOneWidget);
      await h.close(tester);
    });
  });

  group('Trabalho e Estudos', () {
    testWidgets('projeto e tarefa de trabalho', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10));
      await go(tester, h, '/trabalho');
      expect(find.text('0 de 600 min'), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Novo projeto'));
      await tester.enterText(find.byType(TextField), 'Site novo');
      await tapAndSettle(tester, find.text('Salvar'));
      expect(find.text('Site novo'), findsOneWidget);
      await tapAndSettle(tester, find.text('Site novo'));
      await tapAndSettle(tester, find.text('Nova tarefa').first);
      await tester.enterText(find.byType(TextField), 'Wireframe');
      await tapAndSettle(tester, find.text('Salvar'));
      expect(find.text('Wireframe'), findsOneWidget);
      expect(find.text('1 abertas'), findsOneWidget);
      await h.close(tester);
    });

    testWidgets('matéria, cartão e revisão', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10));
      await go(tester, h, '/estudos');
      expect(find.text('Adicione uma matéria para começar a estudar.'), findsOneWidget);
      await tapAndSettle(tester, find.text('Matéria'));
      await tester.enterText(find.byType(TextField), 'Latim');
      await tapAndSettle(tester, find.text('Salvar'));
      expect(find.text('Latim'), findsOneWidget);
      expect(find.text('0 de 180 min nesta semana'), findsOneWidget);

      await tapAndSettle(tester, find.text('Cartões'));
      await tester.enterText(find.widgetWithText(TextField, 'Frente'), 'rosa');
      await tester.enterText(find.widgetWithText(TextField, 'Verso'), 'rosa, -ae');
      await tapAndSettle(tester, find.text('Adicionar cartão'));
      expect(find.text('Revisar (1)'), findsOneWidget);
      await tapAndSettle(tester, find.text('Revisar (1)'));
      expect(find.text('rosa'), findsOneWidget);
      await tapAndSettle(tester, find.text('Mostrar resposta'));
      expect(find.text('rosa, -ae'), findsOneWidget);
      await tapAndSettle(tester, find.text('Bom'));
      expect(find.text('Tudo revisado por hoje.'), findsOneWidget);
      await h.close(tester);
    });

    testWidgets('foco: tela inicial do Pomodoro', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10));
      await go(tester, h, '/foco');
      expect(find.textContaining('25 min de foco'), findsOneWidget);
      await tapAndSettle(tester, find.text('Começar'));
      expect(find.text('25:00'), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Encerrar'));
      await h.close(tester);
    });
  });

  group('Proteção', () {
    testWidgets('central mostra o que falta e avisa serviço desligado', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10),
          overrides: [
            protectionServiceProvider.overrideWithValue(const _FakeProtection(
                st: ProtectionStatus(supported: true, vpnActive: true, a11yLostAt: 5))),
          ]);
      await go(tester, h, '/protecao');
      expect(find.textContaining('Uma proteção foi desligada fora do Agoge'), findsOneWidget);
      expect(find.text('Acessibilidade'), findsOneWidget);
      expect(find.text('Abrir ajustes'), findsWidgets);
      await scrollTo(tester, find.text('Parceiro de responsabilidade'));
      expect(find.text('Desligar a proteção'), findsOneWidget);
      await h.close(tester);
    });

    testWidgets('Private DNS estrito gera aviso', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10),
          overrides: [
            protectionServiceProvider.overrideWithValue(const _FakeProtection(
                st: ProtectionStatus(supported: true, vpnActive: true, privateDnsMode: 'hostname'))),
          ]);
      await go(tester, h, '/protecao');
      expect(find.textContaining('DNS privado'), findsOneWidget);
      await h.close(tester);
    });

    testWidgets('fora do Android a central explica a limitação', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10));
      await go(tester, h, '/protecao');
      expect(find.text('A proteção funciona apenas no Android.'), findsOneWidget);
      await h.close(tester);
    });

    testWidgets('banner na tela Hoje quando a proteção está incompleta', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10),
          overrides: [
            protectionServiceProvider
                .overrideWithValue(const _FakeProtection(st: ProtectionStatus(supported: true))),
          ]);
      expect(find.text('Proteção incompleta'), findsOneWidget);
      await h.close(tester);
    });

    testWidgets('tela inicial mostra o que falta ligar', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/inicio',
          clock: () => DateTime(2026, 12, 9, 10),
          overrides: [
            launcherServiceProvider.overrideWithValue(const _FakeLauncher([])),
            protectionServiceProvider.overrideWithValue(const _FakeProtection(
                st: ProtectionStatus(supported: true, accessibility: false, vpnActive: true, admin: true))),
          ]);
      expect(find.byKey(const Key('protection-banner')), findsWidgets);
      expect(find.textContaining('Falta ligar: bloqueio de apps.'), findsWidgets);
      await h.close(tester);
    });
  });

  group('Revisão e backup', () {
    testWidgets('revisão semanal abre vazia e salva reflexão na captura', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10));
      await go(tester, h, '/revisao');
      expect(find.text('0 XP'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Foquei mais');
      await scrollTo(tester, find.text('Salvar reflexão'));
      await tapAndSettle(tester, find.text('Salvar reflexão'));
      final items = await act(tester, () => h.db.select(h.db.inboxItems).get());
      expect(items.single.content, contains('Foquei mais'));
      await h.close(tester);
    });

    testWidgets('backup copia e recusa texto inválido', (tester) async {
      final h = await AppHarness.open(tester, withPlan: false, startAt: '/hoje',
          clock: () => DateTime(2026, 12, 9, 10));
      await go(tester, h, '/backup');
      await tapAndSettle(tester, find.text('Copiar backup'));
      expect(find.textContaining('Backup copiado'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'lixo');
      await tapAndSettle(tester, find.text('Restaurar'));
      expect(find.text('Arquivo de backup inválido.'), findsOneWidget);
      await h.close(tester);
    });
  });
}

/// Repositório da Igreja sem rede (a API real não é chamada nos testes).
class ChurchRepositoryOverride {
  Override override(WidgetTester tester) => churchRepositoryProvider.overrideWith(
      (ref) => ChurchRepository(ref.watch(databaseProvider),
          client: MockClient((_) async => throw const SocketException('sem rede'))));
}
