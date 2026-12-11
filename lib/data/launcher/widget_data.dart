import '../../core/db/app_database.dart';
import '../../features/church/domain/liturgical_calendar.dart';
import '../../features/church/domain/saints.dart';
import '../../features/routine/domain/day_plan.dart';

/// Textos dos widgets "Agora" e "Igreja" (função pura).
Map<String, String> buildWidgetData({
  required DateTime now,
  required List<DayBlock> blocks,
  required List<Task> openTasks,
}) {
  final ab = agoraBlocks(blocks, now);
  final day = liturgicalDay(now);
  final saint = saintOfDay(now);
  final String title;
  final String sub;
  if (ab.current != null) {
    title = ab.current!.title;
    sub = 'faltam ${formatDuration(minutesLeft(ab.current!, now))}';
  } else if (ab.next != null) {
    title = 'Depois: ${ab.next!.title}';
    sub = 'às ${formatMinutes(ab.next!.startMinute)}';
  } else {
    title = 'Nada agendado agora';
    sub = '';
  }
  return {
    'agora_title': title,
    'agora_sub': sub,
    'tasks': openTasks.take(3).map((t) => '• ${t.title}').join('\n'),
    'church_title': day.title,
    'church_sub': saint != null && saint != day.title ? saint : day.season.label,
    'church_action': 'Rezar o terço (${mysterySetFor(now).label.replaceFirst('Mistérios ', '')})',
  };
}
