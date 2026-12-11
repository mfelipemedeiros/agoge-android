import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/launcher/domain/app_mode.dart';
import '../../features/protection/domain/policy.dart';
import '../../features/protection/domain/protection_config.dart';
import '../launcher/launcher_service.dart';
import '../launcher/launcher_state.dart';
import '../providers.dart';
import 'protection_service.dart';

final protectionServiceProvider =
    Provider<ProtectionService>((ref) => createProtectionService());

/// Detectores de Shorts/Reels vindos do asset (substituível em testes).
final shortFormDetectorsProvider = FutureProvider<List<ShortFormDetectorDef>>((ref) async {
  // Sem o cache do rootBundle: o provider já guarda o resultado (e, nos testes,
  // um Future de outro teste nunca completaria).
  final raw = await rootBundle.loadString('assets/blocking/short_form_rules.json', cache: false);
  final list = (jsonDecode(raw) as Map<String, dynamic>)['detectors'] as List;
  return [for (final d in list) ShortFormDetectorDef.fromJson(d as Map<String, dynamic>)];
});

/// Status dos serviços (recarregue com `ref.invalidate`).
final protectionStatusProvider = FutureProvider.autoDispose<ProtectionStatus>(
    (ref) => ref.watch(protectionServiceProvider).status());

final frictionProvider = FutureProvider.autoDispose<FrictionStatus>(
    (ref) => ref.watch(protectionServiceProvider).friction());

/// Configuração de proteção; cada alteração recompila e grava o snapshot nativo.
class ProtectionNotifier extends AsyncNotifier<ProtectionConfig> {
  @override
  Future<ProtectionConfig> build() async {
    final json = await ref.read(protectionServiceProvider).loadSnapshot();
    return ProtectionConfig.fromSnapshotJson(json);
  }

  ProtectionConfig get _cur => state.value ?? const ProtectionConfig();

  /// Recompila (config + agenda + modo manual + detectores) e envia ao nativo.
  Future<void> push([ProtectionConfig? config]) async {
    final cfg = config ?? _cur;
    final blocks = ref.read(dayBlocksProvider).value ?? const [];
    final manual = ref.read(launcherStateProvider).value?.manualMode ?? AppMode.normal;
    final detectors = await ref.read(shortFormDetectorsProvider.future);
    final areas = ref.read(areasProvider).value ?? const [];
    final areaApps = ref.read(launcherStateProvider).value?.areaApps ?? const {};
    await ref.read(protectionServiceProvider).saveSnapshot(compileSnapshot(
          config: cfg,
          blocks: blocks,
          manualMode: manual.name,
          detectors: detectors,
          areaKeyById: {for (final a in areas) a.id: a.key},
          areaApps: areaApps,
        ));
  }

  Future<void> _set(ProtectionConfig c) async {
    state = AsyncData(c);
    await push(c);
  }

  Future<void> setRule(String pkg, String label, AppCategory? category, {int? budget}) {
    final rules = [..._cur.rules.where((r) => r.pkg != pkg)];
    if (category != null) {
      rules.add(AppRule(
          pkg: pkg, label: label, category: category, budgetMinutes: budget));
    }
    return _set(_cur.copyWith(rules: rules));
  }

  Future<void> setBudget(String pkg, int? minutes) {
    final r = _cur.rule(pkg);
    if (r == null) return Future.value();
    return _set(_cur.copyWith(rules: [
      for (final x in _cur.rules)
        if (x.pkg == pkg) x.copyWith(budgetMinutes: minutes, clearBudget: minutes == null) else x,
    ]));
  }

  Future<void> setShortForm(String pkg, ShortFormMode mode, {int? limit}) {
    final old = _cur.shortFormFor(pkg);
    final list = [
      ..._cur.shortForm.where((s) => s.pkg != pkg),
      ShortFormSetting(pkg: pkg, mode: mode, limitMinutes: limit ?? old.limitMinutes),
    ];
    return _set(_cur.copyWith(shortForm: list));
  }

  Future<void> setVpn({bool? enabled, bool? blockBrowsers}) => _set(
      _cur.copyWith(vpnEnabled: enabled, blockBrowsersWithoutVpn: blockBrowsers));

  Future<void> setDomains(List<String> domains) => _set(_cur.copyWith(domains: domains));

  Future<void> setUnlocksPerDay(int n) => _set(_cur.copyWith(unlocksPerDay: n));

  /// Limite diário somado das distrações (0 = sem limite).
  Future<void> setDistractionLimit(int minutes) =>
      _set(_cur.copyWith(distractionDailyMinutes: minutes));

  Future<void> setNight({required bool enabled, int? start, int? end}) =>
      _set(_cur.copyWith(nightEnabled: enabled, nightStart: start, nightEnd: end));

