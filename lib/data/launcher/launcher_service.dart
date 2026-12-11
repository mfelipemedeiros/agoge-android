import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// App instalado exibido na gaveta.
class InstalledApp {
  const InstalledApp({required this.package, required this.label, this.androidCategory = -1});
  final String package;
  final String label;

  /// `ApplicationInfo.category` do Android (-1 = indefinida).
  final int androidCategory;
}

/// Ponte com o launcher nativo (ADR-014). No iOS e nos testes usa a versão sem efeito.
abstract class LauncherService {
  /// `true` só onde o Agoge pode ser o app inicial (Android).
  bool get isSupported;
  Future<List<InstalledApp>> apps();
  Future<Uint8List?> icon(String package);
  Future<bool> launch(String package);
  Future<void> appInfo(String package);
  Future<bool> isDefaultLauncher();
  Future<void> openLauncherSettings();

  /// Home pressionado com o app aberto.
  Stream<void> get homePressed;

  /// Pacote instalado, removido ou atualizado.
  Stream<String> get packagesChanged;

  /// Rota pedida por uma tela nativa (ex.: bloqueio -> oração) com o app aberto.
  Stream<String> get routeRequests;

  /// Rota pedida na abertura a frio (consome o valor).
  Future<String?> pendingRoute();

  /// Avisa o lado nativo que a primeira tela foi desenhada.
  Future<void> markReady();

  /// Textos dos widgets da tela inicial (o nativo só desenha).
  Future<void> setWidgetData(Map<String, String> data);

  /// Abre o seletor de compartilhamento do sistema com [text].
  Future<void> shareText(String text);
}

class NoopLauncherService implements LauncherService {
  const NoopLauncherService();
  @override
  bool get isSupported => false;
  @override
  Future<List<InstalledApp>> apps() async => const [];
  @override
  Future<Uint8List?> icon(String package) async => null;
  @override
  Future<bool> launch(String package) async => false;
  @override
  Future<void> appInfo(String package) async {}
  @override
  Future<bool> isDefaultLauncher() async => false;
  @override
  Future<void> openLauncherSettings() async {}
  @override
  Stream<void> get homePressed => const Stream.empty();
  @override
  Stream<String> get packagesChanged => const Stream.empty();
  @override
  Stream<String> get routeRequests => const Stream.empty();
  @override
  Future<String?> pendingRoute() async => null;
  @override
  Future<void> markReady() async {}
  @override
  Future<void> setWidgetData(Map<String, String> data) async {}
  @override
  Future<void> shareText(String text) async {}
}

class AndroidLauncherService implements LauncherService {
  AndroidLauncherService() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'homePressed') _home.add(null);
      if (call.method == 'openRoute') _routes.add(call.arguments as String);
      if (call.method == 'packagesChanged') _packages.add(call.arguments as String);
    });
  }

  static const _channel = MethodChannel('br.com.agoge/launcher');
  final _home = StreamController<void>.broadcast();
  final _routes = StreamController<String>.broadcast();
  final _packages = StreamController<String>.broadcast();

  @override
  bool get isSupported => true;

  @override
  Future<List<InstalledApp>> apps() async {
    final raw = await _channel.invokeListMethod<Map>('listApps') ?? const [];
    return [
      for (final m in raw)
        InstalledApp(
            package: m['package'] as String,
            label: m['label'] as String,
            androidCategory: (m['category'] as num?)?.toInt() ?? -1),
    ];
  }

  @override
  Future<Uint8List?> icon(String package) =>
      _channel.invokeMethod<Uint8List>('icon', {'package': package});

  @override
  Future<bool> launch(String package) async =>
      await _channel.invokeMethod<bool>('launch', {'package': package}) ?? false;

  @override
  Future<void> appInfo(String package) =>
      _channel.invokeMethod('appInfo', {'package': package});

  @override
  Future<bool> isDefaultLauncher() async =>
      await _channel.invokeMethod<bool>('isDefaultLauncher') ?? false;

  @override
  Future<void> openLauncherSettings() => _channel.invokeMethod('openLauncherSettings');

  @override
  Stream<void> get homePressed => _home.stream;

  @override
  Stream<String> get packagesChanged => _packages.stream;

  @override
  Stream<String> get routeRequests => _routes.stream;

  @override
  Future<String?> pendingRoute() => _channel.invokeMethod<String>('pendingRoute');

  @override
  Future<void> markReady() => _channel.invokeMethod('markReady');

  @override
  Future<void> setWidgetData(Map<String, String> data) => _channel.invokeMethod('setWidgetData', data);

  @override
  Future<void> shareText(String text) => _channel.invokeMethod('shareText', {'text': text});
}

LauncherService createLauncherService() =>
    Platform.isAndroid ? AndroidLauncherService() : const NoopLauncherService();
