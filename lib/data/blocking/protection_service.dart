import 'dart:io' show Platform;

import 'package:flutter/services.dart';

/// Estado dos serviços de proteção no aparelho.
class ProtectionStatus {
  const ProtectionStatus({
    this.supported = false,
    this.protectionEnabled = true,
    this.accessibility = false,
    this.vpnActive = false,
    this.vpnConsent = false,
    this.admin = false,
    this.notificationAccess = false,
    this.privateDnsMode,
    this.a11yLostAt = 0,
    this.vpnLostAt = 0,
    this.adminLostAt = 0,
    this.batteryUnrestricted = true,
  });
  final bool supported;
  final bool protectionEnabled;
  final bool accessibility;
  final bool vpnActive;
  final bool vpnConsent;
  final bool admin;
  final bool notificationAccess;
  final String? privateDnsMode;
  final int a11yLostAt;
  final int vpnLostAt;
  final int adminLostAt;

  /// Bateria "sem restrições": sem isso, alguns Android (Samsung) matam os serviços.
  final bool batteryUnrestricted;

  /// Há algo desligado que deveria estar ligado?
  bool get hasProblem =>
      supported && protectionEnabled && (!accessibility || !admin || !vpnActive);

  /// Alguma proteção foi desligada à força (nos Ajustes do sistema)?
  bool get tampered => supported && protectionEnabled && (a11yLostAt > 0 || vpnLostAt > 0 || adminLostAt > 0);

  /// Private DNS estrito substitui o DNS da VPN (o filtro de sites deixa de valer).
  bool get strictPrivateDns => privateDnsMode == 'hostname';

  factory ProtectionStatus.fromMap(Map<dynamic, dynamic> m) => ProtectionStatus(
        supported: true,
        protectionEnabled: m['protectionEnabled'] as bool? ?? true,
        accessibility: m['accessibility'] as bool? ?? false,
        vpnActive: m['vpnActive'] as bool? ?? false,
        vpnConsent: m['vpnConsent'] as bool? ?? false,
        admin: m['admin'] as bool? ?? false,
        notificationAccess: m['notificationAccess'] as bool? ?? false,
        privateDnsMode: m['privateDnsMode'] as String?,
        a11yLostAt: (m['a11yLostAt'] as num?)?.toInt() ?? 0,
        vpnLostAt: (m['vpnLostAt'] as num?)?.toInt() ?? 0,
        adminLostAt: (m['adminLostAt'] as num?)?.toInt() ?? 0,
        batteryUnrestricted: m['batteryUnrestricted'] as bool? ?? true,
      );
}

/// Estado da espera para desligar a proteção.
class FrictionStatus {
  const FrictionStatus({this.requested = false, this.remaining = Duration.zero, this.wait = const Duration(minutes: 15)});
  final bool requested;
  final Duration remaining;
  final Duration wait;
  bool get ready => requested && remaining == Duration.zero;
}

/// Ponte com a proteção nativa (ADR-015/016). Sem efeito fora do Android.
abstract class ProtectionService {
  bool get isSupported;
  Future<ProtectionStatus> status();
  Future<String?> loadSnapshot();
  Future<bool> saveSnapshot(String json);
  Future<void> openAccessibilitySettings();
  Future<void> openNotificationAccessSettings();
  Future<void> openAppDetails();
  Future<void> requestBatteryUnrestricted();
  Future<void> requestAdmin();
  Future<bool> startVpn();
  Future<bool> stopVpn();
  Future<FrictionStatus> friction();
  Future<FrictionStatus> requestDisable();
  Future<FrictionStatus> cancelDisable();
  Future<bool> confirmDisable(String phrase);
  Future<void> enable();
  Future<bool> authenticate();
  Future<Map<String, int>> usageToday();
  Future<Map<String, int>> shortUsageToday();
  Future<Map<String, int>> digest();

  /// Desbloqueios da tela por dia (aaaammdd -> quantidade), últimos 15 dias.
  Future<Map<String, int>> unlockHistory();
  Future<List<String>> dumpIds();

  /// Escala de cinza do sistema (precisa de WRITE_SECURE_SETTINGS); `false` se negado.
  Future<bool> setGrayscale(bool on);
}

