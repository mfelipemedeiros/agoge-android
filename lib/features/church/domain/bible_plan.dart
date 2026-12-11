/// Plano "Evangelhos em 89 dias": um capítulo por dia (Mt, Mc, Lc, Jo).
const _books = [('Mateus', 28), ('Marcos', 16), ('Lucas', 24), ('João', 21)];

int get gospelPlanDays => _books.fold(0, (a, b) => a + b.$2);

/// Leitura do dia [index] (0-based); `null` quando o plano terminou.
String? gospelReading(int index) {
  if (index < 0) return null;
  var i = index;
  for (final b in _books) {
    if (i < b.$2) return '${b.$1} ${i + 1}';
    i -= b.$2;
  }
  return null;
}

/// Índice do dia do plano a partir da data de início (dias corridos).
int planDayIndex(DateTime start, DateTime today) =>
    DateTime.utc(today.year, today.month, today.day)
        .difference(DateTime.utc(start.year, start.month, start.day))
        .inDays;
