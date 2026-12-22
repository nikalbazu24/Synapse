import 'dart:math';

/// Lo que la IA de Synapse ("Sinapsis") propone para una nota.
class Sugerencia {
  const Sugerencia({
    required this.espacioId,
    required this.confianza,
    required this.temaPropuesto,
    required this.palabras,
  });

  /// El espacio donde encaja, o null si ninguno encaja.
  final String? espacioId;

  /// De 0 a 1.
  final double confianza;

  /// Nombre propuesto para un espacio nuevo, a partir del tema de la nota.
  final String temaPropuesto;

  /// Palabras importantes de la nota (en su forma original).
  final List<String> palabras;

  bool get encontro => espacioId != null;
}

/// Lo que la IA sabe de un espacio: su nombre, sus palabras clave y el texto de sus notas.
class PerfilEspacio {
  const PerfilEspacio({
    required this.id,
    required this.nombre,
    this.palabrasClave = const [],
    this.textos = const [],
  });

  final String id;
  final String nombre;
  final List<String> palabrasClave;
  final List<String> textos;
}

/// Clasificador local: funciona sin internet y no envía nada fuera del teléfono.
///
/// Convierte cada texto en raíces de palabras en español, compara la nota con
/// cada espacio (TF-IDF y similitud de coseno) y aprende de las notas que ya
/// viven en cada espacio.
class Clasificador {
  Clasificador({this.umbral = 0.10, this.margen = 1.15});

  /// Puntaje mínimo para decir que una nota pertenece a un espacio.
  final double umbral;

  /// Cuánto debe ganarle el mejor espacio al segundo para no dudar.
  final double margen;

  Sugerencia sugerir(String texto, List<PerfilEspacio> espacios) {
    final tokens = tokenizar(texto);
    final palabras = palabrasImportantes(texto);
    final tema = temaDe(palabras);
    if (tokens.isEmpty || espacios.isEmpty) {
      return Sugerencia(espacioId: null, confianza: 0, temaPropuesto: tema, palabras: palabras);
    }

    // Perfil de cada espacio: palabras clave y nombre pesan más que las notas.
    final perfiles = <String, Map<String, double>>{};
    for (final e in espacios) {
      final m = <String, double>{};
      for (final r in tokenizar(e.nombre)) {
        m[r] = (m[r] ?? 0) + 4;
      }
      for (final c in e.palabrasClave) {
        for (final r in tokenizar(c)) {
          m[r] = (m[r] ?? 0) + 3;
        }
      }
      for (final t in e.textos) {
        for (final r in tokenizar(t)) {
          m[r] = (m[r] ?? 0) + 1;
        }
      }
      perfiles[e.id] = m;
    }

    // IDF: una palabra que aparece en todos los espacios no ayuda a distinguir.
    final idf = <String, double>{};
    final n = espacios.length;
    final todas = <String>{for (final m in perfiles.values) ...m.keys, ...tokens};
    for (final w in todas) {
      final df = perfiles.values.where((m) => m.containsKey(w)).length;
      idf[w] = log((n + 1) / (df + 1)) + 1;
    }

    final notaVec = <String, double>{};
    for (final r in tokens) {
      notaVec[r] = (notaVec[r] ?? 0) + 1;
    }
    _pesar(notaVec, idf);

    final puntajes = <String, double>{};
    for (final e in espacios) {
      final v = Map<String, double>.from(perfiles[e.id]!);
      _pesar(v, idf);
      var s = _coseno(notaVec, v);
      // Si la nota menciona el nombre del espacio, es una pista muy fuerte.
      final raicesNombre = tokenizar(e.nombre).toSet();
      if (raicesNombre.isNotEmpty && raicesNombre.every(tokens.contains)) {
        s += 0.35;
      }
      puntajes[e.id] = s;
    }

    final orden = puntajes.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final mejor = orden.first;
    final segundo = orden.length > 1 ? orden[1].value : 0.0;
    final claro = mejor.value >= umbral && (segundo == 0 || mejor.value >= segundo * margen);
    return Sugerencia(
      espacioId: claro ? mejor.key : null,
      confianza: mejor.value.clamp(0.0, 1.0).toDouble(),
      temaPropuesto: tema,
      palabras: palabras,
    );
  }

  void _pesar(Map<String, double> v, Map<String, double> idf) {
    for (final k in v.keys.toList()) {
      v[k] = (1 + log(v[k]!)) * (idf[k] ?? 1);
    }
  }

  double _coseno(Map<String, double> a, Map<String, double> b) {
    var punto = 0.0;
    for (final e in a.entries) {
      final o = b[e.key];
      if (o != null) punto += e.value * o;
    }
    if (punto == 0) return 0;
    double norma(Map<String, double> m) => sqrt(m.values.fold(0.0, (s, x) => s + x * x));
    return punto / (norma(a) * norma(b));
  }

