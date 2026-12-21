/// Sinapsis busca fechas escritas en la nota ("mañana", "el jueves a las 8:30",
/// "a las 6 de la tarde") para proponer un recordatorio.
class FechaDetectada {
  const FechaDetectada(this.fecha, this.frase);
  final DateTime fecha;

  /// Lo que leyó en la nota, para mostrarlo ("el jueves").
  final String frase;
}

const _dias = {
  'lunes': DateTime.monday,
  'martes': DateTime.tuesday,
  'miercoles': DateTime.wednesday,
  'jueves': DateTime.thursday,
  'viernes': DateTime.friday,
  'sabado': DateTime.saturday,
  'domingo': DateTime.sunday,
};

String _limpio(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ñ', 'n');

FechaDetectada? detectarFecha(String texto, DateTime ahora) {
  final t = _limpio(texto);
  DateTime? dia;
  String? frase;

  final pasado = RegExp(r'\bpasado manana\b').firstMatch(t);
  final manana = RegExp(r'\bmanana\b').firstMatch(t);
  final hoy = RegExp(r'\b(hoy|esta tarde|esta noche)\b').firstMatch(t);
  final diaSemana = RegExp(r'\b(el |este |proximo )?(lunes|martes|miercoles|jueves|viernes|sabado|domingo)\b').firstMatch(t);

  final base = DateTime(ahora.year, ahora.month, ahora.day);
  if (pasado != null) {
    dia = base.add(const Duration(days: 2));
    frase = 'pasado mañana';
  } else if (manana != null && !RegExp(r'\b(de la|en la|por la) manana\b').hasMatch(t.substring(0, manana.end))) {
    dia = base.add(const Duration(days: 1));
    frase = 'mañana';
  } else if (diaSemana != null) {
    final objetivo = _dias[diaSemana.group(2)]!;
    var diff = (objetivo - ahora.weekday) % 7;
    if (diff == 0) diff = 7;
    dia = base.add(Duration(days: diff));
    frase = 'el ${texto.substring(diaSemana.start, diaSemana.end).split(' ').last.toLowerCase()}';
  } else if (hoy != null) {
    dia = base;
    frase = hoy.group(1) == 'hoy' ? 'hoy' : hoy.group(1)!;
  }

  // Hora: "a las 8", "a las 8:30", "18:00", "a las 6 de la tarde".
  int? hora;
  var minuto = 0;
  final conPuntos = RegExp(r'\b([01]?\d|2[0-3])[:.]([0-5]\d)\b').firstMatch(t);
  final aLas = RegExp(r'\ba las? (\d{1,2})(?:[:.](\d{2}))?\b').firstMatch(t);
  if (aLas != null) {
    hora = int.parse(aLas.group(1)!);
    minuto = int.tryParse(aLas.group(2) ?? '') ?? 0;
  } else if (conPuntos != null) {
    hora = int.parse(conPuntos.group(1)!);
    minuto = int.parse(conPuntos.group(2)!);
  }
  if (hora != null && hora < 12 && RegExp(r'\bde la (tarde|noche)\b').hasMatch(t)) hora += 12;
  if (hora != null && hora < 8 && aLas != null && !RegExp(r'\bde la manana\b').hasMatch(t) && hora != 0) {
    // "a las 3" casi siempre es de la tarde.
    hora += 12;
  }
  if (frase == 'esta tarde' && hora == null) hora = 18;
  if (frase == 'esta noche' && hora == null) hora = 21;

  if (dia == null && hora == null) return null;
  if (dia == null) {
    // Solo hora: hoy si aún no pasa, si no mañana.
    final h = DateTime(ahora.year, ahora.month, ahora.day, hora!.clamp(0, 23).toInt(), minuto);
    final f = h.isAfter(ahora) ? h : h.add(const Duration(days: 1));
    final hh = hora.toString().padLeft(2, '0');
    final mm = minuto.toString().padLeft(2, '0');
    return FechaDetectada(f, 'a las $hh:$mm');
  }
  final f = DateTime(dia.year, dia.month, dia.day, (hora ?? 8).clamp(0, 23).toInt(), hora == null ? 30 : minuto);
  if (!f.isAfter(ahora)) return null;
  return FechaDetectada(f, frase!);
}
