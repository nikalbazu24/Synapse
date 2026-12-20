import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/ia/clasificador.dart';

void main() {
  final espacios = [
    const PerfilEspacio(
      id: 'pie',
      nombre: 'PIE',
      palabrasClave: ['estudiante', 'evaluación', 'apoderado', 'profesora', 'curso', 'informe', 'diagnóstico'],
    ),
    const PerfilEspacio(
      id: 'familia',
      nombre: 'Familia',
      palabrasClave: ['compras', 'supermercado', 'leche', 'pan', 'cumpleaños', 'casa'],
    ),
    const PerfilEspacio(
      id: 'apps',
      nombre: 'Apps',
      palabrasClave: ['aplicación', 'código', 'diseño', 'pantalla', 'botón', 'versión', 'github'],
    ),
  ];
  final c = Clasificador();

  test('una nota del colegio va a PIE', () {
    final s = c.sugerir('Enviar el informe de evaluación del estudiante a la profesora jefe', espacios);
    expect(s.espacioId, 'pie');
  });

  test('una lista de compras va a Familia', () {
    final s = c.sugerir('Comprar leche, pan y fruta en el supermercado', espacios);
    expect(s.espacioId, 'familia');
  });

  test('una idea de diseño va a Apps', () {
    final s = c.sugerir('Cambiar el diseño del botón en la pantalla principal de la aplicación', espacios);
    expect(s.espacioId, 'apps');
  });

  test('aprende de las notas que ya están en un espacio', () {
    final conNotas = [
      ...espacios,
      const PerfilEspacio(id: 'viajes', nombre: 'Viajes', textos: [
        'Pasajes a Valdivia para enero',
        'Reservar cabaña en Valdivia',
      ]),
    ];
    final s = c.sugerir('Ver horarios del bus a Valdivia', conNotas);
    expect(s.espacioId, 'viajes');
  });

  test('si no encaja en ningún espacio, propone un tema nuevo', () {
    final s = c.sugerir('Rutina de guitarra: practicar acordes de guitarra y escalas', espacios);
    expect(s.espacioId, isNull);
    expect(s.temaPropuesto, 'Guitarra');
  });

  test('raíces en español', () {
    expect(Clasificador.raiz('evaluaciones'), Clasificador.raiz('evaluacion'));
    expect(Clasificador.raiz('compras'), Clasificador.raiz('comprar'));
  });
}
