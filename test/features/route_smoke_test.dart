import 'dart:io';

import 'package:agoge/data/blocking/protection_service.dart';
import 'package:agoge/data/blocking/protection_state.dart';
import 'package:agoge/data/church/church_state.dart';
import 'package:agoge/data/launcher/launcher_service.dart';
import 'package:agoge/data/launcher/launcher_state.dart';
import 'package:agoge/data/providers.dart';
import 'package:agoge/data/repositories/church_repository.dart';
import 'package:agoge/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' show FlutterError, FlutterErrorDetails, Size;

import '../support/harness.dart';

class _Launcher extends NoopLauncherService {
  const _Launcher();
  @override
  Future<List<InstalledApp>> apps() async => const [
        InstalledApp(package: 'com.instagram.android', label: 'Instagram'),
        InstalledApp(package: 'com.android.chrome', label: 'Chrome'),
        InstalledApp(package: 'com.whatsapp', label: 'WhatsApp', androidCategory: 4),
        InstalledApp(package: 'com.notes', label: 'Notas com um nome bem comprido para testar', androidCategory: 7),
      ];
}

class _Protection extends NoopProtectionService {
  const _Protection();
  @override
  bool get isSupported => true;
  @override
  Future<ProtectionStatus> status() async => const ProtectionStatus(supported: true, a11yLostAt: 1);
  @override
  Future<String?> loadSnapshot() async =>
      '{"version":1,"night":{"enabled":true,"start":1380,"end":360},'
      '"rules":[{"pkg":"com.instagram.android","label":"Instagram","category":"distracao"}]}';
  @override
  Future<Map<String, int>> unlockHistory() async => {'20261209': 9, '20261208': 30};
  @override
  Future<Map<String, int>> digest() async => {'com.instagram.android': 4};
}

/// Todas as rotas em tela pequena (360×690) e fonte 130% (ADR-005/TAG):
/// nenhuma pode estourar nem lançar exceção.
const routes = [
  '/inicio', '/gaveta', '/hoje', '/treinos', '/exercicios', '/progresso', '/perfil',
  '/ajustes', '/ajustes/rotina', '/protecao', '/protecao/apps', '/protecao/horarios',
  '/protecao/videos-curtos', '/protecao/parceiro', '/protecao/uso', '/protecao/desligar',
  '/igreja', '/igreja/liturgia', '/igreja/oracoes', '/igreja/terco', '/igreja/exame',
  '/igreja/notas/intencoes', '/trabalho', '/estudos', '/foco', '/revisao', '/backup',
  '/sos', '/checkin/manha', '/checkin/noite', '/rotina/manha', '/rotina/noite',
  '/gerador', '/perfil/editar', '/creditos', '/boas-vindas',
];

void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('rotas em 360×690, fonte ${scale}x: sem estouro nem exceção', (tester) async {
      tester.view.physicalSize = const Size(360 * 3, 690 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final problems = <String>[];
      var current = '(abertura)';
      final previous = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails d) {
        problems.add('$current: ${d.exceptionAsString().split('\n').first}');
      };
      final h = await AppHarness.open(tester, withPlan: true, startAt: '/inicio',
          clock: () => DateTime(2026, 12, 9, 21, 15),
          overrides: [
            launcherServiceProvider.overrideWithValue(const _Launcher()),
            protectionServiceProvider.overrideWithValue(const _Protection()),
            churchRepositoryProvider.overrideWith((ref) => ChurchRepository(ref.watch(databaseProvider),
                client: MockClient((_) async => throw const SocketException('sem rede')))),
          ]);

      for (final r in [...routes, '/plano/${h.planId}']) {
        current = r;
        h.container.read(appRouterProvider).go(r);
        await settle(tester);
        final ex = tester.takeException();
        if (ex != null) problems.add('$r: $ex');
      }
      FlutterError.onError = previous;
      await h.close(tester);
      expect(problems, isEmpty, reason: problems.toSet().join('\n'));
    });
  }
}