  /// Palabras que más dicen de qué trata la nota, en su forma original.
  static List<String> palabrasImportantes(String texto, {int max = 5}) {
    final cuenta = <String, int>{};
    final forma = <String, String>{};
    final primera = <String, int>{};
    var i = 0;
    for (final cruda in _palabras(texto)) {
      final limpia = quitarTildes(cruda.toLowerCase());
      if (limpia.length < 4 || stopwords.contains(limpia)) {
        i++;
        continue;
      }
      final r = raiz(limpia);
      cuenta[r] = (cuenta[r] ?? 0) + 1;
      forma.putIfAbsent(r, () => cruda);
      primera.putIfAbsent(r, () => i);
      i++;
    }
    final claves = cuenta.keys.toList()
      ..sort((a, b) {
        // Más repetida primero; si empatan, la más larga y luego la que aparece antes.
        final c = cuenta[b]!.compareTo(cuenta[a]!);
        if (c != 0) return c;
        final l = forma[b]!.length.compareTo(forma[a]!.length);
        if (l != 0) return l;
        return primera[a]!.compareTo(primera[b]!);
      });
    return claves.take(max).map((k) => forma[k]!).toList();
  }

  /// Nombre corto para un espacio nuevo.
  static String temaDe(List<String> palabras) {
    if (palabras.isEmpty) return 'Ideas sueltas';
    final p = palabras.first.toLowerCase();
    return p[0].toUpperCase() + p.substring(1);
  }

  static Iterable<String> _palabras(String texto) =>
      RegExp(r"[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]+").allMatches(texto).map((m) => m.group(0)!);

  /// Texto → raíces sin palabras vacías.
  /// Recuerda los textos ya analizados: la IA los vuelve a mirar en cada pausa al escribir.
  static List<String> tokenizar(String texto) {
    final previo = _memoria.remove(texto);
    if (previo != null) return _memoria[texto] = previo;
    if (_memoria.length >= 400) _memoria.remove(_memoria.keys.first);
    return _memoria[texto] = _tokenizar(texto);
  }

  static final _memoria = <String, List<String>>{};

  static List<String> _tokenizar(String texto) {
    final out = <String>[];
    for (final p in _palabras(texto)) {
      final w = quitarTildes(p.toLowerCase());
      if (w.length < 3 || stopwords.contains(w)) continue;
      out.add(raiz(w));
    }
    return out;
  }

  static String quitarTildes(String s) => s
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ü', 'u')
      .replaceAll('ñ', 'n');

  /// Raíz aproximada en español (versión liviana del algoritmo de Porter).
  static String raiz(String w) {
    const sufijos = [
      'amientos', 'imientos', 'amiento', 'imiento', 'aciones', 'iciones',
      'mente', 'acion', 'icion', 'ciones', 'cion', 'idades', 'idad',
      'ables', 'ibles', 'able', 'ible', 'istas', 'ista', 'osos', 'osas',
      'oso', 'osa', 'ados', 'adas', 'idos', 'idas', 'ando', 'iendo',
      'ado', 'ada', 'ido', 'ida', 'ar', 'er', 'ir', 'es', 'os', 'as',
      'o', 'a', 'e', 's',
    ];
    for (final s in sufijos) {
      if (w.length - s.length >= 3 && w.endsWith(s)) {
        return w.substring(0, w.length - s.length);
      }
    }
    return w;
  }

  static const stopwords = <String>{
    'a', 'al', 'algo', 'algun', 'alguna', 'algunas', 'alguno', 'algunos', 'ante', 'antes',
    'aqui', 'asi', 'aun', 'bien', 'cada', 'como', 'con', 'contra', 'cual', 'cuales', 'cuando',
    'cuanto', 'de', 'del', 'desde', 'donde', 'dos', 'el', 'ella', 'ellas', 'ello', 'ellos',
    'en', 'entre', 'era', 'eran', 'eres', 'es', 'esa', 'esas', 'ese', 'eso', 'esos', 'esta',
    'estaba', 'estan', 'estar', 'estas', 'este', 'esto', 'estos', 'estoy', 'fue', 'fueron',
    'ha', 'habia', 'han', 'hasta', 'hay', 'haber', 'hace', 'hacer', 'hacia', 'he', 'la', 'las',
    'le', 'les', 'lo', 'los', 'mas', 'me', 'mi', 'mis', 'mucho', 'muy', 'nada', 'ni', 'no',
    'nos', 'nosotros', 'nuestra', 'nuestro', 'o', 'otra', 'otro', 'otros', 'para', 'pero',
    'poco', 'por', 'porque', 'pues', 'que', 'quien', 'se', 'sea', 'ser', 'si', 'sin', 'sobre',
    'solo', 'son', 'su', 'sus', 'tambien', 'tan', 'tanto', 'te', 'tengo', 'tiene', 'tienen',
    'todo', 'todos', 'tu', 'tus', 'un', 'una', 'unas', 'uno', 'unos', 'usted', 'ustedes', 'va',
    'van', 'vez', 'y', 'ya', 'yo', 'hoy', 'manana', 'ayer', 'luego', 'despues', 'tener',
    'poder', 'puede', 'debo', 'debe', 'queda', 'quiero', 'necesito', 'recordar', 'acordarme',
    'acuerdate', 'nota', 'cosa', 'cosas', 'favor', 'ahora', 'entonces', 'vamos', 'voy', 'bueno',
    'cierto', 'casi', 'siempre', 'nunca', 'mientras', 'segun', 'semana', 'dia', 'dias', 'lunes',
    'martes', 'miercoles', 'jueves', 'viernes', 'sabado', 'domingo', 'enviar', 'revisar',
    'recuerdame', 'recordarme', 'recordatorio', 'avisame', 'alarma', 'despiertame', 'minuto', 'minutos',
    'hora', 'horas', 'tarde', 'noche', 'pasado', 'olvidar', 'olvides', 'urgente', 'importante',
  };
}
