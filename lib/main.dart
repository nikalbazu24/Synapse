import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:quick_actions/quick_actions.dart';

import 'ajustes.dart';
import 'almacen.dart';
import 'errores.dart';
import 'modelos.dart';
import 'pantallas/alarma.dart';
import 'pantallas/desbloqueo.dart';
import 'pantallas/editor.dart';
import 'pantallas/foto.dart';
import 'pantallas/recordatorios.dart';
import 'pantallas/inicio.dart';
import 'pantallas/voz.dart';
import 'servicios/actualizador.dart';
import 'servicios/bloqueo.dart';
import 'servicios/recordatorios.dart';
import 'tema.dart';
import 'widgets/teclado.dart';

final ajustes = Ajustes();
final almacen = Almacen();
final bloqueo = Bloqueo();
final actualizador = Actualizador();
final navegador = GlobalKey<NavigatorState>();

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    Errores.instalar();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    // Si una parte falla, la app abre igual y el error queda en el reporte.
    Future<void> seguro(Future<void> f) => f.catchError((Object e, StackTrace s) {
          FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s, library: 'inicio'));
        });
    await Future.wait([
      seguro(ajustes.cargar()),
      seguro(almacen.cargar()),
      seguro(bloqueo.cargar()),
      seguro(Recordatorios.iniciar()),
      seguro(actualizador.cargar()),
    ]);
    if (actualizador.versionActual.isNotEmpty) Errores.version = actualizador.versionActual;
    runApp(const SynapseApp());
    unawaited(Recordatorios.reprogramarTodo(almacen.notas, almacen.datosAviso));
    unawaited(almacen.limpiarArchivos());
  }, (error, stack) {
    // Los errores fuera de Flutter también se anotan.
    FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack));
  });
}

class SynapseApp extends StatefulWidget {
  const SynapseApp({super.key});

  @override
  State<SynapseApp> createState() => _SynapseAppState();
}

class _SynapseAppState extends State<SynapseApp> {
  late final AppLifecycleListener _ciclo;

  @override
  void initState() {
    super.initState();
    _accesosDirectos();
    // Los espacios con candado se cierran al salir de la app.
    _ciclo = AppLifecycleListener(onHide: bloqueo.cerrarTodo);
    Recordatorios.alTocar = _abrirNota;
    // Busca versiones nuevas una vez al día, sin bloquear la app.
    Future.delayed(const Duration(seconds: 3), actualizador.revisarDiario);
    final inicial = Recordatorios.notaInicial;
    if (inicial != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _abrirNota(inicial, Recordatorios.accionInicial));
    }
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  /// Responde a un aviso: abrir la nota (o la alarma que suena), posponer o marcar hecho.
  Future<void> _abrirNota(String id, AccionAviso accion) async {
    final n = almacen.nota(id);
    if (n == null) {
      ocultarSobreBloqueo();
      return;
    }
    final mensajero = navegador.currentContext == null ? null : ScaffoldMessenger.maybeOf(navegador.currentContext!);
    switch (accion) {
      case AccionAviso.posponer:
        await posponerAviso(n);
        ocultarSobreBloqueo();
        mensajero?.showSnackBar(const SnackBar(content: Text('Te aviso de nuevo en 10 minutos')));
        return;
      case AccionAviso.hecho:
        await apagarAviso(n);
        ocultarSobreBloqueo();
        mensajero?.showSnackBar(SnackBar(content: Text('${n.tituloVisible}: hecho')));
        return;
      case AccionAviso.abrir:
        final f = n.recordatorio;
        final sonando = n.aviso == 2 && f != null && DateTime.now().difference(f).inMinutes.abs() < 60;
        if (sonando) {
          navegador.currentState?.push(MaterialPageRoute(builder: (_) => PantallaAlarma(nota: n)));
          return;
        }
        ocultarSobreBloqueo();
        final ctx = navegador.currentContext;
        if (ctx == null) return;
        if (!await asegurarAcceso(ctx, almacen.espacio(n.espacioId))) return;
        navegador.currentState?.push(MaterialPageRoute(builder: (_) => PantallaEditor(nota: n)));
    }
  }

  /// Accesos al mantener presionado el ícono de la app.
  void _accesosDirectos() {
    try {
      const qa = QuickActions();
      qa.initialize((tipo) {
        final nav = navegador.currentState;
        if (nav == null) return;
        switch (tipo) {
          case 'voz':
            nav.push(MaterialPageRoute(builder: (_) => const PantallaVoz()));
          case 'recordatorio':
            nav.push(MaterialPageRoute(builder: (_) => const PantallaRecordatorios()));
          case 'foto':
            nav.push(MaterialPageRoute(builder: (_) => const PantallaFoto()));
          case 'lista':
            nav.push(MaterialPageRoute(builder: (_) => PantallaEditor(tipoNuevo: TipoNota.lista)));
          default:
            nav.push(MaterialPageRoute(builder: (_) => PantallaEditor(tipoNuevo: TipoNota.texto)));
        }
      });
      qa.setShortcutItems(const [
        ShortcutItem(type: 'recordatorio', localizedTitle: 'Recordatorio'),
        ShortcutItem(type: 'texto', localizedTitle: 'Nota de texto'),
        ShortcutItem(type: 'voz', localizedTitle: 'Nota de voz'),
        ShortcutItem(type: 'foto', localizedTitle: 'Foto: Sinapsis la lee'),
      ]);
    } catch (_) {
      // En computadores no hay accesos directos; no pasa nada.
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ajustes,
      builder: (context, _) => MaterialApp(
        title: 'Synapse',
        debugShowCheckedModeBanner: false,
        locale: const Locale('es', 'CL'),
        supportedLocales: const [Locale('es', 'CL'), Locale('es'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        navigatorKey: navegador,
        themeMode: switch (ajustes.modo) { 1 => ThemeMode.light, 2 => ThemeMode.dark, _ => ThemeMode.system },
        theme: construirTema(ajustes, Brightness.light),
        darkTheme: construirTema(ajustes, Brightness.dark),
        themeAnimationDuration: Movimiento.largo,
        themeAnimationCurve: Movimiento.curva,
        builder: (context, child) {
          // La hora y la batería se ven sobre el papel, sin franja gris.
          final iconos = Theme.of(context).brightness == Brightness.dark ? Brightness.light : Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: iconos,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness: iconos,
              systemNavigationBarContrastEnforced: false,
            ),
            child: AvisoDeError(child: SinTecladoFantasma(child: child ?? const SizedBox())),
          );
        },
        home: const PantallaInicio(),
      ),
    );
  }
}
