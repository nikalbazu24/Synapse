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

  test('nota rápida que es recordatorio', () {
    final r = detectarRecordatorio('Recuérdame pagar la luz mañana a las 9', ahora);
    expect(r.esRecordatorio, isTrue);
    expect(r.titulo, 'Pagar la luz');
    expect(r.fecha!.fecha, DateTime(2027 - 1, 12, 21, 9, 0));
    expect(r.aviso, 0);
  });

  test('alarma para despertar', () {
    final r = detectarRecordatorio('Alarma mañana a las 6:45 para ir al colegio', ahora);
    expect(r.aviso, 2);
    expect(r.esRecordatorio, isTrue);
    expect(r.fecha!.fecha, DateTime(2026, 12, 21, 6, 45));
  });

  test('una idea sin fecha no es recordatorio', () {
    final r = detectarRecordatorio('Ideas para el taller de emociones', ahora);
    expect(r.esRecordatorio, isFalse);
  });

  test('cita importante es alerta', () {
    final r = detectarRecordatorio('Cita importante con el apoderado el jueves a las 10', ahora);
    expect(r.aviso, 1);
    expect(r.esRecordatorio, isTrue);
  });

  test('tiempos relativos', () {
    final m = detectarRecordatorio('recuérdame sacar la ropa en 10 minutos', ahora);
    expect(m.fecha!.fecha, DateTime(2026, 12, 20, 21, 10));
    expect(m.titulo, 'Sacar la ropa');
    expect(m.esRecordatorio, isTrue);
    expect(detectarFecha('llamar en media hora', ahora)!.fecha, DateTime(2026, 12, 20, 21, 30));
    expect(detectarFecha('apagar el horno en una hora y media', ahora)!.fecha, DateTime(2026, 12, 20, 22, 30));
    expect(detectarFecha('salir dentro de 2 horas', ahora)!.fecha, DateTime(2026, 12, 20, 23));
  });

  test('horas con am y pm', () {
    expect(detectarFecha('cena mañana a las 9 pm', ahora)!.fecha, DateTime(2026, 12, 21, 21));
    expect(detectarFecha('cita mañana 3:30 p.m.', ahora)!.fecha, DateTime(2026, 12, 21, 15, 30));
    expect(detectarFecha('bus mañana a las 5 am', ahora)!.fecha, DateTime(2026, 12, 21, 5));
    expect(detectarRecordatorio('recordar cena mañana a las 9 pm', ahora).titulo, 'Cena');
  });

  test('hoy a una hora que ya pasó en la mañana es de la noche', () {
    final diez = DateTime(2026, 12, 22, 10, 19);
    expect(detectarFecha('cena hoy a las 8', diez)!.fecha, DateTime(2026, 12, 22, 20));
    expect(detectarFecha('comprar pan hoy', diez)!.fecha, DateTime(2026, 12, 22, 11, 19));
  });
}
