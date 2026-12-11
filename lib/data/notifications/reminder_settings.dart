import '../repositories/settings_repository.dart';
import 'reminder_service.dart';

const remindersEnabledKey = 'reminders_enabled';
const remindersTimeKey = 'reminders_time'; // "HH:mm"

/// Reagenda os lembretes com os dias de treino atuais (`daysPerWeek`), se
/// estiverem ligados. Chamar sempre que o perfil mudar. Falhas do plugin não
/// devem quebrar quem chama.
Future<void> refreshReminders({
  required SettingsRepository settings,
  required ReminderService service,
  required int daysPerWeek,
}) async {
  if (await settings.get(remindersEnabledKey) != '1') return;
  final parts = ((await settings.get(remindersTimeKey)) ?? '18:00').split(':');
  try {
    await service.schedule(
      weekdays: reminderWeekdays(daysPerWeek),
      hour: int.parse(parts[0]),
      minute: int.parse(parts[1]),
    );
  } catch (_) {
    // Sem permissão/plugin: mantém a preferência; o usuário pode religar no Perfil.
  }
}
