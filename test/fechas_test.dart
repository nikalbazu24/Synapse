import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/ia/fechas.dart';

void main() {
  // Domingo 20 de diciembre de 2026, 21:00.
  final ahora = DateTime(2026, 12, 20, 21, 0);

  test('mañana sin hora queda a las 08:30', () {
    final f = detectarFecha('Llamar a la profesora mañana', ahora)!;
    expect(f.fecha, DateTime(2026, 12, 21, 8, 30));
    expect(f.frase, 'mañana');
  });

  test('el jueves a las 10', () {
    final f = detectarFecha('Revisar avances el jueves a las 10', ahora)!;
    expect(f.fecha, DateTime(2026, 12, 24, 10, 0));
  });

  test('a las 6 de la tarde', () {
    final f = detectarFecha('Comprar regalo mañana a las 6 de la tarde', ahora)!;
    expect(f.fecha, DateTime(2026, 12, 21, 18, 0));
  });

  test('hora con dos puntos', () {
    final f = detectarFecha('Reunión el lunes 15:45', ahora)!;
    expect(f.fecha, DateTime(2026, 12, 21, 15, 45));
  });

  test('sin fecha no propone nada', () {
    expect(detectarFecha('Ideas para el taller de emociones', ahora), isNull);
  });

  test('"de la mañana" no se confunde con mañana', () {
    final f = detectarFecha('el viernes a las 9 de la mañana', ahora)!;
    expect(f.fecha, DateTime(2026, 12, 25, 9, 0));
  });

  test('fecha escrita en un papel: 24 de diciembre a las 10:30', () {
    final f = detectarFecha('Citación apoderados 24 de diciembre, 10:30 hrs. Sala 3', ahora)!;
    expect(f.fecha, DateTime(2026, 12, 24, 10, 30));
  });

  test('fecha con números: 05/01 a las 9', () {
    final f = detectarFecha('Control médico 05/01 a las 9', ahora)!;
    expect(f.fecha, DateTime(2027, 1, 5, 9, 0));
  });
}
