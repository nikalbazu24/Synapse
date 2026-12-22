// Entrada solo para la prueba en el Android virtual: abre la app real y crea
// un recordatorio de cada tipo para dentro de poco. No va en la app publicada.
import 'package:synapse/main.dart' as app;
import 'package:synapse/modelos.dart';
import 'package:synapse/servicios/recordatorios.dart';

Future<void> main() async {
  await app.main();
  while (!app.almacen.listo) {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  await Future<void>.delayed(const Duration(seconds: 3));
  if (!app.almacen.notas.any((n) => n.titulo.startsWith('Prueba tipo'))) {
    final hora = DateTime.now().add(const Duration(seconds: 190));
    for (var i = 0; i < 3; i++) {
      app.almacen.guardarNota(Nota(
        id: app.almacen.nuevoId(),
        tipo: TipoNota.texto,
        titulo: 'Prueba tipo $i',
        espacioId: 'pie',
        recordatorio: hora.add(Duration(seconds: [0, 10, 75][i])),
        aviso: i,
      ));
    }
    await Future<void>.delayed(const Duration(seconds: 3));
  }
  final e = await Recordatorios.estado();
  final n = app.almacen.notas.where((n) => n.titulo.startsWith('Prueba tipo')).length;
  // ignore: avoid_print
  print('SYNAPSE_PRUEBA permiso=${e.permiso} exactas=${e.exactas} programados=${e.programados} guardadas=$n');
}
