import 'dart:convert';

import '../../../core/db/app_database.dart';
import '../../launcher/domain/app_folders.dart' show financeApps;
import '../../routine/domain/day_plan.dart';

/// Categoria de um app na proteção (ADR-015).
enum AppCategory {
  bloqueado('Sempre bloqueado'),
  distracao('Distração'),
  navegador('Navegador'),
  adulto('Adulto'),
  essencial('Essencial');

  const AppCategory(this.label);
  final String label;

  static AppCategory? parse(String? s) {
    for (final c in values) {
      if (c.name == s) return c;
    }
    return null;
  }
}

/// Modo do bloqueio de vídeo curto (Shorts/Reels) por app.
enum ShortFormMode {
  off('Desligado'),
  block('Bloquear'),
  limit('Limitar'),
  focus('Só em Foco');

  const ShortFormMode(this.label);
  final String label;

  String get wire => switch (this) {
        ShortFormMode.off => 'off',
        ShortFormMode.block => 'block',
        ShortFormMode.limit => 'limit',
        ShortFormMode.focus => 'focus',
      };

  static ShortFormMode parse(String? s) =>
      values.firstWhere((m) => m.wire == s, orElse: () => ShortFormMode.off);
}

class AppRule {
  const AppRule({
    required this.pkg,
    required this.label,
    required this.category,
    this.budgetMinutes,
  });
  final String pkg;
  final String label;
  final AppCategory category;
  final int? budgetMinutes;

  AppRule copyWith({AppCategory? category, int? budgetMinutes, bool clearBudget = false}) =>
      AppRule(
        pkg: pkg,
        label: label,
        category: category ?? this.category,
        budgetMinutes: clearBudget ? null : (budgetMinutes ?? this.budgetMinutes),
      );
}

class ShortFormSetting {
  const ShortFormSetting({required this.pkg, this.mode = ShortFormMode.off, this.limitMinutes = 15});
  final String pkg;
  final ShortFormMode mode;
  final int limitMinutes;
}

/// Detector de vídeo curto (ids de view e textos de nó).
class ShortFormDetectorDef {
  const ShortFormDetectorDef({
    required this.pkg,
    required this.label,
    required this.viewIds,
    this.texts = const [],
  });
  final String pkg;
  final String label;
  final List<String> viewIds;
  final List<String> texts;

  factory ShortFormDetectorDef.fromJson(Map<String, dynamic> j) => ShortFormDetectorDef(
        pkg: j['pkg'] as String,
        label: j['label'] as String? ?? j['pkg'] as String,
        viewIds: (j['viewIds'] as List).cast<String>(),
        texts: (j['texts'] as List? ?? const []).cast<String>(),
      );
}

/// Limite diário padrão das distrações somadas (ADR-027).
const kDefaultDistractionMinutes = 20;

/// O que o usuário configurou. Fonte da verdade: o snapshot nativo (ADR-015/018).
class ProtectionConfig {
  const ProtectionConfig({
    this.rules = const [],
    this.shortForm = const [],
    this.unlocksPerDay = 3,
    this.vpnEnabled = false,
    this.blockBrowsersWithoutVpn = true,
    this.domains = const [],
    this.lockAllow = const [],
    this.distractionDailyMinutes = kDefaultDistractionMinutes,
    this.nightEnabled = false,
    this.nightStart = kNightStart,
    this.nightEnd = kNightEnd,
  });
  final List<AppRule> rules;

  /// Noite protegida (ADR-031): janela de risco com bloqueio total (só
  /// essenciais e liberados). Opt-in; minutos do dia.
  final bool nightEnabled;
  final int nightStart;
  final int nightEnd;

  /// Limite diário somado de todos os apps de distração (0 = sem limite global).
  final int distractionDailyMinutes;
  final List<ShortFormSetting> shortForm;
  final int unlocksPerDay;
  final bool vpnEnabled;
  final bool blockBrowsersWithoutVpn;
  final List<String> domains;

