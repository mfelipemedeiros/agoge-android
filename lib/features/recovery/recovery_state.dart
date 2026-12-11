import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';

const _kEnabled = 'recovery_counter_enabled';

/// Contador privado de dias limpos (opt-in; ADR-028).
class RecoveryEnabledNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async => await ref.read(settingsRepositoryProvider).get(_kEnabled) == '1';

  Future<void> set(bool on) async {
    final repo = ref.read(wellbeingRepositoryProvider);
    if (on) {
      await repo.startCounting(ref.read(clockProvider)());
    } else {
      await repo.clearRecovery();
    }
    await ref.read(settingsRepositoryProvider).set(_kEnabled, on ? '1' : '0');
    state = AsyncData(on);
  }
}

final recoveryEnabledProvider =
    AsyncNotifierProvider<RecoveryEnabledNotifier, bool>(RecoveryEnabledNotifier.new);
