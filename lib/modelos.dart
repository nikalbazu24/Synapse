import 'package:flutter/material.dart';

/// Tipo de nota.
enum TipoNota { texto, lista, voz }

/// Dibujo de la cubierta de un espacio.
enum Cubierta { liso, puntos, lineas, cuadros }

/// Un elemento de una lista con casillas.
class ItemLista {
  ItemLista({required this.texto, this.hecho = false});

  String texto;
  bool hecho;

  Map<String, dynamic> toJson() => {'t': texto, 'h': hecho};

  factory ItemLista.fromJson(Map<String, dynamic> j) =>
      ItemLista(texto: j['t'] as String? ?? '', hecho: j['h'] as bool? ?? false);
}

/// Tipo de bloque dentro de una nota.
enum TipoBloque { texto, casillas, audio, dibujo, imagen }

/// Un trazo de dibujo. Los puntos van de 0 a 1 para verse igual en cualquier pantalla.
class Trazo {
  Trazo({required this.color, required this.grosor, List<Offset>? puntos}) : puntos = puntos ?? [];

  int color;
  double grosor;
  final List<Offset> puntos;

  Map<String, dynamic> toJson() => {
        'c': color,
        'g': grosor,
        'p': [for (final o in puntos) ...[double.parse(o.dx.toStringAsFixed(4)), double.parse(o.dy.toStringAsFixed(4))]],
      };

  factory Trazo.fromJson(Map<String, dynamic> j) {
    final p = (j['p'] as List? ?? []).map((e) => (e as num).toDouble()).toList();
    return Trazo(
      color: j['c'] as int? ?? 0xFF16161D,
      grosor: (j['g'] as num? ?? 3).toDouble(),
      puntos: [for (var i = 0; i + 1 < p.length; i += 2) Offset(p[i], p[i + 1])],
    );
  }
}

/// Un bloque de una nota: texto con formato, casillas, audio o dibujo.
class Bloque {
  Bloque({
    required this.tipo,
    this.texto = '',
    List<ItemLista>? items,
    this.archivo,
    this.duracionMs = 0,
    List<Trazo>? trazos,
  })  : items = items ?? [],
        trazos = trazos ?? [];

  Bloque.texto([String t = '']) : this(tipo: TipoBloque.texto, texto: t);
  Bloque.casillas([List<ItemLista>? i]) : this(tipo: TipoBloque.casillas, items: i ?? [ItemLista(texto: '')]);

  TipoBloque tipo;

  /// Texto en Markdown: **negrita**, _cursiva_, ++subrayado++, ==resaltado==, # título, - viñeta.
  String texto;
  List<ItemLista> items;

  /// Nombre del archivo (audio o foto) dentro de su carpeta.
  String? archivo;
  int duracionMs;
  List<Trazo> trazos;

  bool get estaVacio => switch (tipo) {
        TipoBloque.texto => texto.trim().isEmpty,
        TipoBloque.casillas => items.every((i) => i.texto.trim().isEmpty),
        TipoBloque.audio || TipoBloque.imagen => archivo == null,
        TipoBloque.dibujo => trazos.isEmpty,
      };

  Map<String, dynamic> toJson() => {
        'tipo': tipo.name,
        if (texto.isNotEmpty) 'texto': texto,
        if (items.isNotEmpty) 'items': items.map((i) => i.toJson()).toList(),
        if (archivo != null) 'archivo': archivo,
        if (duracionMs > 0) 'ms': duracionMs,
        if (trazos.isNotEmpty) 'trazos': trazos.map((t) => t.toJson()).toList(),
      };