  /// Apps liberados nos horários de bloqueio total (além dos essenciais e dos
  /// apps da área do bloco).
  final List<String> lockAllow;

  AppRule? rule(String pkg) {
    for (final r in rules) {
      if (r.pkg == pkg) return r;
    }
    return null;
  }

  ShortFormSetting shortFormFor(String pkg) => shortForm.firstWhere((s) => s.pkg == pkg,
      orElse: () => ShortFormSetting(pkg: pkg));

  ProtectionConfig copyWith({
    List<AppRule>? rules,
    List<ShortFormSetting>? shortForm,
    int? unlocksPerDay,
    bool? vpnEnabled,
    bool? blockBrowsersWithoutVpn,
    List<String>? domains,
    List<String>? lockAllow,
    int? distractionDailyMinutes,
    bool? nightEnabled,
    int? nightStart,
    int? nightEnd,
  }) =>
      ProtectionConfig(
        rules: rules ?? this.rules,
        shortForm: shortForm ?? this.shortForm,
        unlocksPerDay: unlocksPerDay ?? this.unlocksPerDay,
        vpnEnabled: vpnEnabled ?? this.vpnEnabled,
        blockBrowsersWithoutVpn: blockBrowsersWithoutVpn ?? this.blockBrowsersWithoutVpn,
        domains: domains ?? this.domains,
        lockAllow: lockAllow ?? this.lockAllow,
        distractionDailyMinutes: distractionDailyMinutes ?? this.distractionDailyMinutes,
        nightEnabled: nightEnabled ?? this.nightEnabled,
        nightStart: nightStart ?? this.nightStart,
        nightEnd: nightEnd ?? this.nightEnd,
      );

  /// Lê a configuração de um snapshot (ignora a parte derivada: agenda e detectores).
  factory ProtectionConfig.fromSnapshotJson(String? json) {
    if (json == null || json.isEmpty) return const ProtectionConfig();
    try {
      final o = jsonDecode(json) as Map<String, dynamic>;
      final vpn = (o['vpn'] as Map?)?.cast<String, dynamic>() ?? const {};
      return ProtectionConfig(
        rules: [
          for (final r in (o['rules'] as List? ?? const []).cast<Map<String, dynamic>>())
            if (AppCategory.parse(r['category'] as String?) != null)
              AppRule(
                pkg: r['pkg'] as String,
                label: r['label'] as String? ?? r['pkg'] as String,
                category: AppCategory.parse(r['category'] as String?)!,
                budgetMinutes: r['budget'] as int?,
              ),
        ],
        shortForm: [
          for (final s in (o['shortForm'] as List? ?? const []).cast<Map<String, dynamic>>())
            ShortFormSetting(
              pkg: s['pkg'] as String,
              mode: ShortFormMode.parse(s['mode'] as String?),
              limitMinutes: s['limit'] as int? ?? 15,
            ),
        ],
        unlocksPerDay: o['unlocksPerDay'] as int? ?? 3,
        vpnEnabled: vpn['enabled'] as bool? ?? false,
        blockBrowsersWithoutVpn: vpn['blockBrowsersWithoutVpn'] as bool? ?? true,
        domains: (vpn['domains'] as List? ?? const []).cast<String>(),
        lockAllow: (o['lockAllow'] as List? ?? const []).cast<String>(),
        distractionDailyMinutes: o['distractionBudget'] as int? ?? kDefaultDistractionMinutes,
        nightEnabled: (o['night'] as Map?)?['enabled'] as bool? ?? false,
        nightStart: (o['night'] as Map?)?['start'] as int? ?? kNightStart,
        nightEnd: (o['night'] as Map?)?['end'] as int? ?? kNightEnd,
      );
    } catch (_) {
      return const ProtectionConfig();
    }
  }
}

const kNightStart = 23 * 60;
const kNightEnd = 6 * 60;
const kNightTitle = 'Noite protegida';

