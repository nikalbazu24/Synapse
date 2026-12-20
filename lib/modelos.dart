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

/// Una nota.
class Nota {
  Nota({
    required this.id,
    required this.tipo,
    this.titulo = '',
    this.cuerpo = '',
    this.espacioId,
    List<String>? etiquetas,
    List<ItemLista>? items,
    this.fijada = false,
    DateTime? creada,
    DateTime? editada,
  })  : etiquetas = etiquetas ?? [],
        items = items ?? [],
        creada = creada ?? DateTime.now(),
        editada = editada ?? DateTime.now();

  final String id;
  TipoNota tipo;
  String titulo;
  String cuerpo;
  String? espacioId;
  List<String> etiquetas;
  List<ItemLista> items;
  bool fijada;
  DateTime creada;
  DateTime editada;

  /// Todo el texto de la nota, para buscar y para la IA.
  String get textoCompleto =>
      [titulo, cuerpo, ...items.map((i) => i.texto), ...etiquetas].join('\n');

  bool get estaVacia => textoCompleto.trim().isEmpty;

  String get resumen {
    if (tipo == TipoNota.lista) {
      final pendientes = items.where((i) => !i.hecho).length;
      return '$pendientes de ${items.length} pendientes';
    }
    final linea = cuerpo.trim().split('\n').first;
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
        'cuerpo': cuerpo,
        'espacio': espacioId,
        'etiquetas': etiquetas,
        'items': items.map((i) => i.toJson()).toList(),
        'fijada': fijada,
        'creada': creada.toIso8601String(),
        'editada': editada.toIso8601String(),
      };

  factory Nota.fromJson(Map<String, dynamic> j) => Nota(
        id: j['id'] as String,
        tipo: TipoNota.values.firstWhere((t) => t.name == j['tipo'],
            orElse: () => TipoNota.texto),
        titulo: j['titulo'] as String? ?? '',
        cuerpo: j['cuerpo'] as String? ?? '',
        espacioId: j['espacio'] as String?,
        etiquetas: (j['etiquetas'] as List? ?? []).cast<String>(),
        items: (j['items'] as List? ?? [])
            .map((e) => ItemLista.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        fijada: j['fijada'] as bool? ?? false,
        creada: DateTime.tryParse(j['creada'] as String? ?? ''),
        editada: DateTime.tryParse(j['editada'] as String? ?? ''),
      );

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
    if (cuerpo.isNotEmpty) b.writeln(cuerpo);
    for (final i in items) {
      b.writeln('- [${i.hecho ? 'x' : ' '}] ${i.texto}');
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