  /// Marca como distração/navegador os apps conhecidos ainda sem regra. Devolve
  /// quantos foram marcados.
  Future<int> applyPresets(List<InstalledApp> apps) async {
    final rules = [..._cur.rules];
    final has = {for (final r in rules) r.pkg};
    var n = 0;
    for (final a in apps) {
      if (has.contains(a.package)) continue;
      final cat = distractionPresets.containsKey(a.package)
          ? AppCategory.distracao
          : browserPresets.containsKey(a.package)
              ? AppCategory.navegador
              : null;
      if (cat == null) continue;
      rules.add(AppRule(pkg: a.package, label: a.label, category: cat));
      n++;
    }
    if (n > 0) await _set(_cur.copyWith(rules: rules));
    return n;
  }

  /// Marca sozinho os apps recém-instalados que abrem brecha (ADR-030): só
  /// navegadores e distrações conhecidas. Não mexe em apps que já têm regra.
  /// Devolve os nomes marcados e os que pedem revisão (sociais/vídeo).
  Future<({List<String> marked, List<String> review})> markNewApps(List<InstalledApp> fresh) async {
    final rules = [..._cur.rules];
    final has = {for (final r in rules) r.pkg};
    final marked = <String>[], review = <String>[];
    for (final a in fresh) {
      if (has.contains(a.package)) continue;
      final cat = autoCategoryForNewApp(a.package);
      if (cat != null) {
        rules.add(AppRule(pkg: a.package, label: a.label, category: cat));
        marked.add(a.label);
      } else if (needsReview(a.androidCategory)) {
        review.add(a.label);
      }
    }
    if (marked.isNotEmpty) await _set(_cur.copyWith(rules: rules));
    return (marked: marked, review: review);
  }

  /// Libera ou tira um app da lista dos horários de bloqueio total.
  Future<void> setLockAllowed(String pkg, bool allowed) {
    final list = [..._cur.lockAllow.where((p) => p != pkg), if (allowed) pkg];
    return _set(_cur.copyWith(lockAllow: list));
  }
}

final protectionConfigProvider =
    AsyncNotifierProvider<ProtectionNotifier, ProtectionConfig>(ProtectionNotifier.new);

/// Mantém a agenda/modo do snapshot nativo em dia quando os blocos ou o modo
/// manual mudam. Leia-o uma vez na raiz do app.
final protectionSyncProvider = Provider<void>((ref) {
  if (!ref.watch(protectionServiceProvider).isSupported) return;
  // Ao abrir, regrava o snapshot uma vez: campos novos de uma atualização
  // (ex.: bancos fora da VPN, ADR-033) passam a valer sem mexer em nada.
  ref.listen(protectionConfigProvider, (prev, next) {
    if (prev?.hasValue != true && next.hasValue) _resync(ref);
  });
  ref.listen(dayBlocksProvider, (_, _) => _resync(ref));
  ref.listen(launcherStateProvider.select((s) => s.value?.manualMode), (_, _) => _resync(ref));
  // Apps da área entram como liberados nos bloqueios dos blocos daquela área.
  ref.listen(launcherStateProvider.select((s) => s.value?.areaApps), (_, _) => _resync(ref));
});

const _kPresetsApplied = 'protection_presets_applied';

/// Na primeira vez em que a lista de apps e a configuração estão prontas, marca
/// as distrações e navegadores conhecidos (Instagram, YouTube, TikTok, Chrome...).
/// Assim a proteção já funciona sem configuração manual; tudo fica revisável.
final protectionPresetsBootstrapProvider = Provider<void>((ref) {
  if (!ref.watch(protectionServiceProvider).isSupported) return;
  Future<void> tryApply() async {
    final apps = ref.read(installedAppsProvider).value;
    if (apps == null || apps.isEmpty || !ref.read(protectionConfigProvider).hasValue) return;
    final settings = ref.read(settingsRepositoryProvider);
    final cfg = ref.read(protectionConfigProvider.notifier);
    if (await settings.get(_kPresetsApplied) == '1') return;
    await settings.set(_kPresetsApplied, '1');
    await cfg.applyPresets(apps);
  }

  // Apps novos: compara com a lista conhecida (a 1ª leitura só registra).
  Future<void> checkNew() async {
    final apps = ref.read(installedAppsProvider).value;
    if (apps == null || apps.isEmpty || !ref.read(protectionConfigProvider).hasValue) return;
    // Lê tudo antes dos `await`: o ref pode ser descartado no meio.
    final settings = ref.read(settingsRepositoryProvider);
    final cfg = ref.read(protectionConfigProvider.notifier);
    final marker = ref.read(newlyMarkedAppsProvider.notifier);
    final raw = await settings.get(_kKnownPkgs);
    final now = {for (final a in apps) a.package};
    if (raw != null) {
      final known = {...(jsonDecode(raw) as List).cast<String>()};
      final fresh = [for (final a in apps) if (!known.contains(a.package)) a];
      if (fresh.isNotEmpty) {
        final r = await cfg.markNewApps(fresh);
        if (r.marked.isNotEmpty || r.review.isNotEmpty) marker.set([...r.marked, ...r.review]);
      }
    }
    await settings.set(_kKnownPkgs, jsonEncode(now.toList()..sort()));
  }

  Future<void>? running;
  Future<void> run() async {
    while (running != null) {
      await running;
    }
    final f = () async {
      await tryApply();
      await checkNew();
    }();
    running = f;
    try {
      await f;
    } finally {
      running = null;
    }
  }

  ref.listen(installedAppsProvider, (_, _) => run(), fireImmediately: true);
  // A configuração pode chegar depois da lista de apps: aí a linha de base é gravada.
  ref.listen(protectionConfigProvider, (prev, next) {
    if (prev?.hasValue != true && next.hasValue) run();
  });
});

