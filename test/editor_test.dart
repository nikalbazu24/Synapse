import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:synapse/main.dart';
import 'package:synapse/modelos.dart';
import 'package:synapse/pantallas/editor.dart';
import 'package:synapse/widgets/teclado.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  testWidgets('una nota con recordatorio y sin texto no se borra al salir', (t) async {
    final n = Nota(id: 'solo-recordatorio', tipo: TipoNota.texto, recordatorio: DateTime(2030, 1, 2, 9));
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () => Navigator.of(c).push(MaterialPageRoute(builder: (_) => PantallaEditor(notaNueva: n))),
          child: const Text('abrir'),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.byTooltip('Guardar y volver'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(almacen.nota('solo-recordatorio')?.recordatorio, DateTime(2030, 1, 2, 9));
    expect(almacen.nota('solo-recordatorio')?.titulo, 'Recordatorio');
    await t.pump(const Duration(seconds: 6));
    t.takeException(); // Las letras de internet no se descargan en las pruebas.
  });

  testWidgets('lo que escribes se guarda sin tocar volver', (t) async {
    await t.pumpWidget(const MaterialApp(home: PantallaEditor()));
    await t.enterText(find.byType(TextField).first, 'Autoguardado de prueba');
    await t.pump(const Duration(seconds: 1));
    expect(almacen.notas.any((n) => n.titulo == 'Autoguardado de prueba'), isTrue);
    await t.pump(const Duration(seconds: 2));
    t.takeException();
  });

  testWidgets('al salir de la app a medio escribir, el aviso queda puesto y se corrige', (t) async {
    await t.pumpWidget(const MaterialApp(home: PantallaEditor()));
    Nota nota() => almacen.notas.firstWhere((n) => n.titulo.contains('las llaves'));
    void salirYVolver() {
      for (final e in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(e);
      }
    }

    await t.enterText(find.byType(TextField).first, 'recuérdame las llaves mañana');
    salirYVolver();
    expect(nota().recordatorio?.hour, 8);
    await t.enterText(find.byType(TextField).first, 'recuérdame las llaves mañana a las 19');
    salirYVolver();
    expect(nota().recordatorio?.hour, 19);
    await t.enterText(find.byType(TextField).first, 'las llaves');
    salirYVolver();
    expect(nota().recordatorio, isNull);
    await t.pump(const Duration(seconds: 2));
    t.takeException();
  });

  testWidgets('el espacio de un teclado que ya no está se ignora', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(400, 800);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (_, c) => SinTecladoFantasma(child: c!),
      home: const Scaffold(body: Align(alignment: Alignment.bottomCenter, child: TextField(key: Key('campo')))),
    ));
    double abajo() => t.getBottomLeft(find.byKey(const Key('campo'))).dy;
    await t.showKeyboard(find.byKey(const Key('campo')));
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pump();
    expect(abajo(), 500, reason: 'con el teclado abierto, el campo sube');
    FocusManager.instance.primaryFocus!.unfocus();
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect(abajo(), 800, reason: 'sin campo activo, la pantalla vuelve completa');
  });
}
