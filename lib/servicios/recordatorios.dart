import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../modelos.dart';

/// Recordatorios con hora: avisos del sistema que funcionan aunque la app esté cerrada.
class Recordatorios {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _listo = false;

  /// Se llama cuando tocan un aviso: abre la nota.
  static void Function(String idNota)? alTocar;

  /// Si la app se abrió desde un aviso, el id de la nota.
  static String? notaInicial;

  static const _canal = AndroidNotificationDetails(
    'recordatorios',
    'Recordatorios',
    channelDescription: 'Avisos de las notas con recordatorio',
    importance: Importance.high,
    priority: Priority.high,
    color: Color(0xFF6A4FE0),
  );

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
          if (id != null) alTocar?.call(id);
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

  /// Pide permiso para mostrar avisos (Android 13 en adelante).
  static Future<bool> pedirPermiso() async {
    if (!_listo) return false;
    try {
      return await _android?.requestNotificationsPermission() ?? true;
    } catch (_) {
      return true;
    }
  }

  static int _idBase(Nota n) => (n.id.hashCode & 0x3fffffff) * 8;

  static Future<void> cancelar(Nota n) async {
    if (!_listo) return;
    final base = _idBase(n);
    for (var i = 0; i < 6; i++) {
      try {
        await _plugin.cancel(base + i);
      } catch (_) {}
    }
  }

  /// Programa (o reprograma) el recordatorio de una nota.
  static Future<void> programar(Nota n, {String? espacio}) async {
    await cancelar(n);
    final fecha = n.recordatorio;
    if (!_listo || fecha == null) return;
    if (n.repetir == 0 && !fecha.isAfter(DateTime.now())) return;

    var modo = AndroidScheduleMode.inexactAllowWhileIdle;
    try {
      if (await _android?.canScheduleExactNotifications() ?? false) modo = AndroidScheduleMode.exactAllowWhileIdle;
    } catch (_) {}

    final titulo = n.tituloVisible;
    final cuerpo = [if (espacio != null) espacio, if (n.resumen.isNotEmpty) n.resumen].join(' · ');
    const detalles = NotificationDetails(android: _canal);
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
          cuerpo.isEmpty ? 'Recordatorio de Synapse' : cuerpo,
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
}
