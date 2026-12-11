import '../../../data/launcher/launcher_service.dart';
import '../../protection/domain/policy.dart' show hardcodedEssentials, looksAdult;
import '../../protection/domain/protection_config.dart';

/// Pastas da gaveta: todo app cai em exatamente uma.
enum AppFolder {
  essenciais('Essenciais'),
  treino('Treino'),
  trabalho('Trabalho'),
  estudos('Estudos'),
  igreja('Igreja'),
  hobby('Hobby'),
  produtividade('Produtividade'),
  social('Social e notícias'),
  midia('Mídia'),
  compras('Compras'),
  financas('Bancos e finanças'),
  distracoes('Distrações'),
  navegadores('Navegadores'),
  mapas('Mapas e viagens'),
  jogos('Jogos'),
  bloqueados('Bloqueados'),
  outros('Outros');

  const AppFolder(this.label);
  final String label;

  static AppFolder? parse(String? s) {
    for (final f in values) {
      if (f.name == s) return f;
    }
    return null;
  }
}

/// Lojas e delivery conhecidos (o Android não tem categoria de compras).
const shoppingApps = {
  'com.mercadolibre', 'com.amazon.mShop.android.shopping', 'com.shopee.br',
  'com.alibaba.aliexpresshd', 'com.luizalabs.mlapp', 'com.b2w.americanas', 'com.zzkko',
  'com.einnovation.temu', 'com.novapontocom.casasbahia', 'com.netshoes.app', 'com.kabum.app',
  'br.com.brainweb.ifood', 'com.grability.rappi', 'com.olx.br', 'com.shein.android',
};

/// Bancos e carteiras conhecidos.
const financeApps = {
  'com.nu.production', 'com.itau', 'com.bradesco', 'br.com.intermedium', 'br.com.gabba.Caixa',
  'br.com.bb.android', 'com.santander.app', 'com.picpay', 'com.mercadopago.wallet',
  'com.c6bank.app', 'br.com.original.bank', 'com.btg.pactual.banking', 'br.com.xp.carteira',
  'com.neon', 'br.com.uol.ps.myaccount', 'com.google.android.apps.walletnfcrel',
};

/// Categorias de `ApplicationInfo.category` do Android.
const _gameCat = 0, _audioCat = 1, _videoCat = 2, _imageCat = 3, _socialCat = 4;
const _newsCat = 5, _mapsCat = 6, _productivityCat = 7;

const _areaFolder = {
  'treino': AppFolder.treino,
  'trabalho': AppFolder.trabalho,
  'estudos': AppFolder.estudos,
  'igreja': AppFolder.igreja,
  'hobby': AppFolder.hobby,
};

/// Decide a pasta de [app]. Precedência: escolha manual, regra de proteção,
/// favorito de área, pacotes conhecidos, categoria do Android, "Outros".
AppFolder folderFor(
  InstalledApp app, {
  ProtectionConfig config = const ProtectionConfig(),
  Map<String, List<String>> areaApps = const {},
  Map<String, AppFolder> overrides = const {},
}) {
  final pkg = app.package;
  final manual = overrides[pkg];
  if (manual != null) return manual;

  final rule = config.rule(pkg);
  if (rule != null) {
    switch (rule.category) {
      case AppCategory.adulto:
      case AppCategory.bloqueado:
        return AppFolder.bloqueados;
      case AppCategory.essencial:
        return AppFolder.essenciais;
      case AppCategory.navegador:
        return AppFolder.navegadores;
      case AppCategory.distracao:
        return AppFolder.distracoes;
    }
  }
  if (looksAdult(pkg)) return AppFolder.bloqueados;
  if (hardcodedEssentials.contains(pkg)) return AppFolder.essenciais;

  for (final e in areaApps.entries) {
    final f = _areaFolder[e.key];
    if (f != null && e.value.contains(pkg)) return f;
  }
  if (browserPresets.containsKey(pkg)) return AppFolder.navegadores;
  if (distractionPresets.containsKey(pkg)) return AppFolder.distracoes;
  if (shoppingApps.contains(pkg)) return AppFolder.compras;
  if (financeApps.contains(pkg)) return AppFolder.financas;

  return switch (app.androidCategory) {
    _gameCat => AppFolder.jogos,
    _audioCat || _videoCat || _imageCat => AppFolder.midia,
    _socialCat || _newsCat => AppFolder.social,
    _mapsCat => AppFolder.mapas,
    _productivityCat => AppFolder.produtividade,
    _ => AppFolder.outros,
  };
}

/// Agrupa [apps] por pasta (ordem do enum; pastas vazias omitidas).
Map<AppFolder, List<InstalledApp>> groupByFolder(
  List<InstalledApp> apps, {
  ProtectionConfig config = const ProtectionConfig(),
  Map<String, List<String>> areaApps = const {},
  Map<String, AppFolder> overrides = const {},
}) {
  final m = <AppFolder, List<InstalledApp>>{};
  for (final a in apps) {
    m.putIfAbsent(folderFor(a, config: config, areaApps: areaApps, overrides: overrides), () => []).add(a);
  }
  return {for (final f in AppFolder.values) if (m.containsKey(f)) f: m[f]!};
}
