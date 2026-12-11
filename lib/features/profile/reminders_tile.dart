import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/notifications/reminder_service.dart';
import '../../data/notifications/reminder_settings.dart';
import '../../data/providers.dart';


final _remindersProvider = FutureProvider.autoDispose<({bool enabled, TimeOfDay time})>((ref) async {
  final s = ref.watch(settingsRepositoryProvider);
  final enabled = (await s.get(remindersEnabledKey)) == '1';
  final parts = ((await s.get(remindersTimeKey)) ?? '18:00').split(':');
  return (
    enabled: enabled,
    time: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
  );
});

/// Liga/desliga os lembretes semanais e escolhe o horário.
class RemindersTile extends ConsumerWidget {
  const RemindersTile({super.key});

  Future<void> _apply(WidgetRef ref, BuildContext context,
      {required bool enabled, required TimeOfDay time}) async {
    final settings = ref.read(settingsRepositoryProvider);
    final service = ref.read(reminderServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    var on = enabled;
    try {
      if (on && !await service.requestPermission()) {
        on = false;
        messenger.showSnackBar(const SnackBar(
            content: Text('Permissão de notificações negada. Ative nas configurações do aparelho.')));
      }
      if (on) {
        final days = ref.read(profileProvider).value?.daysPerWeek ?? 3;
        await service.schedule(
            weekdays: reminderWeekdays(days), hour: time.hour, minute: time.minute);
      } else {
        await service.cancelAll();
      }
    } catch (_) {
      on = false;
      messenger.showSnackBar(
          const SnackBar(content: Text('Não foi possível configurar os lembretes.')));
    }
    await settings.set(remindersEnabledKey, on ? '1' : '0');
    await settings.set(remindersTimeKey,
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}');
    ref.invalidate(_remindersProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(_remindersProvider).value;
    final enabled = r?.enabled ?? false;
    final time = r?.time ?? const TimeOfDay(hour: 18, minute: 0);
    return Card(
      child: Column(children: [
        SwitchListTile(
          key: const Key('reminders-switch'),
          secondary: const Icon(Icons.notifications_outlined),
          title: const Text('Lembretes de treino'),
          subtitle: const Text('Aviso nos seus dias de treino'),
          value: enabled,
          onChanged: r == null
              ? null
              : (v) => _apply(ref, context, enabled: v, time: time),
        ),
        if (enabled)
          ListTile(
            key: const Key('reminders-time'),
            leading: const Icon(Icons.schedule),
            title: const Text('Horário'),
            trailing: Text(time.format(context)),
            onTap: () async {
              final picked = await showTimePicker(context: context, initialTime: time);
              if (picked != null && context.mounted) {
                await _apply(ref, context, enabled: true, time: picked);
              }
            },
          ),
      ]),
    );
  }
}
