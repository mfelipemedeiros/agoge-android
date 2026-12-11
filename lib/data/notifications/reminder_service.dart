import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Dias da semana (1=seg ... 7=dom) dos lembretes para [daysPerWeek] treinos,
/// espaçados para dar descanso entre eles.
List<int> reminderWeekdays(int daysPerWeek) => switch (daysPerWeek) {
      <= 1 => const [1],
      2 => const [1, 4],
      3 => const [1, 3, 5],
      4 => const [1, 2, 4, 5],
      5 => const [1, 2, 3, 4, 5],
      _ => const [1, 2, 3, 4, 5, 6],
    };

/// Lembretes semanais de treino (notificações locais, funcionam offline).
/// Abstrato para ser trocado por um fake nos testes (canais de plugin não
/// existem em `flutter test`).
abstract class ReminderService {
  /// Pede permissão (Android 13+/iOS). `false` se negada.
  Future<bool> requestPermission();

  /// Reagenda os lembretes nos [weekdays] (1=seg..7=dom) às [hour]:[minute].
  Future<void> schedule({
    required List<int> weekdays,
    required int hour,
    required int minute,
  });

  Future<void> cancelAll();

  /// Lembrete avulso (ex.: Angelus), diário ou semanal quando [weekday] é dado.
  /// Não mexe nos lembretes de treino.
  Future<void> scheduleAt({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    int? weekday,
    bool wellbeing = false,
    String? route,
  });

  Future<void> cancel(int id);

  /// Aviso único em [when] (ex.: fim do foco com o app em segundo plano).
  /// [route] é a tela aberta ao tocar na notificação.
  Future<void> scheduleOnce({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    String? route,
  });
}

class LocalReminderService implements ReminderService {
  LocalReminderService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    tz_data.initializeTimeZones();
    try {
      final name = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.setLocalLocation(tz.getLocation(name));
    } catch (e) {
      // Sem fuso detectado: usa UTC (o lembrete pode ficar deslocado).
      debugPrint('Fuso local indisponível: $e');
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // A permissão é pedida só quando o usuário ativa os lembretes.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _ready = true;
  }

  @override
  Future<bool> requestPermission() async {
    await _init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      return await ios.requestPermissions(alert: true, badge: false, sound: true) ??
          false;
    }
    return false;
  }

  @override
  Future<void> schedule({
    required List<int> weekdays,
    required int hour,
    required int minute,
  }) async {
    await _init();
    for (var id = 1; id <= 7; id++) {
      await _plugin.cancel(id: id);
    }
    for (final wd in weekdays) {
      await _plugin.zonedSchedule(
        id: wd,
        title: 'Hora de treinar!',
        body: 'Seu treino de hoje está esperando. Bora?',
        scheduledDate: nextWeekday(tz.TZDateTime.now(tz.local), wd, hour, minute),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'lembretes',
            'Lembretes de treino',
            channelDescription: 'Avisos nos dias de treino',
            importance: Importance.defaultImportance,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        payload: '/treinos',
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await _init();
    await _plugin.cancelAll();
  }

  /// Canal "Bem-estar": baixa importância, sem som nem pop-up (ADR-032, TAG).
  static const _wellbeing = AndroidNotificationDetails(
    'bemestar',
    'Bem-estar',
    channelDescription: 'Check-in da manhã e da noite (silencioso)',
    importance: Importance.low,
    priority: Priority.low,
  );
  static const _church = AndroidNotificationDetails(
    'igreja',
    'Igreja',
    channelDescription: 'Angelus, confissão e outros lembretes espirituais',
    importance: Importance.defaultImportance,
  );

  @override
  Future<void> scheduleAt({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    int? weekday,
    bool wellbeing = false,
    String? route,
  }) async {
    await _init();
    final now = tz.TZDateTime.now(tz.local);
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (weekday != null) {
      when = nextWeekday(now, weekday, hour, minute);
    } else if (when.isBefore(now)) {
      when = when.add(const Duration(days: 1));
    }
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: when,
      notificationDetails: NotificationDetails(
        android: wellbeing ? _wellbeing : _church,
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents:
          weekday == null ? DateTimeComponents.time : DateTimeComponents.dayOfWeekAndTime,
      // Tocar abre a tela (MainActivity lê o payload como rota).
      payload: route,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await _init();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> scheduleOnce({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    String? route,
  }) async {
    await _init();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(when, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          // Id novo: a importância de um canal já criado não muda no Android.
          'foco_calmo',
          'Foco',
          channelDescription: 'Fim de foco e de pausa',
          // Sem pop-up (TAG): o fim do foco avisa sem sobressalto.
          importance: Importance.defaultImportance,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: route,
    );
  }
}

/// Próxima ocorrência (>= [now]) do dia da semana [weekday] às [hour]:[minute].
@visibleForTesting
tz.TZDateTime nextWeekday(tz.TZDateTime now, int weekday, int hour, int minute) {
  var d = tz.TZDateTime(now.location, now.year, now.month, now.day, hour, minute);
  while (d.weekday != weekday || d.isBefore(now)) {
    d = d.add(const Duration(days: 1));
  }
  return d;
}
