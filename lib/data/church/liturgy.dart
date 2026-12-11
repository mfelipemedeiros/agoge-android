import 'dart:convert';

/// Uma leitura (título, referência e texto).
class Reading {
  const Reading({required this.kind, required this.reference, required this.title, required this.text});
  final String kind; // primeiraLeitura | salmo | segundaLeitura | evangelho | outro
  final String reference;
  final String title;
  final String text;

  String get kindLabel => switch (kind) {
        'primeiraLeitura' => '1ª Leitura',
        'segundaLeitura' => '2ª Leitura',
        'salmo' => 'Salmo',
        'evangelho' => 'Evangelho',
        _ => 'Leitura',
      };
}

/// Liturgia do dia vinda da API (ou do cache).
class Liturgy {
  const Liturgy({required this.title, required this.color, required this.readings, this.prayers = const {}});
  final String title;
  final String color;
  final List<Reading> readings;
  final Map<String, String> prayers;

  static const _order = ['primeiraLeitura', 'salmo', 'segundaLeitura', 'evangelho'];

  /// Lê o JSON da API de forma tolerante; `null` se não houver nada utilizável.
  static Liturgy? parse(String raw) {
    try {
      final o = jsonDecode(raw);
      if (o is! Map<String, dynamic>) return null;
      final reads = <Reading>[];
      final l = o['leituras'];
      if (l is Map<String, dynamic>) {
        final keys = [..._order.where(l.containsKey), ...l.keys.where((k) => !_order.contains(k))];
        for (final k in keys) {
          final v = l[k];
          final items = v is List ? v : (v is Map ? [v] : const []);
          for (final it in items) {
            if (it is Map && (it['texto'] ?? '').toString().trim().isNotEmpty) {
              reads.add(Reading(
                kind: _order.contains(k) ? k : 'outro',
                reference: (it['referencia'] ?? '').toString(),
                title: (it['titulo'] ?? '').toString(),
                text: it['texto'].toString().trim(),
              ));
            }
          }
        }
      }
      if (reads.isEmpty) return null;
      final pr = <String, String>{};
      final op = o['oracoes'];
      if (op is Map) {
        for (final e in op.entries) {
          if (e.value is String && (e.value as String).trim().isNotEmpty) {
            pr[e.key.toString()] = (e.value as String).trim();
          }
        }
      }
      return Liturgy(
        title: (o['liturgia'] ?? '').toString(),
        color: (o['cor'] ?? '').toString(),
        readings: reads,
        prayers: pr,
      );
    } catch (_) {
      return null;
    }
  }
}
