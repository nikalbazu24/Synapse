import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../modelos.dart';

/// Qué pasó con un aviso cuando la persona lo tocó.
enum AccionAviso { abrir, posponer, hecho }

/// Recordatorios con hora en tres tipos:
/// - Notificación: aviso normal.
/// - Alerta: aviso importante, con sonido y vibración fuertes.
/// - Alarma: suena como despertador hasta apagarla, también con el teléfono bloqueado.
class Recordatorios {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _listo = false;

  /// Se llama cuando tocan un aviso o uno de sus botones.
  static void Function(String idNota, AccionAviso accion)? alTocar;

  /// Si la app se abrió desde un aviso: el id de la nota.
  static String? notaInicial;

  static const nombresAviso = ['Notificación', 'Alerta', 'Alarma'];

  static const _acciones = <AndroidNotificationAction>[
    AndroidNotificationAction('posponer', 'Posponer 10 min', showsUserInterface: true, cancelNotification: true),
    AndroidNotificationAction('hecho', 'Hecho', showsUserInterface: true, cancelNotification: true),
  ];

  static AndroidNotificationDetails _detalles(int aviso) => switch (aviso) {
        2 => AndroidNotificationDetails(
            'alarmas_v1',
            'Alarmas',
            channelDescription: 'Suenan hasta que las apagas',
            importance: Importance.max,
            priority: Priority.max,
            category: AndroidNotificationCategory.alarm,
            fullScreenIntent: true,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            playSound: true,
            enableVibration: true,
            vibrationPattern: Int64List.fromList([0, 800, 500, 800, 500, 800]),
            // Insistente: el sonido se repite hasta que la persona responde.
            additionalFlags: Int32List.fromList(<int>[4]),
            ongoing: true,
            autoCancel: false,
            color: const Color(0xFFE0613A),
            actions: _acciones,
          ),
        1 => AndroidNotificationDetails(
            'alertas_v1',
            'Alertas',
            channelDescription: 'Avisos importantes con sonido y vibración',
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
            enableVibration: true,
            vibrationPattern: Int64List.fromList([0, 400, 200, 400, 200, 400]),
            color: const Color(0xFFE0613A),
            actions: _acciones,
          ),
        _ => const AndroidNotificationDetails(
            'recordatorios',
            'Notificaciones',
            channelDescription: 'Avisos de las notas con recordatorio',
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.reminder,
            color: Color(0xFF6A4FE0),
            actions: _acciones,
          ),
      };

  static Future<void> iniciar() async {
    try {
      tzdata.initializeTimeZones();
      try {
        final zona = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(zona));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('America/Santiago'));
      }
      await _plugin.initialize(
        const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
        onDidReceiveNotificationResponse: (r) {
          final id = r.payload;
          if (id == null) return;
          final accion = switch (r.actionId) {
            'posponer' => AccionAviso.posponer,
            'hecho' => AccionAviso.hecho,
            _ => AccionAviso.abrir,
          };
          alTocar?.call(id, accion);
        },
      );
      final lanzamiento = await _plugin.getNotificationAppLaunchDetails();
      if (lanzamiento?.didNotificationLaunchApp ?? false) {
        notaInicial = lanzamiento!.notificationResponse?.payload;
      }
      _listo = true;
    } catch (e) {
      debugPrint('Recordatorios no disponibles: $e');
    }
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Pide permiso para mostrar avisos (Android 13 en adelante) y para la hora exacta.
  static Future<bool> pedirPermiso({bool exacta = false}) async {
    if (!_listo) return false;
    try {
      final ok = await _android?.requestNotificationsPermission() ?? true;
      if (exacta && !(await _android?.canScheduleExactNotifications() ?? true)) {
        await _android?.requestExactAlarmsPermission();
      }
      return ok;
    } catch (_) {
      return true;
    }
  }

  static int _idBase(Nota n) => (n.id.hashCode & 0x3fffffff) * 8;

  static Future<void> cancelar(Nota n) async {
    if (!_listo) return;
    final base = _idBase(n);
    for (var i = 0; i < 8; i++) {
      try {
        await _plugin.cancel(base + i);
      } catch (_) {}
    }
  }

  static Future<AndroidScheduleMode> _modo(int aviso) async {
    try {
      if (await _android?.canScheduleExactNotifications() ?? false) {
        return aviso == 2 ? AndroidScheduleMode.alarmClock : AndroidScheduleMode.exactAllowWhileIdle;
      }
    } catch (_) {}
    return AndroidScheduleMode.inexactAllowWhileIdle;
  }

  /// Programa (o reprograma) el recordatorio de una nota.
  static Future<void> programar(Nota n, {String? espacio}) async {
    await cancelar(n);
    final fecha = n.recordatorio;
    if (!_listo || fecha == null || n.hecho) return;
    if (n.repetir == 0 && !fecha.isAfter(DateTime.now())) return;

    final modo = await _modo(n.aviso);
    final titulo = n.tituloVisible;
    final cuerpo = [if (espacio != null) espacio, if (n.resumen.isNotEmpty && n.resumen != titulo) n.resumen].join(' · ');
    final detalles = NotificationDetails(android: _detalles(n.aviso));
    final base = _idBase(n);

    tz.TZDateTime proxima(DateTime f) {
      var t = tz.TZDateTime(tz.local, f.year, f.month, f.day, f.hour, f.minute);
      final ahora = tz.TZDateTime.now(tz.local);
      while (n.repetir != 0 && t.isBefore(ahora)) {
        t = t.add(Duration(days: n.repetir == 3 ? 7 : 1));
      }
      return t;
    }

    Future<void> uno(int id, tz.TZDateTime cuando, DateTimeComponents? repetir) => _plugin.zonedSchedule(
          id,
          titulo,
          cuerpo.isEmpty ? '${nombresAviso[n.aviso.clamp(0, 2).toInt()]} de Synapse' : cuerpo,
          cuando,
          detalles,
          androidScheduleMode: modo,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: repetir,
          payload: n.id,
        );

    try {
      switch (n.repetir) {
        case 1:
          await uno(base, proxima(fecha), DateTimeComponents.time);
        case 2:
          // Días hábiles: un aviso semanal para cada día de lunes a viernes.
          for (var d = DateTime.monday; d <= DateTime.friday; d++) {
            var t = proxima(fecha);
            while (t.weekday != d) {
              t = t.add(const Duration(days: 1));
            }
            await uno(base + d, t, DateTimeComponents.dayOfWeekAndTime);
          }
        case 3:
          await uno(base, proxima(fecha), DateTimeComponents.dayOfWeekAndTime);
        default:
          await uno(base, proxima(fecha), null);
      }
    } catch (e) {
      debugPrint('No se pudo programar el recordatorio: $e');
    }
  }

  /// Vuelve a avisar en unos minutos, sin cambiar el recordatorio guardado.
  static Future<void> posponer(Nota n, {int minutos = 10, String? espacio}) async {
    if (!_listo) return;
    final base = _idBase(n);
    try {
      await _plugin.cancel(base + 7);
      await _plugin.zonedSchedule(
        base + 7,
        n.tituloVisible,
        'Pospuesto $minutos min${espacio == null ? '' : ' · $espacio'}',
        tz.TZDateTime.now(tz.local).add(Duration(minutes: minutos)),
        NotificationDetails(android: _detalles(n.aviso)),
        androidScheduleMode: await _modo(n.aviso),
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        payload: n.id,
      );
    } catch (e) {
      debugPrint('No se pudo posponer: $e');
    }
  }
}