class NoopProtectionService implements ProtectionService {
  const NoopProtectionService();
  @override
  bool get isSupported => false;
  @override
  Future<ProtectionStatus> status() async => const ProtectionStatus();
  @override
  Future<String?> loadSnapshot() async => null;
  @override
  Future<bool> saveSnapshot(String json) async => false;
  @override
  Future<void> openAccessibilitySettings() async {}
  @override
  Future<void> openNotificationAccessSettings() async {}
  @override
  Future<void> openAppDetails() async {}
  @override
  Future<void> requestBatteryUnrestricted() async {}
  @override
  Future<void> requestAdmin() async {}
  @override
  Future<bool> startVpn() async => false;
  @override
  Future<bool> stopVpn() async => false;
  @override
  Future<FrictionStatus> friction() async => const FrictionStatus();
  @override
  Future<FrictionStatus> requestDisable() async => const FrictionStatus();
  @override
  Future<FrictionStatus> cancelDisable() async => const FrictionStatus();
  @override
  Future<bool> confirmDisable(String phrase) async => false;
  @override
  Future<void> enable() async {}
  @override
  Future<bool> authenticate() async => true;
  @override
  Future<Map<String, int>> usageToday() async => const {};
  @override
  Future<Map<String, int>> shortUsageToday() async => const {};
  @override
  Future<Map<String, int>> digest() async => const {};
  @override
  Future<Map<String, int>> unlockHistory() async => const {};
  @override
  Future<List<String>> dumpIds() async => const [];
  @override
  Future<bool> setGrayscale(bool on) async => false;
}

class AndroidProtectionService implements ProtectionService {
  static const _c = MethodChannel('br.com.agoge/protection');

  @override
  bool get isSupported => true;

  @override
  Future<ProtectionStatus> status() async =>
      ProtectionStatus.fromMap(await _c.invokeMapMethod<dynamic, dynamic>('status') ?? const {});

  @override
  Future<String?> loadSnapshot() => _c.invokeMethod<String>('getSnapshot');

  @override
  Future<bool> saveSnapshot(String json) async =>
      await _c.invokeMethod<bool>('setSnapshot', {'json': json}) ?? false;

  @override
  Future<void> openAccessibilitySettings() => _c.invokeMethod('openAccessibilitySettings');
  @override
  Future<void> openNotificationAccessSettings() => _c.invokeMethod('openNotificationAccessSettings');
  @override
  Future<void> openAppDetails() => _c.invokeMethod('openAppDetails');
  @override
  Future<void> requestBatteryUnrestricted() => _c.invokeMethod('requestBatteryUnrestricted');
  @override
  Future<void> requestAdmin() => _c.invokeMethod('requestAdmin');

  @override
  Future<bool> startVpn() async => await _c.invokeMethod<bool>('startVpn') ?? false;
  @override
  Future<bool> stopVpn() async => await _c.invokeMethod<bool>('stopVpn') ?? false;

  FrictionStatus _fr(Map<dynamic, dynamic>? m) => FrictionStatus(
        requested: m?['requested'] as bool? ?? false,
        remaining: Duration(milliseconds: ((m?['remainingMs'] as num?)?.toInt() ?? 0).clamp(0, 1 << 40)),
        wait: Duration(milliseconds: (m?['waitMs'] as num?)?.toInt() ?? 900000),
      );

  @override
  Future<FrictionStatus> friction() async => _fr(await _c.invokeMapMethod<dynamic, dynamic>('friction'));
  @override
  Future<FrictionStatus> requestDisable() async =>
      _fr(await _c.invokeMapMethod<dynamic, dynamic>('requestDisable'));
  @override
  Future<FrictionStatus> cancelDisable() async =>
      _fr(await _c.invokeMapMethod<dynamic, dynamic>('cancelDisable'));
  @override
  Future<bool> confirmDisable(String phrase) async =>
      await _c.invokeMethod<bool>('confirmDisable', {'phrase': phrase}) ?? false;
  @override
  Future<void> enable() => _c.invokeMethod('enable');
  @override
  Future<bool> authenticate() async => await _c.invokeMethod<bool>('authenticate') ?? false;

  Future<Map<String, int>> _ints(String m) async => {
        for (final e in (await _c.invokeMapMethod<String, dynamic>(m) ?? const {}).entries)
          e.key: (e.value as num).toInt(),
      };

  @override
  Future<Map<String, int>> usageToday() => _ints('usageToday');
  @override
  Future<Map<String, int>> shortUsageToday() => _ints('shortUsageToday');
  @override
  Future<Map<String, int>> digest() => _ints('digest');
  @override
  Future<Map<String, int>> unlockHistory() => _ints('unlockHistory');
  @override
  Future<List<String>> dumpIds() async =>
      (await _c.invokeListMethod<String>('dumpIds')) ?? const [];
  @override
  Future<bool> setGrayscale(bool on) async =>
      await _c.invokeMethod<bool>('setGrayscale', {'on': on}) ?? false;
}

ProtectionService createProtectionService() =>
    Platform.isAndroid ? AndroidProtectionService() : const NoopProtectionService();
