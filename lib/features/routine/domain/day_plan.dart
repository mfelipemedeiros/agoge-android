import '../../../core/db/app_database.dart';

/// Blocos da rotina de hoje (funções puras, sem I/O).

int minutesOfDay(DateTime d) => d.hour * 60 + d.minute;

/// "HH:mm" a partir de minutos desde 00:00.
String formatMinutes(int minutes) {
  final h = (minutes ~/ 60) % 24;
  final m = minutes % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

/// Dias da semana do bloco (1=seg..7=dom); `null` = todos os dias.
/// `weekdays` ("1,2,3,4,5", v6) tem precedência sobre o antigo `weekday`.
Set<int>? blockDays(DayBlock b) {
  final raw = b.weekdays;
  if (raw != null && raw.trim().isNotEmpty) {
    final days = {
      for (final p in raw.split(','))
        if (int.tryParse(p.trim()) case final d? when d >= 1 && d <= 7) d,
    };
    if (days.isNotEmpty) return days;
  }
  return b.weekday == null ? null : {b.weekday!};
}

String encodeDays(Set<int>? days) =>
    days == null || days.length == 7 ? '' : (days.toList()..sort()).join(',');

bool _appliesTo(DayBlock b, int weekday) {
  final d = blockDays(b);
  return d == null || d.contains(weekday);
}

/// Bloqueio de apps durante um bloco da rotina (ADR-024).
enum BlockLock {
  nenhum('Sem bloqueio', null),
  distracoes('Só distrações', 'distracoes'),
  tudo('Tudo, exceto essenciais e liberados', 'tudo');

  const BlockLock(this.label, this.wire);
  final String label;
  final String? wire;

  static BlockLock parse(String? s) =>
      values.firstWhere((l) => l.wire != null && l.wire == s, orElse: () => BlockLock.nenhum);
}

/// A faixa [start]–[end] (minutos; pode atravessar a meia-noite) nos [days]
/// (null = todos) está em vigor em [t]?
bool spanLiveAt({required int start, required int end, Set<int>? days, required DateTime t}) {
  final m = minutesOfDay(t);
  final today = t.weekday;
  final yesterday = today == 1 ? 7 : today - 1;
  bool on(int d) => days == null || days.contains(d);
  if (end > start) return on(today) && m >= start && m < end;
  return (on(today) && m >= start) || (on(yesterday) && m < end);
}

/// Primeiro instante entre [now] e [now] + [withinMinutes] em que a faixa
/// entra em vigor, ou `null`. Usado para confirmar um bloqueio total que já vai valer.
DateTime? spanStartsWithin(
    {required int start, required int end, Set<int>? days, required DateTime now, int withinMinutes = 10}) {
  final base = DateTime(now.year, now.month, now.day, now.hour, now.minute);
  for (var i = 0; i <= withinMinutes; i++) {
    final t = base.add(Duration(minutes: i));
    if (spanLiveAt(start: start, end: end, days: days, t: t)) return t;
  }
  return null;
}

/// Todos os blocos em vigor agora (podem se sobrepor).
List<DayBlock> liveBlocks(List<DayBlock> blocks, DateTime now) {
  final m = minutesOfDay(now);
  final today = now.weekday;
  final yesterday = today == 1 ? 7 : today - 1;
  bool active(DayBlock b) {
    final wraps = b.endMinute <= b.startMinute;
    if (!wraps) return _appliesTo(b, today) && m >= b.startMinute && m < b.endMinute;
    return (_appliesTo(b, today) && m >= b.startMinute) ||
        (_appliesTo(b, yesterday) && m < b.endMinute);
  }

  return blocks.where((b) => b.deletedAt == null && active(b)).toList();
}

/// Bloco ativo agora e o próximo do dia. Blocos que cruzam a meia-noite
/// (fim <= início, ex.: dormir 22:00–06:00) valem na noite do dia em que começam
/// e na madrugada seguinte.
({DayBlock? current, DayBlock? next}) agoraBlocks(List<DayBlock> blocks, DateTime now) {
  final m = minutesOfDay(now);
  final today = now.weekday;
  final yesterday = today == 1 ? 7 : today - 1;

  bool active(DayBlock b) {
    final wraps = b.endMinute <= b.startMinute;
    if (!wraps) return _appliesTo(b, today) && m >= b.startMinute && m < b.endMinute;
    return (_appliesTo(b, today) && m >= b.startMinute) ||
        (_appliesTo(b, yesterday) && m < b.endMinute);
  }

  final live = blocks.where((b) => b.deletedAt == null && active(b)).toList()
    ..sort((a, b) => b.startMinute.compareTo(a.startMinute));
  final upcoming = blocks
      .where((b) => b.deletedAt == null && _appliesTo(b, today) && b.startMinute > m)
      .toList()
    ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  return (
    current: live.isEmpty ? null : live.first,
    next: upcoming.isEmpty ? null : upcoming.first,
  );
}

/// Minutos que faltam para o fim do bloco [b] às [now] (considera a virada do dia).
int minutesLeft(DayBlock b, DateTime now) {
  final m = minutesOfDay(now);
  var left = b.endMinute - m;
  if (left <= 0) left += 24 * 60;
  return left;
}

/// Duração legível: "45 min" ou "1 h 15 min".
String formatDuration(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final r = minutes % 60;
  return r == 0 ? '$h h' : '$h h $r min';
}

/// Dia (00:00 local) de [d].
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// Sequência de dias consecutivos (terminando hoje ou ontem) com marcação.
int habitStreakDays(Iterable<DateTime> loggedDays, DateTime now) {
  final days = loggedDays.map(dayOf).toSet();
  var cursor = dayOf(now);
  if (!days.contains(cursor)) {
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  var n = 0;
  while (days.contains(cursor)) {
    n++;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }
  return n;
}
