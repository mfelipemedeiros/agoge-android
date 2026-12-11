import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';

const _kOn = 'checkin_reminders';
const _morningId = 120, _eveningId = 121;

/// Lembretes opcionais e silenciosos do check-in (7h30 e 21h). Desligados por
/// padrão (TAG: poucas notificações, sem "sequência em risco").
class CheckinRemindersNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final on = await ref.read(settingsRepositoryProvider).get(_kOn) == 'true';
    // Reagenda a cada abertura: lembretes antigos ganham a rota ao tocar.
    if (on) await _schedule();
    return on;
  }

  Future<void> _schedule() async {
    final rem = ref.read(reminderServiceProvider);
    await rem.scheduleAt(
          id: _morningId,
          title: 'Bom dia',
          body: 'Quais são suas 3 prioridades de hoje?',
          hour: 7,
          minute: 30,
          wellbeing: true,
          route: '/checkin/manha');
      await rem.scheduleAt(
          id: _eveningId,
          title: 'Como foi o dia?',
          body: 'Um olhar curto e gentil antes de dormir.',
          hour: 21,
          minute: 0,
          wellbeing: true,
          route: '/checkin/noite');
  }

  Future<bool> set(bool on) async {
    final rem = ref.read(reminderServiceProvider);
    if (on && !await rem.requestPermission()) return false;
    if (on) {
      await _schedule();
    } else {
      await rem.cancel(_morningId);
      await rem.cancel(_eveningId);
    }
    await ref.read(settingsRepositoryProvider).set(_kOn, '$on');
    state = AsyncData(on);
    return true;
  }
}

final checkinRemindersProvider =
    AsyncNotifierProvider<CheckinRemindersNotifier, bool>(CheckinRemindersNotifier.new);
