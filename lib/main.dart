import 'dart:async';

import 'package:flutter/material.dart';
import 'package:quick_actions/quick_actions.dart';

import 'ajustes.dart';
import 'almacen.dart';
import 'errores.dart';
import 'modelos.dart';
import 'pantallas/editor.dart';
import 'pantallas/inicio.dart';
import 'pantallas/voz.dart';
import 'tema.dart';

final ajustes = Ajustes();
final almacen = Almacen();
final navegador = GlobalKey<NavigatorState>();

Future<void> main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    Errores.instalar();
    await Future.wait([ajustes.cargar(), almacen.cargar()]);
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
  @override
  void initState() {
    super.initState();
    _accesosDirectos();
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
