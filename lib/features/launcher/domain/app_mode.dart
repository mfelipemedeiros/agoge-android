import '../../../data/launcher/launcher_service.dart';

/// Modo do launcher: define quais apps aparecem e as regras de bloqueio (Fase 3).
enum AppMode {
  normal('Normal'),
  foco('Foco'),
  descanso('Descanso'),
  dormir('Dormir');

  const AppMode(this.label);
  final String label;

  static AppMode parse(String? s) =>
      AppMode.values.firstWhere((m) => m.name == s, orElse: () => AppMode.normal);
}

/// Modo efetivo: o bloco atual da rotina pode forçar Foco/Dormir; fora de bloco
/// vale o modo escolhido manualmente.
AppMode effectiveMode({required AppMode manual, String? currentBlockKind}) =>
    switch (currentBlockKind) {
      'dormir' => AppMode.dormir,
      'foco' || 'treino' || 'oracao' => AppMode.foco,
      'descanso' => AppMode.descanso,
      _ => manual,
    };

/// Texto sem acento e minúsculo para buscar apps.
String foldText(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = from.indexOf(c);
    b.write(i < 0 ? c : to[i]);
  }
  return b.toString();
}

/// Filtra [apps] por [query] (sem acento; prefixo do nome primeiro, depois contém).
List<InstalledApp> searchApps(List<InstalledApp> apps, String query) {
  final q = foldText(query.trim());
  if (q.isEmpty) return apps;
  final starts = <InstalledApp>[];
  final contains = <InstalledApp>[];
  for (final a in apps) {
    final l = foldText(a.label);
    if (l.startsWith(q)) {
      starts.add(a);
    } else if (l.contains(q)) {
      contains.add(a);
    }
  }
  return [...starts, ...contains];
}