const _kKnownPkgs = 'protection_known_pkgs';

/// Apps novos marcados sozinhos ou que pedem revisão (para um aviso calmo).
class NewlyMarkedApps extends Notifier<List<String>> {
  @override
  List<String> build() => const [];
  void set(List<String> v) => state = v;
}

final newlyMarkedAppsProvider = NotifierProvider<NewlyMarkedApps, List<String>>(NewlyMarkedApps.new);

Future<void> _resync(Ref ref) async {
  if (!ref.read(protectionConfigProvider.exists)) return;
  await ref.read(protectionConfigProvider.notifier).push();
}

const _kGrayscale = 'grayscale_focus';

/// Escala de cinza nos modos Foco e Dormir (opcional; exige permissão via adb).
class GrayscaleNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async => await ref.read(settingsRepositoryProvider).get(_kGrayscale) == 'true';

  /// `false` se o Android negou (falta conceder WRITE_SECURE_SETTINGS).
  Future<bool> set(bool on) async {
    final svc = ref.read(protectionServiceProvider);
    if (on && !await svc.setGrayscale(_shouldBeGray(ref))) {
      return false;
    }
    if (!on) await svc.setGrayscale(false);
    await ref.read(settingsRepositoryProvider).set(_kGrayscale, '$on');
    state = AsyncData(on);
    return true;
  }
}

bool _shouldBeGray(Ref ref) {
  final m = ref.read(effectiveModeProvider);
  return m == AppMode.foco || m == AppMode.dormir;
}

final grayscaleProvider = AsyncNotifierProvider<GrayscaleNotifier, bool>(GrayscaleNotifier.new);

/// Aplica a escala de cinza quando o modo efetivo muda (se a opção estiver ligada).
final grayscaleSyncProvider = Provider<void>((ref) {
  if (!ref.watch(protectionServiceProvider).isSupported) return;
  ref.listen(effectiveModeProvider, (_, mode) {
    if (ref.read(grayscaleProvider).value != true) return;
    ref.read(protectionServiceProvider).setGrayscale(mode == AppMode.foco || mode == AppMode.dormir);
  });
});

/// Minutos de uso de hoje por app (da contagem do serviço de acessibilidade).
final usageTodayProvider = FutureProvider.autoDispose<Map<String, int>>(
    (ref) => ref.watch(protectionServiceProvider).usageToday());

/// Decisão da política para um app agora (usada pela gaveta para esmaecer/trancar).
final appDecisionProvider = Provider<PolicyDecision Function(String)>((ref) {
  final config = ref.watch(protectionConfigProvider).value ?? const ProtectionConfig();
  final status = ref.watch(protectionStatusProvider).value ?? const ProtectionStatus();
  final mode = ref.watch(effectiveModeProvider);
  final usage = ref.watch(usageTodayProvider).value ?? const {};
  final lock = activeLockFor(
    blocks: withNight(ref.watch(dayBlocksProvider).value ?? const [], config),
    now: ref.watch(minuteTickProvider).value ?? ref.read(clockProvider)(),
    config: config,
    areaKeyById: {for (final a in ref.watch(areasProvider).value ?? const []) a.id: a.key},
    areaApps: ref.watch(launcherStateProvider).value?.areaApps ?? const {},
  );
  return (pkg) => evaluatePolicy(
        config: config,
        protectionEnabled: status.protectionEnabled,
        pkg: pkg,
        mode: mode,
        vpnActive: status.vpnActive,
        usedMinutes: usage[pkg] ?? 0,
        distractionMinutes: distractionMinutesToday(config, usage),
        lock: lock,
      );
});

/// Texto curto do motivo de um bloqueio.
String? blockReason(PolicyDecision d) => switch (d) {
      PolicyDecision.blockFocus => 'Bloqueado durante o Foco',
      PolicyDecision.blockBudget => 'Limite diário atingido',
      PolicyDecision.blockAdult => 'Bloqueado pela proteção',
      PolicyDecision.blockAlways => 'App bloqueado por você',
      PolicyDecision.blockNoVpn => 'Ative o filtro de sites para abrir navegadores',
      PolicyDecision.blockSchedule => 'Bloqueado neste horário',
      _ => null,
    };
