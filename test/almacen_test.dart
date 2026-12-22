import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/almacen.dart';
import 'package:synapse/modelos.dart';
import 'package:synapse/servicios/recordatorios.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('synapse'));
  tearDown(() => dir.deleteSync(recursive: true));

  Future<Almacen> abrir() async {
    final a = Almacen(carpeta: dir);
    await a.cargar();
    return a;
  }

  Nota recordatorio(String id, [String titulo = 'Pagar la luz']) =>
      Nota(id: id, tipo: TipoNota.texto, titulo: titulo, recordatorio: DateTime(2030, 1, 2, 9), aviso: 2, repetir: 1);

  test('el número de cada aviso cabe en lo que Android acepta', () {
    final vistos = <int>{};
    for (var i = 0; i < 20000; i++) {
      final b = Recordatorios.idBase('nota$i');
      expect(b, greaterThanOrEqualTo(8));
      expect(b + 7, lessThanOrEqualTo(0x7fffffff));
      vistos.add(b);
    }
    expect(vistos.length, greaterThan(19990));
    // No puede cambiar entre versiones: si cambia, los avisos viejos quedan huérfanos.
    expect(Recordatorios.idBase('a'), ((0xe40c292c % 0x0ffffffe) + 1) * 8);
  });

  test('un recordatorio sigue ahí al cerrar y abrir la app', () async {
    final a = await abrir();
    a.guardarNota(recordatorio('r1'));
    await a.guardar();
    final n = (await abrir()).nota('r1')!;
    expect(n.recordatorio, DateTime(2030, 1, 2, 9));
    expect(n.aviso, 2);
    expect(n.repetir, 1);
  });

  test('muchos cambios seguidos no dañan el archivo', () async {
    final a = await abrir();
    for (var i = 0; i < 60; i++) {
      a.guardarNota(recordatorio('n$i', 'x' * ((i * 997) % 5000)));
      if (i % 7 == 0) await Future<void>.delayed(const Duration(milliseconds: 2));
      if (i.isOdd) a.borrarNota(a.nota('n$i')!);
    }
    await a.guardar();
    final b = await abrir();
    expect(b.notas.where((n) => n.id.startsWith('n') && n.recordatorio != null).length, 30);
  });

  test('si el archivo se daña se recupera el respaldo', () async {
    final a = await abrir();
    a.guardarNota(recordatorio('r1'));
    await a.guardar();
    a.guardarNota(recordatorio('r2'));
    await a.guardar();
    File('${dir.path}/synapse/indice.json').writeAsStringSync('{"notas": [{"id"');
    final b = await abrir();
    expect(b.nota('r1'), isNotNull);
    expect(dir.listSync(recursive: true).any((f) => f.path.contains('indice.danado')), isTrue);
  });

  test('una nota dañada no se lleva a las demás', () async {
    Directory('${dir.path}/synapse').createSync(recursive: true);
    File('${dir.path}/synapse/indice.json')
        .writeAsStringSync('{"espacios":[],"notas":[{"id":5},{"id":"buena","tipo":"texto","titulo":"Hola"}]}');
    final a = await abrir();
    expect(a.notas.map((n) => n.id), ['buena']);
  });

  test('un espacio con candado esconde el contenido del aviso', () async {
    final a = await abrir();
    final e = a.crearEspacio(nombre: 'Privado', conPin: true);
    final h = a.crearEspacio(nombre: 'Hijo', padreId: e.id);
    final n = recordatorio('r1')..espacioId = h.id;
    expect(a.datosAviso(n), ('Hijo', true));
    expect(a.datosAviso(recordatorio('r2')..espacioId = 'pie'), ('PIE', false));
    await a.guardar();
  });
}
