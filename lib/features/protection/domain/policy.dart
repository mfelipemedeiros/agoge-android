import '../../launcher/domain/app_mode.dart';
import '../../../core/db/app_database.dart';
import '../../routine/domain/day_plan.dart';
import 'protection_config.dart';

/// Decisão para um app (espelha `PolicyEvaluator.kt`; mesmos casos de teste).
enum PolicyDecision { allow, pause, blockFocus, blockBudget, blockAdult, blockNoVpn, blockSchedule, blockAlways }

const hardcodedEssentials = {
  'br.com.agoge.agoge',
  'com.android.systemui',
  'com.android.settings',
  'com.android.phone',
  'com.android.dialer',
  'com.google.android.dialer',
  'com.android.emergency',
  'com.android.mms',
  'com.google.android.apps.messaging',
  'com.samsung.android.dialer',
  'com.samsung.android.messaging',
  'com.android.camera',
  'com.android.camera2',
  'com.google.android.GoogleCamera',
  'com.android.inputmethod.latin',
  'com.google.android.inputmethod.latin',
  'com.android.packageinstaller',
  'com.google.android.packageinstaller',
  // Samsung e utilidades que não podem ficar presas num bloqueio total.
  'com.sec.android.app.camera',
  'com.samsung.android.honeyboard',
  'com.sec.android.app.clockpackage',
  'com.google.android.deskclock',
  'com.android.deskclock',
  'com.samsung.android.incallui',
  'com.android.permissioncontroller',
  'com.google.android.permissioncontroller',
};

/// Bloqueio do bloco da rotina em vigor agora: nível e apps liberados
/// (liberados gerais + apps da área do bloco).
class ActiveLock {
  const ActiveLock({required this.lock, this.allow = const {}, this.title = '', this.endMinute = 0});
  final String lock; // distracoes | tudo
  final Set<String> allow;
  final String title;
  final int endMinute;
}

const _adultHints = [
  'porn', 'xxx', 'hentai', 'xvideos', 'xnxx', 'redtube', 'onlyfans', 'nsfw', 'camsoda', 'chaturbate',
];

/// Heurística por nome de pacote para apps novos suspeitos.
bool looksAdult(String pkg) {
  final p = pkg.toLowerCase();
  return _adultHints.any(p.contains);
}

PolicyDecision evaluatePolicy({
  required ProtectionConfig config,
  required bool protectionEnabled,
  required String pkg,
  required AppMode mode,
  required bool vpnActive,
  required int usedMinutes,
  int distractionMinutes = 0,
  bool granted = false,
  Set<String> extraEssentials = const {},
  ActiveLock? lock,
}) {
  if (hardcodedEssentials.contains(pkg) || extraEssentials.contains(pkg)) {
    return PolicyDecision.allow;
  }
  if (!protectionEnabled) return PolicyDecision.allow;
  final rule = config.rule(pkg);
  if (rule?.category == AppCategory.adulto || (rule == null && looksAdult(pkg))) {
    return PolicyDecision.blockAdult;
  }
  // Escolhido pelo usuário: bloqueado sempre, sem "Preciso abrir".
  if (rule?.category == AppCategory.bloqueado) return PolicyDecision.blockAlways;
  final browser = config.vpnEnabled && config.blockBrowsersWithoutVpn && !vpnActive
      ? PolicyDecision.blockNoVpn
      : PolicyDecision.allow;
  // Bloqueio total do horário: só essenciais e liberados (ADR-024).
  if (lock?.lock == 'tudo' && rule?.category != AppCategory.essencial) {
    if (lock!.allow.contains(pkg)) {
      return rule?.category == AppCategory.navegador ? browser : PolicyDecision.allow;
    }
    return granted ? PolicyDecision.allow : PolicyDecision.blockSchedule;
  }
  if (lock?.lock == 'distracoes' && rule?.category == AppCategory.distracao && !granted) {
    return PolicyDecision.blockFocus;
  }
  if (rule == null) return PolicyDecision.allow;
  switch (rule.category) {
    case AppCategory.essencial:
      return PolicyDecision.allow;
    case AppCategory.adulto:
      return PolicyDecision.blockAdult;
    case AppCategory.bloqueado:
      return PolicyDecision.blockAlways;
    case AppCategory.navegador:
      return browser;
    case AppCategory.distracao:
      if (granted) return PolicyDecision.allow;
      final budget = rule.budgetMinutes;
      if (budget != null && usedMinutes >= budget) return PolicyDecision.blockBudget;
      if (mode == AppMode.foco || mode == AppMode.dormir) return PolicyDecision.blockFocus;
      // Normal e Descanso: pausa com intenção dentro do limite diário somado (ADR-027).
      final total = config.distractionDailyMinutes;
      if (total > 0 && distractionMinutes >= total) return PolicyDecision.blockBudget;
      return PolicyDecision.pause;
  }
}

/// Minutos de hoje somados de todos os apps marcados como distração.
int distractionMinutesToday(ProtectionConfig config, Map<String, int> usage) {
  var sum = 0;
  for (final r in config.rules) {
    if (r.category == AppCategory.distracao) sum += usage[r.pkg] ?? 0;
  }
  return sum;
}

/// Minutos que ainda restam hoje no limite das distrações (`null` = sem limite).
int? distractionMinutesLeft(ProtectionConfig config, Map<String, int> usage) {
  final total = config.distractionDailyMinutes;
  if (total <= 0) return null;
  final left = total - distractionMinutesToday(config, usage);
  return left < 0 ? 0 : left;
}

/// Vídeo curto bloqueado agora? (BLOCK sempre; FOCUS em Foco/Dormir; LIMIT no limite).
bool shortFormBlocked({
  required ShortFormSetting setting,
  required AppMode mode,
  required int usedMinutes,
}) =>
    switch (setting.mode) {
      ShortFormMode.off => false,
      ShortFormMode.block => true,
      ShortFormMode.focus => mode == AppMode.foco || mode == AppMode.dormir,
      ShortFormMode.limit => mode == AppMode.foco ||
          mode == AppMode.dormir ||
          usedMinutes >= setting.limitMinutes,
    };

/// Bloqueio em vigor agora: o mais forte entre os blocos ativos da rotina
/// (tudo > distrações), com os liberados somados; `null` se nenhum bloqueia.
ActiveLock? activeLockFor({
  required List<DayBlock> blocks,
  required DateTime now,
  required ProtectionConfig config,
  Map<String, String> areaKeyById = const {},
  Map<String, List<String>> areaApps = const {},
}) =>
    strongestLock(liveBlocks(blocks, now),
        (b) => {...config.lockAllow, ...?areaApps[areaKeyById[b.areaId]]});

ActiveLock? strongestLock(List<DayBlock> live, Set<String> Function(DayBlock) allowOf) {
  int rank(DayBlock b) => BlockLock.parse(b.lock).index; // nenhum < distracoes < tudo
  final best = live.fold<int>(0, (m, b) => rank(b) > m ? rank(b) : m);
  if (best == 0) return null;
  final top = live.where((b) => rank(b) == best).toList();
  return ActiveLock(
    lock: BlockLock.values[best].wire!,
    allow: {for (final b in top) ...allowOf(b)},
    title: top.first.title,
    endMinute: top.first.endMinute,
  );
}
