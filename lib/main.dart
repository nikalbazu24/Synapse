import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:quick_actions/quick_actions.dart';

import 'ajustes.dart';
import 'almacen.dart';
import 'errores.dart';
import 'modelos.dart';
import 'pantallas/desbloqueo.dart';
import 'pantallas/editor.dart';
import 'pantallas/foto.dart';
import 'pantallas/inicio.dart';
import 'pantallas/voz.dart';
import 'servicios/actualizador.dart';
import 'servicios/bloqueo.dart';
import 'servicios/recordatorios.dart';
import 'tema.dart';

final ajustes = Ajustes();
final almacen = Almacen();
final bloqueo = Bloqueo();
final actualizador = Actualizador();
final navegador = GlobalKey<NavigatorState>();

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    Errores.instalar();
    await Future.wait([ajustes.cargar(), almacen.cargar(), bloqueo.cargar(), Recordatorios.iniciar(), actualizador.cargar()]);
    runApp(const SynapseApp());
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
      WidgetsBinding.instance.addPostFrameCallback((_) => _abrirNota(inicial));
    }
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  /// Abre la nota de un recordatorio, pidiendo desbloqueo si hace falta.
  Future<void> _abrirNota(String id) async {
    final ctx = navegador.currentContext;
    final n = almacen.nota(id);
    if (ctx == null || n == null) return;
    if (!await asegurarAcceso(ctx, almacen.espacio(n.espacioId))) return;
    navegador.currentState?.push(MaterialPageRoute(builder: (_) => PantallaEditor(nota: n)));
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
          case 'foto':
            nav.push(MaterialPageRoute(builder: (_) => const PantallaFoto()));
          case 'lista':
            nav.push(MaterialPageRoute(builder: (_) => PantallaEditor(tipoNuevo: TipoNota.lista)));
          default:
            nav.push(MaterialPageRoute(builder: (_) => PantallaEditor(tipoNuevo: TipoNota.texto)));
        }
      });
      qa.setShortcutItems(const [
        ShortcutItem(type: 'texto', localizedTitle: 'Nota de texto'),
        ShortcutItem(type: 'voz', localizedTitle: 'Nota de voz'),
        ShortcutItem(type: 'lista', localizedTitle: 'Lista rápida'),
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
        builder: (context, child) => AvisoDeError(child: child ?? const SizedBox()),
        home: const PantallaInicio(),
      ),
    );
  }
}
