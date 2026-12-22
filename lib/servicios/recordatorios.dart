import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

  /// Si la app se abrió desde un aviso: el id de la nota y el botón que tocó.
  static String? notaInicial;
  static AccionAviso accionInicial = AccionAviso.abrir;

  /// Las operaciones van de a una, en orden: así cancelar, programar y
  /// posponer la misma nota no se pisan entre sí.
  static Future<void> _fila = Future.value();
  static Future<void> _enFila(Future<void> Function() tarea) {
    final f = _fila.then((_) => tarea());
    _fila = f.catchError((Object _) {});
    return f;
  }

  /// Lo último que se programó de cada nota, para no repetir trabajo al autoguardar.
  static final _programado = <String, String>{};

  /// Un aviso que Android rechaza ya no se calla: queda en el reporte de errores.
  static void _fallo(String que, Object e, StackTrace s) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: e,
      stack: s,
      library: 'recordatorios',
      context: ErrorDescription(que),
    ));
  }

  static AccionAviso _accionDe(String? id) => switch (id) {
        'posponer' => AccionAviso.posponer,
        'hecho' => AccionAviso.hecho,
        _ => AccionAviso.abrir,
      };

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
        const InitializationSettings(android: AndroidInitializationSettings('ic_aviso')),
        onDidReceiveNotificationResponse: (r) {
          final id = r.payload;
          if (id == null) return;
          alTocar?.call(id, _accionDe(r.actionId));
        },
      );
      final lanzamiento = await _plugin.getNotificationAppLaunchDetails();
      if (lanzamiento?.didNotificationLaunchApp ?? false) {
        notaInicial = lanzamiento!.notificationResponse?.payload;
        accionInicial = _accionDe(lanzamiento.notificationResponse?.actionId);
      }
      _listo = true;
    } catch (e, s) {
      // En las pruebas y en computadores no hay avisos de Android.
      if (defaultTargetPlatform == TargetPlatform.android && !kDebugMode) {
        _fallo('Al preparar los recordatorios', e, s);
      }
    }
  }

  /// Al abrir la app se vuelven a programar todos los recordatorios pendientes.
  /// Así se recuperan los que Android perdió (por ejemplo, tras una falla).
  static Future<void> reprogramarTodo(Iterable<Nota> notas, (String?, bool) Function(Nota) espacioDe) async {
    if (!_listo) return;
    try {
      final p = await SharedPreferences.getInstance();
      if ((p.getInt('avisos_formato') ?? 1) < 2) {
        // Hasta la 0.2.15 los avisos se numeraban de otra forma: se limpian una sola vez.
        await _plugin.cancelAll();
        await p.setInt('avisos_formato', 2);
      }
    } catch (e, s) {
      _fallo('Al limpiar los avisos antiguos', e, s);
    }
    for (final n in notas.where((n) => n.recordatorio != null && !n.hecho).toList()) {
      final (espacio, privada) = espacioDe(n);
      await programar(n, espacio: espacio, privada: privada, alAbrir: true);
    }
  }

  /// Estado de los avisos, para la pantalla "Avisos" de Personalizar.
  static Future<EstadoAvisos> estado() async {
    if (!_listo) return const EstadoAvisos(false, false, 0);
    try {
      return EstadoAvisos(
        await _android?.areNotificationsEnabled() ?? true,
        await _android?.canScheduleExactNotifications() ?? true,
        (await _plugin.pendingNotificationRequests()).length,
      );
    } catch (e, s) {
      _fallo('Al revisar los avisos', e, s);
      return const EstadoAvisos(false, false, 0);
    }
  }

  /// Programa un aviso de prueba para dentro de unos segundos.
  static Future<bool> probar(int aviso, {int segundos = 10}) async {
    if (!_listo) return false;
    try {
      await _plugin.zonedSchedule(
        aviso + 1,
        'Prueba de Synapse',
        '${nombresAviso[aviso]}: si ves esto, tus recordatorios funcionan',
        tz.TZDateTime.now(tz.local).add(Duration(seconds: segundos)),
        NotificationDetails(android: _detalles(aviso)),
        androidScheduleMode: await _modo(aviso),
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
      return true;
    } catch (e, s) {
      _fallo('Al probar un aviso', e, s);
      return false;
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

  /// Número del aviso de una nota. Android solo acepta hasta 2^31 - 1, y tiene que
  /// ser el mismo en todas las versiones de la app (por eso no se usa hashCode).
  /// Cada nota ocupa 8 números: 0 a 6 para el recordatorio y 7 para "posponer".
  @visibleForTesting
  static int idBase(String idNota) {
    var h = 0x811c9dc5;
    for (final c in idNota.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    // Los primeros números quedan libres para los avisos de prueba.
    return ((h % 0x0ffffffe) + 1) * 8;
  }

  static Future<void> cancelar(Nota n) => _enFila(() async {
        _programado.remove(n.id);
        await _cancelar(n, 8);
      });

  static Future<void> _cancelar(Nota n, int cuantos) async {
    if (!_listo) return;
    final base = idBase(n.id);
    for (var i = 0; i < cuantos; i++) {
      try {
        await _plugin.cancel(base + i);
      } catch (e, s) {
        _fallo('Al cancelar un aviso', e, s);
        return;
      }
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
  /// Si el espacio tiene candado ([privada]), el aviso no muestra el contenido.
  static Future<void> programar(Nota n, {String? espacio, bool privada = false, bool alAbrir = false}) =>
      _enFila(() => _programar(n, espacio, privada, alAbrir));

  static Future<void> _programar(Nota n, String? espacio, bool privada, bool alAbrir) async {
    if (!_listo) return;
    final fecha = n.recordatorio;
    final activo = fecha != null && !n.hecho;
    final firma = activo ? '$fecha|${n.repetir}|${n.aviso}|$privada|$espacio|${n.tituloVisible}|${n.resumen}' : '';
    final antes = _programado[n.id];
    if (antes == firma || (antes == null && !activo)) return;
    // Al abrir la app no se cancela nada: la alarma que está sonando es la que la
    // abrió, y cancelar la silenciaría. Programar con el mismo número reemplaza.
    if (!alAbrir) await _cancelar(n, 8);
    _programado[n.id] = firma;
    if (!activo) return;
    if (n.repetir == 0 && !fecha.isAfter(DateTime.now())) return;

    final modo = await _modo(n.aviso);
    final titulo = privada ? 'Recordatorio privado' : n.tituloVisible;
    final cuerpo = privada ? (espacio ?? '') : [if (espacio != null) espacio, if (n.resumen.isNotEmpty && n.resumen != titulo) n.resumen].join(' · ');
    final detalles = NotificationDetails(android: _detalles(n.aviso));
    final base = idBase(n.id);

    tz.TZDateTime proxima(DateTime f) {
      var t = tz.TZDateTime(tz.local, f.year, f.month, f.day, f.hour, f.minute, f.second);
      final ahora = tz.TZDateTime.now(tz.local);
      // Se avanza por día de calendario: la hora no se corre con el cambio de horario.
      while (n.repetir != 0 && t.isBefore(ahora)) {
        t = tz.TZDateTime(tz.local, t.year, t.month, t.day + (n.repetir == 3 ? 7 : 1), f.hour, f.minute);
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
              t = tz.TZDateTime(tz.local, t.year, t.month, t.day + 1, t.hour, t.minute);
            }
            await uno(base + d, t, DateTimeComponents.dayOfWeekAndTime);
          }
        case 3:
          await uno(base, proxima(fecha), DateTimeComponents.dayOfWeekAndTime);
        default:
          await uno(base, proxima(fecha), null);
      }
    } catch (e, s) {
      _programado.remove(n.id);
      _fallo('Al programar un recordatorio', e, s);
    }
  }

  /// Vuelve a avisar en unos minutos, sin cambiar el recordatorio guardado.
  static Future<void> posponer(Nota n, {int minutos = 10, String? espacio, bool privada = false}) =>
      _enFila(() => _posponer(n, minutos, espacio, privada));

  static Future<void> _posponer(Nota n, int minutos, String? espacio, bool privada) async {
    if (!_listo) return;
    final base = idBase(n.id);
    try {
      await _plugin.cancel(base + 7);
      await _plugin.zonedSchedule(
        base + 7,
        privada ? 'Recordatorio privado' : n.tituloVisible,
        'Pospuesto $minutos min${espacio == null ? '' : ' · $espacio'}',
        tz.TZDateTime.now(tz.local).add(Duration(minutes: minutos)),
        NotificationDetails(android: _detalles(n.aviso)),
        androidScheduleMode: await _modo(n.aviso),
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        payload: n.id,
      );
    } catch (e, s) {
      _fallo('Al posponer un aviso', e, s);
    }
  }
}

/// Permisos y avisos programados en este momento.
class EstadoAvisos {
  const EstadoAvisos(this.permiso, this.exactas, this.programados);
  final bool permiso;
  final bool exactas;
  final int programados;
}
