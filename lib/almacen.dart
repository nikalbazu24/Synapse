import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'ia/clasificador.dart';
import 'modelos.dart';
import 'servicios/recordatorios.dart';

/// Guarda notas y espacios en el teléfono. Sin nube.
///
/// Todo vive en un índice JSON y, además, cada nota se copia como archivo
/// Markdown en la carpeta "notas", para que nunca queden encerradas en la app.
class Almacen extends ChangeNotifier {
  /// [carpeta] solo se usa en las pruebas; en el teléfono es la carpeta privada de la app.
  Almacen({Directory? carpeta}) : _carpeta = carpeta;
  final Directory? _carpeta;

  final List<Nota> notas = [];
  final List<Espacio> espacios = [];
  final Clasificador clasificador = Clasificador();
  Directory? _dir;
  bool listo = false;

  /// Todo se leyó completo. Si algo vino dañado no se borra ningún archivo.
  bool _lecturaLimpia = true;

  String? get rutaFotos => _dir == null ? null : '${_dir!.path}/fotos';

  Future<void> cargar() async {
    try {
      final base = _carpeta ?? await getApplicationDocumentsDirectory();
      _dir = Directory('${base.path}/synapse');
      await Directory('${_dir!.path}/notas').create(recursive: true);
      final indice = File('${_dir!.path}/indice.json');
      final respaldo = File('${_dir!.path}/indice.respaldo.json');
      final habia = await indice.exists() || await respaldo.exists();
      if (!await _leer(indice)) {
        // Nunca se pisa un archivo que no se pudo leer: queda aparte para rescatarlo.
        if (await indice.exists()) {
          await indice.rename('${_dir!.path}/indice.danado-${DateTime.now().millisecondsSinceEpoch}.json');
        }
        if (!await _leer(respaldo)) {
          if (habia) _lecturaLimpia = false;
          _sembrar();
        }
        await guardar();
      }
    } catch (e, s) {
      _lecturaLimpia = false;
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s, library: 'almacén', context: ErrorDescription('Al abrir las notas')));
      if (espacios.isEmpty && notas.isEmpty) _sembrar();
    }
    listo = true;
    notifyListeners();
  }

  /// Lee un índice. Una nota dañada se salta sin perder las demás.
  Future<bool> _leer(File f) async {
    if (!await f.exists()) return false;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      final es = <Espacio>[];
      final ns = <Nota>[];
      void cada(String clave, void Function(Map<String, dynamic>) leer) {
        for (final e in j[clave] as List? ?? []) {
          try {
            leer(Map<String, dynamic>.from(e as Map));
          } catch (_) {
            _lecturaLimpia = false;
          }
        }
      }

      cada('espacios', (m) => es.add(Espacio.fromJson(m)));
      cada('notas', (m) => ns.add(Nota.fromJson(m)));
      if (!_lecturaLimpia) await f.copy('${_dir!.path}/indice.danado-${DateTime.now().millisecondsSinceEpoch}.json');
      espacios.addAll(es);
      notas.addAll(ns);
      return true;
    } catch (_) {
      _lecturaLimpia = false;
      return false;
    }
  }

  /// Borra audios y fotos que ya no pertenecen a ninguna nota (de hace más de un día).
  Future<void> limpiarArchivos() async {
    final d = _dir;
    if (d == null || !_lecturaLimpia) return;
    try {
      final usados = {for (final n in notas) for (final b in n.bloques) if (b.archivo != null) b.archivo!};
      final limite = DateTime.now().subtract(const Duration(days: 1));
      for (final sub in ['audio', 'fotos']) {
        final c = Directory('${d.path}/$sub');
        if (!await c.exists()) continue;
        await for (final f in c.list()) {
          if (f is! File || usados.contains(f.uri.pathSegments.last)) continue;
          if ((await f.lastModified()).isBefore(limite)) await f.delete();
        }
      }
    } catch (e) {
      debugPrint('No se pudo limpiar: $e');
    }
  }

  /// Espacios y notas de ejemplo la primera vez que abres la app.
  void _sembrar() {
    espacios.addAll([
      Espacio(id: 'pie', nombre: 'PIE', color: 0, icono: 4, cubierta: Cubierta.lineas, orden: 0, palabrasClave: [
        'estudiante', 'alumno', 'alumna', 'evaluación', 'apoderado', 'profesora', 'profesor',
        'curso', 'informe', 'diagnóstico', 'seguimiento', 'colegio', 'reunión', 'PIE', 'clase',
      ]),
      Espacio(id: 'apps', nombre: 'Apps', color: 1, icono: 5, cubierta: Cubierta.puntos, orden: 1, palabrasClave: [
        'aplicación', 'app', 'código', 'diseño', 'pantalla', 'botón', 'versión', 'github', 'widget', 'idea',
      ]),
      Espacio(id: 'familia', nombre: 'Familia', color: 3, icono: 3, cubierta: Cubierta.cuadros, orden: 2, palabrasClave: [
        'compras', 'supermercado', 'casa', 'hijo', 'hija', 'cumpleaños', 'leche', 'pan', 'médico', 'vacaciones',
      ]),
    ]);
    notas.addAll([
      Nota(
        id: _nuevoId(),
        tipo: TipoNota.texto,
        titulo: 'Bienvenido a Synapse',
        cuerpo: 'Escribe o dicta una nota y Sinapsis, la IA de la app, la guardará en el espacio que corresponda. '
            'Si no encuentra uno, te preguntará si quieres crear un espacio nuevo con ese tema.\n\n'
            'Todo se guarda en tu teléfono, sin internet.',
        espacioId: 'apps',
        fijada: true,
      ),
      Nota(
        id: _nuevoId(),
        tipo: TipoNota.lista,
        titulo: 'Compras de la semana',
        espacioId: 'familia',
        fijada: true,
        items: [ItemLista(texto: 'Pan', hecho: true), ItemLista(texto: 'Leche'), ItemLista(texto: 'Fruta')],
      ),
      Nota(
        id: _nuevoId(),
        tipo: TipoNota.texto,
        titulo: 'Formato y bloques',
        espacioId: 'apps',
        bloques: [
          Bloque.texto('# Así se ve el formato\nPuedes usar **negrita**, _cursiva_, ++subrayado++ y ==resaltador==.\n- Las viñetas empiezan con un guion'),
          Bloque.casillas([ItemLista(texto: 'Probar el dictado dentro de la nota'), ItemLista(texto: 'Agregar un dibujo')]),
        ],
      ),
    ]);
  }

  static int _contador = 0;
  static String _nuevoId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${(_contador++).toRadixString(36)}';

  String nuevoId() => _nuevoId();

  /// Carpeta donde se guardan las fotos de las notas.
  Future<String> carpetaFotos() async {
    final base = _dir?.path ?? '${(await getApplicationDocumentsDirectory()).path}/synapse';
    final f = Directory('$base/fotos');
    if (!await f.exists()) await f.create(recursive: true);
    return f.path;
  }

  /// Carpeta donde se guardan los audios de las notas.
  Future<String> carpetaAudio() async {
    var d = _dir;
    if (d == null) {
      final base = await getApplicationDocumentsDirectory();
      d = Directory('${base.path}/synapse');
    }
    final a = Directory('${d.path}/audio');
    if (!await a.exists()) await a.create(recursive: true);
    return a.path;
  }

  Nota? nota(String id) {
    for (final n in notas) {
      if (n.id == id) return n;
    }
    return null;
  }

  Espacio? espacio(String? id) {
    if (id == null) return null;
    for (final e in espacios) {
      if (e.id == id) return e;
    }
    return null;
  }

  List<Espacio> get raices =>
      espacios.where((e) => e.padreId == null).toList()..sort((a, b) => a.orden.compareTo(b.orden));

  List<Espacio> hijos(String id) =>
      espacios.where((e) => e.padreId == id).toList()..sort((a, b) => a.orden.compareTo(b.orden));

  /// Notas de un espacio y de los espacios que tiene dentro.
  List<Nota> notasDe(String id, {bool incluirHijos = true}) {
    final ids = <String>{id};
    if (incluirHijos) {
      var agregados = true;
      while (agregados) {
        agregados = false;
        for (final e in espacios) {
          if (e.padreId != null && ids.contains(e.padreId) && ids.add(e.id)) agregados = true;
        }
      }
    }
    return notas.where((n) => ids.contains(n.espacioId)).toList();
  }

  List<Nota> get sinOrdenar => notas.where((n) => n.espacioId == null).toList();

  List<Nota> get recientes => [...notas]..sort((a, b) => b.editada.compareTo(a.editada));

  List<Nota> buscar(String q) {
    final t = Clasificador.quitarTildes(q.toLowerCase().trim());
    if (t.isEmpty) return recientes;
    return recientes
        .where((n) => Clasificador.quitarTildes(n.textoCompleto.toLowerCase()).contains(t))
        .toList();
  }

  /// Pregunta a la IA dónde va una nota.
  Sugerencia sugerirPara(Nota n) {
    final perfiles = espacios
        .map((e) => PerfilEspacio(
              id: e.id,
              nombre: e.nombre,
              palabrasClave: e.palabrasClave,
              textos: notas
                  .where((x) => x.espacioId == e.id && x.id != n.id)
                  .map((x) => x.textoCompleto)
                  .toList(),
            ))
        .toList();
    // El título cuenta doble: suele decir de qué trata la nota.
    final texto = '${n.titulo}\n${n.titulo}\n${n.cuerpo}\n${n.items.map((i) => i.texto).join('\n')}';
    return clasificador.sugerir(texto, perfiles);
  }

  void guardarNota(Nota n) {
    n.editada = DateTime.now();
    final i = notas.indexWhere((x) => x.id == n.id);
    if (i == -1) {
      notas.add(n);
    } else {
      notas[i] = n;
    }
    notifyListeners();
    guardar();
    _escribirMarkdown(n);
    _avisar(n);
  }

  /// El nombre del espacio y si alguno de sus niveles tiene candado.
  (String?, bool) datosAviso(Nota n) {
    var e = espacio(n.espacioId);
    final nombre = e?.nombre;
    var vueltas = 0;
    while (e != null && vueltas++ < 20) {
      if (e.conPin) return (nombre, true);
      e = espacio(e.padreId);
    }
    return (nombre, false);
  }

  void _avisar(Nota n) {
    final (nombre, privada) = datosAviso(n);
    Recordatorios.programar(n, espacio: nombre, privada: privada);
  }

  void borrarNota(Nota n) {
    notas.removeWhere((x) => x.id == n.id);
    Recordatorios.cancelar(n);
    notifyListeners();
    guardar();
    final d = _dir;
    if (d != null) {
      final f = File('${d.path}/notas/${n.id}.md');
      f.exists().then((existe) {
        if (existe) f.delete();
      });
    }
  }

  void restaurarNota(Nota n) => guardarNota(n);

  Espacio crearEspacio({
    required String nombre,
    int color = 0,
    int icono = 0,
    Cubierta cubierta = Cubierta.puntos,
    String? padreId,
    List<String> palabrasClave = const [],
    bool conPin = false,
  }) {
    final e = Espacio(
      id: _nuevoId(),
      nombre: nombre.trim().isEmpty ? 'Nuevo espacio' : nombre.trim(),
      color: color,
      icono: icono,
      cubierta: cubierta,
      padreId: padreId,
      palabrasClave: [...palabrasClave],
      conPin: conPin,
      orden: espacios.length,
    );
    espacios.add(e);
    notifyListeners();
    guardar();
    return e;
  }

  void actualizarEspacio(Espacio e) {
    notifyListeners();
    guardar();
    // El aviso muestra el nombre del espacio, o lo esconde si ahora tiene candado.
    for (final n in notasDe(e.id)) {
      if (n.recordatorio != null) _avisar(n);
    }
  }

  /// Mueve un espacio dentro de otro (o a la raíz con null). Evita ciclos.
  bool moverDentro(String id, String? padreId) {
    if (id == padreId) return false;
    var p = padreId;
    while (p != null) {
      if (p == id) return false;
      p = espacio(p)?.padreId;
    }
    espacio(id)?.padreId = padreId;
    notifyListeners();
    guardar();
    return true;
  }

  void reordenar(List<Espacio> lista) {
    for (var i = 0; i < lista.length; i++) {
      lista[i].orden = i;
    }
    notifyListeners();
    guardar();
  }

  void borrarEspacio(Espacio e) {
    for (final n in notas) {
      if (n.espacioId == e.id) n.espacioId = e.padreId;
    }
    for (final h in espacios) {
      if (h.padreId == e.id) h.padreId = e.padreId;
    }
    espacios.removeWhere((x) => x.id == e.id);
    notifyListeners();
    guardar();
  }

  Future<void>? _guardando;
  bool _otraVez = false;

  /// Guarda de a uno: si llega otro cambio mientras se escribe, se vuelve a
  /// guardar al terminar. Dos escrituras a la vez podían dañar el archivo.
  Future<void> guardar() {
    if (_guardando != null) {
      _otraVez = true;
      return _guardando!;
    }
    return _guardando = _guardarTodo().whenComplete(() => _guardando = null);
  }

  Future<void> _guardarTodo() async {
    do {
      _otraVez = false;
      await _escribir();
    } while (_otraVez);
  }

  Future<void> _escribir() async {
    final d = _dir;
    if (d == null) return;
    try {
      final datos = jsonEncode({
        'version': 1,
        'espacios': espacios.map((e) => e.toJson()).toList(),
        'notas': notas.map((n) => n.toJson()).toList(),
      });
      final tmp = File('${d.path}/indice.tmp');
      await tmp.writeAsString(datos, flush: true);
      // La versión anterior queda de respaldo por si algo falla.
      final indice = File('${d.path}/indice.json');
      if (await indice.exists()) await indice.rename('${d.path}/indice.respaldo.json');
      await tmp.rename(indice.path);
    } catch (e, s) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s, library: 'almacén', context: ErrorDescription('Al guardar las notas')));
    }
  }

  Future<void> _escribirMarkdown(Nota n) async {
    final d = _dir;
    if (d == null) return;
    try {
      await File('${d.path}/notas/${n.id}.md').writeAsString(n.aMarkdown(espacio(n.espacioId)?.nombre));
    } catch (_) {}
  }
}