/// Bloco sintético da noite protegida (todo dia, tipo dormir, bloqueio total).
/// Vai no snapshot como um horário comum: o nativo não precisa de lógica nova.
DayBlock? nightBlock(ProtectionConfig c) => !c.nightEnabled
    ? null
    : DayBlock(
        id: 'noite-protegida',
        updatedAt: DateTime.utc(2000),
        areaId: '',
        title: kNightTitle,
        startMinute: c.nightStart,
        endMinute: c.nightEnd,
        kind: 'dormir',
        lock: 'tudo',
      );

/// Os horários da rotina mais a noite protegida (se ligada).
List<DayBlock> withNight(List<DayBlock> blocks, ProtectionConfig c) {
  final n = nightBlock(c);
  return n == null ? blocks : [...blocks, n];
}

/// Mudança na noite que afrouxa a proteção (pede autenticação).
bool nightLoosens(ProtectionConfig from, {required bool enabled, required int start, required int end}) {
  if (!from.nightEnabled) return false;
  if (!enabled) return true;
  // Duração da janela (atravessa a meia-noite) e se a nova contém a antiga.
  int len(int s, int e) => (e - s + 1440) % 1440;
  bool covers(int s, int e, int m) => len(s, m) < len(s, e) || m == s;
  final oldLen = len(from.nightStart, from.nightEnd);
  return len(start, end) < oldLen ||
      !covers(start, end, from.nightStart) ||
      !covers(start, end, (from.nightEnd - 1 + 1440) % 1440);
}

/// Compila o snapshot enviado ao lado nativo: configuração + agenda (blocos da
/// rotina) + modo manual + detectores de vídeo curto. `version` 1.
String compileSnapshot({
  required ProtectionConfig config,
  required List<DayBlock> blocks,
  required String manualMode,
  required List<ShortFormDetectorDef> detectors,
  Map<String, String> areaKeyById = const {},
  Map<String, List<String>> areaApps = const {},
}) {
  return jsonEncode({
    'version': 1,
    'manualMode': manualMode,
    'night': {'enabled': config.nightEnabled, 'start': config.nightStart, 'end': config.nightEnd},
    'schedule': [
      for (final b in withNight(blocks, config).where((b) => b.deletedAt == null))
        {
          'weekday': b.weekday,
          'days': blockDays(b)?.toList(),
          'start': b.startMinute,
          'end': b.endMinute,
          'kind': b.kind,
          'title': b.title,
          if (BlockLock.parse(b.lock).wire != null) 'lock': BlockLock.parse(b.lock).wire,
          if (BlockLock.parse(b.lock) != BlockLock.nenhum)
            'allow': {...config.lockAllow, ...?areaApps[areaKeyById[b.areaId]]}.toList(),
        },
    ],
    'lockAllow': config.lockAllow,
    'rules': [
      for (final r in config.rules)
        {'pkg': r.pkg, 'label': r.label, 'category': r.category.name, 'budget': r.budgetMinutes},
    ],
    'shortForm': [
      for (final s in config.shortForm.where((s) => s.mode != ShortFormMode.off))
        {'pkg': s.pkg, 'mode': s.mode.wire, 'limit': s.limitMinutes},
    ],
    'detectors': [
      for (final d in detectors) {'pkg': d.pkg, 'viewIds': d.viewIds, 'texts': d.texts},
    ],
    'unlocksPerDay': config.unlocksPerDay,
    'distractionBudget': config.distractionDailyMinutes,
    'vpn': {
      'enabled': config.vpnEnabled,
      'blockBrowsersWithoutVpn': config.blockBrowsersWithoutVpn,
      'domains': config.domains,
      // Sites das distrações marcadas: o filtro só os barra quando as
      // distrações estão bloqueadas (Foco, horário ou limite; ADR-030).
      'distractionDomains': distractionDomainsFor(config.rules),
      // Bancos ficam fora da VPN: vários recusam abrir com VPN ligada, e a
      // lista é fixa (nenhum navegador entra), então não vira brecha (ADR-033).
      'bypassApps': financeApps.toList(),
    },
  });
}

