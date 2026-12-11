/// Calendário litúrgico romano offline (serviço puro, sem I/O).
library;

enum LiturgicalSeason {
  advent('Advento'),
  christmas('Natal'),
  ordinary('Tempo Comum'),
  lent('Quaresma'),
  triduum('Tríduo Pascal'),
  easter('Páscoa');

  const LiturgicalSeason(this.label);
  final String label;
}

enum LiturgicalColor {
  verde('Verde', 0xFF2E7D4F),
  roxo('Roxo', 0xFF6A4C93),
  branco('Branco', 0xFFE8E4D8),
  vermelho('Vermelho', 0xFFC0392B),
  rosa('Rosa', 0xFFD98BA5);

  const LiturgicalColor(this.label, this.argb);
  final String label;
  final int argb;
}

class LiturgicalDay {
  const LiturgicalDay({
    required this.date,
    required this.season,
    required this.color,
    required this.title,
    required this.sundayCycle,
    required this.weekdayCycle,
    this.fasting = false,
    this.abstinence = false,
    this.precept = false,
    this.feast,
  });
  final DateTime date;
  final LiturgicalSeason season;
  final LiturgicalColor color;

  /// Ex.: "3ª-feira da 2ª semana do Advento".
  final String title;

  /// 'A' | 'B' | 'C' (leituras dominicais).
  final String sundayCycle;

  /// 'I' | 'II' (leituras de dias de semana).
  final String weekdayCycle;
  final bool fasting;
  final bool abstinence;

  /// Missa de preceito (domingos e algumas solenidades).
  final bool precept;

  /// Celebração fixa do dia, quando houver.
  final String? feast;
}

DateTime _d(int y, int m, int d) => DateTime.utc(y, m, d);
DateTime dateOnly(DateTime t) => DateTime.utc(t.year, t.month, t.day);
int daysBetween(DateTime a, DateTime b) => dateOnly(b).difference(dateOnly(a)).inDays;
DateTime _addDays(DateTime d, int n) => d.add(Duration(days: n));
bool _isSunday(DateTime d) => d.weekday == DateTime.sunday;
DateTime _sundayOnOrBefore(DateTime d) => _addDays(d, -(d.weekday % 7));

/// Domingo de Páscoa (algoritmo gregoriano anônimo / computus).
DateTime easterSunday(int year) {
  final a = year % 19;
  final b = year ~/ 100;
  final c = year % 100;
  final d = b ~/ 4;
  final e = b % 4;
  final f = (b + 8) ~/ 25;
  final g = (b - f + 1) ~/ 3;
  final h = (19 * a + b - d - g + 15) % 30;
  final i = c ~/ 4;
  final k = c % 4;
  final l = (32 + 2 * e + 2 * i - h - k) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final month = (h + l - 7 * m + 114) ~/ 31;
  final day = ((h + l - 7 * m + 114) % 31) + 1;
  return _d(year, month, day);
}

/// 1º Domingo do Advento: o domingo anterior a 25/12 menos 3 semanas.
DateTime adventStart(int year) {
  final christmas = _d(year, 12, 25);
  // Domingo mais próximo antes do Natal (se o Natal é domingo, o anterior).
  final fourth = _addDays(christmas, -(christmas.weekday % 7 == 0 ? 7 : christmas.weekday % 7));
  return _addDays(fourth, -21);
}

/// Batismo do Senhor: domingo depois de 6/1 (7 a 13/1).
DateTime baptismOfLord(int year) {
  var d = _d(year, 1, 7);
  while (!_isSunday(d)) {
    d = _addDays(d, 1);
  }
  return d;
}

const _weekdayNames = [
  'Segunda-feira',
  'Terça-feira',
  'Quarta-feira',
  'Quinta-feira',
  'Sexta-feira',
  'Sábado',
  'Domingo',
];