  factory Bloque.fromJson(Map<String, dynamic> j) => Bloque(
        tipo: TipoBloque.values.firstWhere((t) => t.name == j['tipo'], orElse: () => TipoBloque.texto),
        texto: j['texto'] as String? ?? '',
        items: (j['items'] as List? ?? []).map((e) => ItemLista.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
        archivo: j['archivo'] as String?,
        duracionMs: j['ms'] as int? ?? 0,
        trazos: (j['trazos'] as List? ?? []).map((e) => Trazo.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      );
}

/// Quita las marcas de formato para mostrar o buscar el texto limpio.
String sinFormato(String t) => t
    .replaceAllMapped(RegExp(r'\*\*(.+?)\*\*'), (m) => m.group(1)!)
    .replaceAllMapped(RegExp(r'\+\+(.+?)\+\+'), (m) => m.group(1)!)
    .replaceAllMapped(RegExp(r'==(.+?)=='), (m) => m.group(1)!)
    .replaceAllMapped(RegExp(r'(?<![A-Za-z0-9])_(.+?)_(?![A-Za-z0-9])'), (m) => m.group(1)!)
    .replaceAll(RegExp(r'^#{1,3} ', multiLine: true), '')
    .replaceAll(RegExp(r'^- ', multiLine: true), '• ');

/// Una nota, hecha de bloques.
class Nota {
  Nota({
    required this.id,
    required this.tipo,
    this.titulo = '',
    String cuerpo = '',
    this.espacioId,
    List<String>? etiquetas,
    List<ItemLista>? items,
    List<Bloque>? bloques,
    this.fijada = false,
    this.recordatorio,
    this.repetir = 0,
    this.aviso = 0,
    this.hecho = false,
    DateTime? creada,
    DateTime? editada,
  })  : etiquetas = etiquetas ?? [],
        bloques = bloques ??
            [
              if (cuerpo.isNotEmpty || (items == null || items.isEmpty)) Bloque.texto(cuerpo),
              if (items != null && items.isNotEmpty) Bloque.casillas(items),
            ],
        creada = creada ?? DateTime.now(),
        editada = editada ?? DateTime.now();

  final String id;
  TipoNota tipo;
  String titulo;
  String? espacioId;
  List<String> etiquetas;
  List<Bloque> bloques;
  bool fijada;

  /// Fecha y hora del recordatorio, si tiene.
  DateTime? recordatorio;

  /// 0 una vez, 1 cada día, 2 días hábiles, 3 cada semana.
  int repetir;

  /// Tipo de aviso: 0 notificación, 1 alerta, 2 alarma.
  int aviso;

  /// El recordatorio ya se cumplió.
  bool hecho;
  DateTime creada;
  DateTime editada;

  /// Todo el texto de los bloques de texto, sin marcas de formato.
  String get cuerpo => bloques
      .where((b) => b.tipo == TipoBloque.texto)
      .map((b) => sinFormato(b.texto))
      .where((t) => t.trim().isNotEmpty)
      .join('\n');

  /// Todas las casillas de la nota.
  List<ItemLista> get items => [for (final b in bloques) if (b.tipo == TipoBloque.casillas) ...b.items];

  bool get tieneAudio => bloques.any((b) => b.tipo == TipoBloque.audio && b.archivo != null);
  bool get tieneDibujo => bloques.any((b) => b.tipo == TipoBloque.dibujo && b.trazos.isNotEmpty);

  /// Todo el texto de la nota, para buscar y para la IA.
  String get textoCompleto =>
      [titulo, cuerpo, ...items.map((i) => i.texto), ...etiquetas].join('\n');

  bool get estaVacia => titulo.trim().isEmpty && bloques.every((b) => b.estaVacio);

  String get resumen {
    final reales = items.where((i) => i.texto.trim().isNotEmpty).toList();
    if (cuerpo.trim().isEmpty && reales.isNotEmpty) {
      final pendientes = reales.where((i) => !i.hecho).length;
      return '$pendientes de ${reales.length} pendientes';
    }
    final linea = cuerpo.trim().split('\n').first;
    if (linea.isEmpty) {
      if (tieneAudio) return 'Audio';
      if (tieneDibujo) return 'Dibujo';
      if (bloques.any((b) => b.tipo == TipoBloque.imagen)) return 'Foto';
    }
    return linea.length > 60 ? '${linea.substring(0, 60)}…' : linea;
  }

  String get tituloVisible {
    if (titulo.trim().isNotEmpty) return titulo.trim();
    final primera = cuerpo.trim().split('\n').first;
    if (primera.isEmpty) return 'Sin título';
    return primera.length > 40 ? '${primera.substring(0, 40)}…' : primera;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tipo': tipo.name,
        'titulo': titulo,
        'espacio': espacioId,
        'etiquetas': etiquetas,
        'bloques': bloques.map((b) => b.toJson()).toList(),
        'fijada': fijada,
        if (recordatorio != null) 'recordatorio': recordatorio!.toIso8601String(),
        if (repetir != 0) 'repetir': repetir,
        if (aviso != 0) 'aviso': aviso,
        if (hecho) 'hecho': true,
        'creada': creada.toIso8601String(),
        'editada': editada.toIso8601String(),
      };

  factory Nota.fromJson(Map<String, dynamic> j) {
    final bloques = j['bloques'] as List?;
    return Nota(
      id: j['id'] as String,
      tipo: TipoNota.values.firstWhere((t) => t.name == j['tipo'], orElse: () => TipoNota.texto),
      titulo: j['titulo'] as String? ?? '',
      // Notas de la versión 0.1: se convierten a bloques.
      cuerpo: bloques == null ? j['cuerpo'] as String? ?? '' : '',
      items: bloques == null
          ? (j['items'] as List? ?? []).map((e) => ItemLista.fromJson(Map<String, dynamic>.from(e as Map))).toList()
          : null,
      bloques: bloques?.map((e) => Bloque.fromJson(Map<String, dynamic>.from(e as Map))).toList(),
      espacioId: j['espacio'] as String?,
      etiquetas: (j['etiquetas'] as List? ?? []).cast<String>(),
      fijada: j['fijada'] as bool? ?? false,
      recordatorio: DateTime.tryParse(j['recordatorio'] as String? ?? ''),
      repetir: j['repetir'] as int? ?? 0,
      aviso: j['aviso'] as int? ?? 0,
      hecho: j['hecho'] as bool? ?? false,
      creada: DateTime.tryParse(j['creada'] as String? ?? ''),
      editada: DateTime.tryParse(j['editada'] as String? ?? ''),
    );
  }

  /// La nota como Markdown, para que siempre puedas llevarte tus notas.
  String aMarkdown(String? nombreEspacio) {
    final b = StringBuffer()
      ..writeln('---')
      ..writeln('titulo: "${titulo.replaceAll('"', "'")}"')
      ..writeln('espacio: "${nombreEspacio ?? ''}"')
      ..writeln('etiquetas: [${etiquetas.join(', ')}]')
      ..writeln('creada: ${creada.toIso8601String()}')
      ..writeln('---')
      ..writeln();
    if (titulo.isNotEmpty) b.writeln('# $titulo\n');
    for (final bl in bloques) {
      switch (bl.tipo) {
        case TipoBloque.texto:
          if (bl.texto.trim().isNotEmpty) {
            b.writeln(bl.texto.replaceAllMapped(RegExp(r'\+\+(.+?)\+\+'), (m) => '<u>${m.group(1)}</u>'));
            b.writeln();
          }
        case TipoBloque.casillas:
          for (final i in bl.items.where((i) => i.texto.trim().isNotEmpty)) {
            b.writeln('- [${i.hecho ? 'x' : ' '}] ${i.texto}');
          }
          b.writeln();
        case TipoBloque.audio:
          if (bl.archivo != null) b.writeln('[Audio](../audio/${bl.archivo})\n');
        case TipoBloque.dibujo:
          if (bl.trazos.isNotEmpty) b.writeln('_(Dibujo a mano)_\n');
        case TipoBloque.imagen:
          if (bl.archivo != null) b.writeln('![Foto](../fotos/${bl.archivo})\n');
      }
    }
    return b.toString();
  }
}

/// Un espacio (categoría) donde viven las notas. Puede estar dentro de otro.
class Espacio {
  Espacio({
    required this.id,
    required this.nombre,
    required this.color,
    this.icono = 0,
    this.cubierta = Cubierta.puntos,
    this.padreId,
    List<String>? palabrasClave,
    this.conPin = false,
    this.orden = 0,
  }) : palabrasClave = palabrasClave ?? [];

  final String id;
  String nombre;
  int color;
  int icono;
  Cubierta cubierta;
  String? padreId;
  List<String> palabrasClave;
  bool conPin;
  int orden;

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        'color': color,
        'icono': icono,
        'cubierta': cubierta.name,
        'padre': padreId,
        'claves': palabrasClave,
        'pin': conPin,
        'orden': orden,
      };

  factory Espacio.fromJson(Map<String, dynamic> j) => Espacio(
        id: j['id'] as String,
        nombre: j['nombre'] as String? ?? 'Espacio',
        color: j['color'] as int? ?? 0,
        icono: j['icono'] as int? ?? 0,
        cubierta: Cubierta.values.firstWhere((c) => c.name == j['cubierta'],
            orElse: () => Cubierta.puntos),
        padreId: j['padre'] as String?,
        palabrasClave: (j['claves'] as List? ?? []).cast<String>(),
        conPin: j['pin'] as bool? ?? false,
        orden: j['orden'] as int? ?? 0,
      );
}

/// Íconos disponibles para los espacios.
const List<IconData> iconosEspacio = [
  Icons.menu_book_outlined,
  Icons.favorite_border,
  Icons.star_border,
  Icons.home_outlined,
  Icons.school_outlined,
  Icons.code,
  Icons.work_outline,
  Icons.psychology_outlined,
  Icons.shopping_cart_outlined,
  Icons.flight_takeoff,
  Icons.palette_outlined,
  Icons.lightbulb_outline,
];

const List<String> nombresIconos = [
  'Libro', 'Corazón', 'Estrella', 'Casa', 'Estudios', 'Código',
  'Trabajo', 'Mente', 'Compras', 'Viajes', 'Arte', 'Idea',
];