/// Navegadores menos conhecidos (somados a [browserPresets] para apps novos).
const extraBrowsers = {
  'org.mozilla.focus', 'org.mozilla.fenix', 'com.kiwibrowser.browser', 'com.vivaldi.browser',
  'com.UCMobile.intl', 'com.uc.browser.en', 'com.mi.globalbrowser', 'org.torproject.torbrowser',
  'com.opera.mini.native', 'com.opera.gx', 'com.yandex.browser', 'mark.via.gp', 'org.chromium.chrome',
  'com.chrome.beta', 'com.chrome.dev', 'com.ecosia.android', 'org.bromite.bromite', 'com.cloudmosa.puffinFree',
};

/// Categoria automática para um app recém-instalado (ADR-030): navegador novo
/// precisa do filtro; distração conhecida volta a ser distração. Outros apps
/// sociais/de vídeo NÃO ganham regra sozinhos (podem ser WhatsApp, Meet…):
/// só pedem revisão ([needsReview]).
AppCategory? autoCategoryForNewApp(String pkg) {
  if (browserPresets.containsKey(pkg) || extraBrowsers.contains(pkg)) return AppCategory.navegador;
  if (distractionPresets.containsKey(pkg)) return AppCategory.distracao;
  return null;
}

/// App novo de rede social ou vídeo (`ApplicationInfo.CATEGORY_*`: 2 = vídeo,
/// 4 = social): o usuário decide a regra.
bool needsReview(int androidCategory) => androidCategory == 2 || androidCategory == 4;

/// Sites de cada app de distração conhecido (o navegador não vira brecha).
const distractionSites = <String, List<String>>{
  'com.instagram.android': ['instagram.com'],
  'com.zhiliaoapp.musically': ['tiktok.com'],
  'com.ss.android.ugc.trill': ['tiktok.com'],
  'com.facebook.katana': ['facebook.com'],
  'com.twitter.android': ['twitter.com', 'x.com'],
  'com.kwai.video': ['kwai.com'],
  'com.reddit.frontpage': ['reddit.com'],
  'com.google.android.youtube': ['youtube.com', 'youtu.be'],
  'com.netflix.mediaclient': ['netflix.com'],
  'com.pinterest': ['pinterest.com'],
  'tv.twitch.android.app': ['twitch.tv'],
};

List<String> distractionDomainsFor(List<AppRule> rules) => {
      for (final r in rules.where((r) => r.category == AppCategory.distracao))
        ...?distractionSites[r.pkg],
    }.toList()
      ..sort();

/// Sugestões prontas de apps (pacotes conhecidos).
const distractionPresets = <String, String>{
  'com.instagram.android': 'Instagram',
  'com.zhiliaoapp.musically': 'TikTok',
  'com.ss.android.ugc.trill': 'TikTok',
  'com.facebook.katana': 'Facebook',
  'com.twitter.android': 'X (Twitter)',
  'com.snapchat.android': 'Snapchat',
  'com.kwai.video': 'Kwai',
  'com.reddit.frontpage': 'Reddit',
  'com.google.android.youtube': 'YouTube',
  'com.netflix.mediaclient': 'Netflix',
  'com.pinterest': 'Pinterest',
  'tv.twitch.android.app': 'Twitch',
};

const browserPresets = <String, String>{
  'com.android.chrome': 'Chrome',
  'org.mozilla.firefox': 'Firefox',
  'com.sec.android.app.sbrowser': 'Samsung Internet',
  'com.microsoft.emmx': 'Edge',
  'com.opera.browser': 'Opera',
  'com.brave.browser': 'Brave',
  'com.duckduckgo.mobile.android': 'DuckDuckGo',
};