const _fixedFeasts = <(int, int), String>{
  (1, 1): 'Santa Maria, Mãe de Deus',
  (2, 2): 'Apresentação do Senhor',
  (3, 19): 'São José, esposo de Maria',
  (3, 25): 'Anunciação do Senhor',
  (6, 24): 'Natividade de São João Batista',
  (6, 29): 'São Pedro e São Paulo',
  (8, 15): 'Assunção de Nossa Senhora',
  (10, 12): 'Nossa Senhora Aparecida',
  (11, 1): 'Todos os Santos',
  (11, 2): 'Finados',
  (12, 8): 'Imaculada Conceição',
  (12, 25): 'Natal do Senhor',
};

String _ordinal(int n) => '$n\u00BA';
String _ordinalF(int n) => '$n\u00AA';

/// Informações litúrgicas de [input] (apenas a data é considerada).
LiturgicalDay liturgicalDay(DateTime input) {
  final date = dateOnly(input);
  final y = date.year;
  final easter = easterSunday(y);
  final ashWed = _addDays(easter, -46);
  final holyThursday = _addDays(easter, -3);
  final pentecost = _addDays(easter, 49);
  final advent = adventStart(y);
  final baptism = baptismOfLord(y);

  LiturgicalSeason season;
  if (!date.isBefore(advent)) {
    season = date.isBefore(_d(y, 12, 25)) ? LiturgicalSeason.advent : LiturgicalSeason.christmas;
  } else if (!date.isAfter(baptism)) {
    season = LiturgicalSeason.christmas;
  } else if (date.isBefore(ashWed)) {
    season = LiturgicalSeason.ordinary;
  } else if (date.isBefore(holyThursday)) {
    season = LiturgicalSeason.lent;
  } else if (date.isBefore(easter)) {
    season = LiturgicalSeason.triduum;
  } else if (!date.isAfter(pentecost)) {
    season = LiturgicalSeason.easter;
  } else {
    season = LiturgicalSeason.ordinary;
  }

  final sunday = _isSunday(date);
  final wd = _weekdayNames[date.weekday - 1];
  final feast = _fixedFeasts[(date.month, date.day)];
  String title;
  LiturgicalColor color;

  switch (season) {
    case LiturgicalSeason.advent:
      final week = daysBetween(advent, date) ~/ 7 + 1;
      title = sunday ? '${_ordinal(week)} Domingo do Advento' : '$wd da ${_ordinalF(week)} semana do Advento';
      color = sunday && week == 3 ? LiturgicalColor.rosa : LiturgicalColor.roxo;
    case LiturgicalSeason.christmas:
      final christmas = date.month == 12 ? _d(y, 12, 25) : _d(y - 1, 12, 25);
      if (date.month == 12 && date.day == 25) {
        title = 'Natal do Senhor';
      } else if (date == baptism) {
        title = 'Batismo do Senhor';
      } else if (sunday) {
        title = 'Domingo no Tempo do Natal';
      } else {
        title = '$wd, ${_ordinal(daysBetween(christmas, date) + 1)} dia do Tempo do Natal';
      }
      color = LiturgicalColor.branco;
    case LiturgicalSeason.ordinary:
      final int week;
      if (date.isBefore(ashWed)) {
        week = daysBetween(baptism, _sundayOnOrBefore(date)) ~/ 7 + 1;
      } else {
        final christKing = _addDays(advent, -7);
        week = 34 - daysBetween(_sundayOnOrBefore(date), christKing) ~/ 7;
      }
      if (date == _addDays(advent, -7)) {
        title = 'Nosso Senhor Jesus Cristo, Rei do Universo';
      } else {
        title = sunday ? '${_ordinal(week)} Domingo do Tempo Comum' : '$wd da ${_ordinalF(week)} semana do Tempo Comum';
      }
      color = LiturgicalColor.verde;
    case LiturgicalSeason.lent:
      final firstSunday = _addDays(easter, -42);
      if (date.isBefore(firstSunday)) {
        title = date == ashWed ? 'Quarta-feira de Cinzas' : '$wd depois das Cinzas';
      } else {
        final week = daysBetween(firstSunday, date) ~/ 7 + 1;
        title = date == _addDays(easter, -7)
            ? 'Domingo de Ramos'
            : sunday
                ? '${_ordinal(week)} Domingo da Quaresma'
                : '$wd da ${_ordinalF(week)} semana da Quaresma';
      }
      color = sunday && date == _addDays(easter, -21)
          ? LiturgicalColor.rosa
          : date == _addDays(easter, -7)
              ? LiturgicalColor.vermelho
              : LiturgicalColor.roxo;
    case LiturgicalSeason.triduum:
      title = switch (easter.difference(date).inDays) {
        3 => 'Quinta-feira Santa',
        2 => 'Sexta-feira da Paixão',
        _ => 'Sábado Santo',
      };
      color = date == _addDays(easter, -2) ? LiturgicalColor.vermelho : LiturgicalColor.branco;
    case LiturgicalSeason.easter:
      final diff = daysBetween(easter, date);
      title = date == easter
          ? 'Domingo da Páscoa'
          : date == pentecost
              ? 'Domingo de Pentecostes'
              : diff < 7
                  ? '$wd da Oitava da Páscoa'
                  : sunday
                      ? '${_ordinal(diff ~/ 7 + 1)} Domingo da Páscoa'
                      : '$wd da ${_ordinalF(diff ~/ 7 + 1)} semana da Páscoa';
      color = date == pentecost ? LiturgicalColor.vermelho : LiturgicalColor.branco;
  }

  if (feast != null && (!sunday || season == LiturgicalSeason.ordinary || date.month == 12 && date.day == 25)) {
    if (season != LiturgicalSeason.lent && season != LiturgicalSeason.triduum) {
      title = feast;
      if (feast.contains('Mãe de Deus') ||
          feast.contains('Natal') ||
          feast.contains('Assunção') ||
          feast.contains('Imaculada') ||
          feast.contains('Anunciação') ||
          feast.contains('Aparecida') ||
          feast.contains('Todos os Santos') ||
          feast.contains('São José')) {
        color = LiturgicalColor.branco;
      }
    }
  }

  // Ano litúrgico: começa no Advento do ano civil anterior se a data é antes dele.
  final litYear = date.isBefore(advent) ? y - 1 : y;
  final sundayCycle = switch (litYear % 3) { 0 => 'A', 1 => 'B', _ => 'C' };
  final weekdayCycle = (litYear + 1).isOdd ? 'I' : 'II';

  final ashDay = date == ashWed;
  final goodFriday = date == _addDays(easter, -2);
  final lentFriday = season == LiturgicalSeason.lent && date.weekday == DateTime.friday;

  return LiturgicalDay(
    date: date,
    season: season,
    color: color,
    title: title,
    sundayCycle: sundayCycle,
    weekdayCycle: weekdayCycle,
    fasting: ashDay || goodFriday,
    abstinence: ashDay || goodFriday || lentFriday,
    precept: sunday || (date.month == 12 && date.day == 25) || (date.month == 1 && date.day == 1),
    feast: feast,
  );
}

/// Mistérios do terço do dia (Luminosos na quinta; domingo muda com o tempo).
enum MysterySet {
  gozosos('Mistérios Gozosos'),
  luminosos('Mistérios Luminosos'),
  dolorosos('Mistérios Dolorosos'),
  gloriosos('Mistérios Gloriosos');

  const MysterySet(this.label);
  final String label;
}

MysterySet mysterySetFor(DateTime input) {
  final d = liturgicalDay(input);
  switch (d.date.weekday) {
    case DateTime.monday:
    case DateTime.saturday:
      return MysterySet.gozosos;
    case DateTime.tuesday:
    case DateTime.friday:
      return MysterySet.dolorosos;
    case DateTime.thursday:
      return MysterySet.luminosos;
    case DateTime.sunday:
      if (d.season == LiturgicalSeason.advent || d.season == LiturgicalSeason.christmas) {
        return MysterySet.gozosos;
      }
      if (d.season == LiturgicalSeason.lent) return MysterySet.dolorosos;
      return MysterySet.gloriosos;
    default:
      return MysterySet.gloriosos;
  }
}
