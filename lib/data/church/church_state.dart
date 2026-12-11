import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../features/church/domain/liturgical_calendar.dart';
import '../providers.dart';
import '../repositories/church_repository.dart';
import 'liturgy.dart';

final churchRepositoryProvider =
    Provider((ref) => ChurchRepository(ref.watch(databaseProvider)));

/// Dia litúrgico de hoje (calculado offline).
final liturgicalTodayProvider = Provider<LiturgicalDay>((ref) {
  final now = ref.watch(minuteTickProvider).value ?? ref.watch(clockProvider)();
  return liturgicalDay(now);
});

/// Liturgia (leituras) de hoje: cache, rede ou `null` offline.
final liturgyTodayProvider = FutureProvider<Liturgy?>((ref) async {
  final repo = ref.watch(churchRepositoryProvider);
  final today = ref.watch(clockProvider)();
  final l = await repo.liturgy(today);
  // Pré-busca dos próximos dias sem bloquear a tela.
  repo.prefetch(today).ignore();
  return l;
});

final churchNotesProvider = StreamProvider.family<List<ChurchNote>, String>(
    (ref, kind) => ref.watch(churchRepositoryProvider).watchNotes(kind));

/// Lembretes espirituais: chaves em AppSettings.
class ChurchReminders {
  const ChurchReminders({this.angelus = false, this.confession = false});
  final bool angelus;
  final bool confession;
}

const _kAngelus = 'church_angelus';
const _kConfession = 'church_confession';
const angelusHours = [6, 12, 18];
const _angelusIds = [101, 102, 103];
const _confessionId = 110;

class ChurchRemindersNotifier extends AsyncNotifier<ChurchReminders> {
  @override
  Future<ChurchReminders> build() async {
    final s = ref.read(settingsRepositoryProvider);
    final angelus = await s.get(_kAngelus) == 'true';
    // Reagenda a cada abertura: no Tempo Pascal o texto vira Regina Caeli.
    if (angelus) await _scheduleAngelus();
    final confession = await s.get(_kConfession) == 'true';
    if (confession) await _scheduleConfession();
    return ChurchReminders(angelus: angelus, confession: confession);
  }

  Future<void> _scheduleAngelus() async {
    final rem = ref.read(reminderServiceProvider);
    final easter = ref.read(liturgicalTodayProvider).season == LiturgicalSeason.easter;
    for (var i = 0; i < 3; i++) {
      await rem.scheduleAt(
          id: _angelusIds[i],
          title: easter ? 'Regina Caeli' : 'Angelus',
          body: easter ? 'Rainha do Céu, alegrai-vos, aleluia!' : 'Um momento para rezar o Angelus.',
          hour: angelusHours[i],
          minute: 0,
          route: '/igreja/oracoes?abrir=${easter ? 'regina-caeli' : 'angelus'}');
    }
  }

  Future<bool> setAngelus(bool on) async {
    final rem = ref.read(reminderServiceProvider);
    if (on && !await rem.requestPermission()) return false;
    if (on) {
      await _scheduleAngelus();
    } else {
      for (final id in _angelusIds) {
        await rem.cancel(id);
      }
    }
    await ref.read(settingsRepositoryProvider).set(_kAngelus, '$on');
    state = AsyncData(ChurchReminders(angelus: on, confession: state.value?.confession ?? false));
    return true;
  }

  Future<bool> setConfession(bool on) async {
    final rem = ref.read(reminderServiceProvider);
    if (on && !await rem.requestPermission()) return false;
    if (on) {
      await _scheduleConfession();
    } else {
      await rem.cancel(_confessionId);
    }
    await ref.read(settingsRepositoryProvider).set(_kConfession, '$on');
    state = AsyncData(ChurchReminders(angelus: state.value?.angelus ?? false, confession: on));
    return true;
  }

  Future<void> _scheduleConfession() =>
      ref.read(reminderServiceProvider).scheduleAt(
          id: _confessionId,
          title: 'Confissão',
          body: 'Que tal um exame de consciência e a confissão desta semana?',
          hour: 9,
          minute: 0,
          weekday: DateTime.saturday,
          route: '/igreja/exame');
}

final churchRemindersProvider =
    AsyncNotifierProvider<ChurchRemindersNotifier, ChurchReminders>(ChurchRemindersNotifier.new);

const _kBibleStart = 'bible_plan_start';

/// Data de início do plano de leitura dos Evangelhos (`null` = não iniciado).
class BiblePlanNotifier extends AsyncNotifier<DateTime?> {
  @override
  Future<DateTime?> build() async {
    final v = await ref.read(settingsRepositoryProvider).get(_kBibleStart);
    return v == null ? null : DateTime.tryParse(v);
  }

  Future<void> start() async {
    final today = ref.read(clockProvider)();
    final d = DateTime(today.year, today.month, today.day);
    await ref.read(settingsRepositoryProvider).set(_kBibleStart, d.toIso8601String());
    state = AsyncData(d);
  }
}

final biblePlanProvider = AsyncNotifierProvider<BiblePlanNotifier, DateTime?>(BiblePlanNotifier.new);
