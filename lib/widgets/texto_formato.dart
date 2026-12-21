import 'package:flutter/material.dart';

/// Controlador de texto que muestra el formato mientras escribes.
///
/// El texto se guarda como Markdown (**negrita**, _cursiva_, ++subrayado++,
/// ==resaltado==, # título, - viñeta). Las marcas quedan visibles pero tenues,
/// así el formato es fácil de ver, corregir y llevar a otras apps.
class ControladorFormato extends TextEditingController {
  ControladorFormato({super.text, required this.colorMarca, required this.colorResaltado});

  Color colorMarca;
  Color colorResaltado;

  static final _enLinea = RegExp(
    r'(\*\*(.+?)\*\*)|(\+\+(.+?)\+\+)|(==(.+?)==)|((?<![A-Za-z0-9])_(.+?)_(?![A-Za-z0-9]))',
  );

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final base = style ?? const TextStyle();
    final marca = base.copyWith(color: colorMarca, fontWeight: FontWeight.w400, fontStyle: FontStyle.normal);
    final hijos = <InlineSpan>[];
    final lineas = text.split('\n');
    for (var n = 0; n < lineas.length; n++) {
      var linea = lineas[n];
      var estiloLinea = base;
      final titulo = RegExp(r'^(#{1,3}) ').firstMatch(linea);
      if (titulo != null) {
        final nivel = titulo.group(1)!.length;
        hijos.add(TextSpan(text: titulo.group(0), style: marca));
        linea = linea.substring(titulo.end);
        estiloLinea = base.copyWith(
          fontSize: (base.fontSize ?? 16) * (nivel == 1 ? 1.45 : nivel == 2 ? 1.25 : 1.1),
          fontWeight: FontWeight.w800,
          height: 1.3,
        );
      } else if (linea.startsWith('- ')) {
        hijos.add(TextSpan(text: '- ', style: marca.copyWith(fontWeight: FontWeight.w800)));
        linea = linea.substring(2);
      }
      _enLineaSpans(linea, estiloLinea, marca, hijos);
      if (n < lineas.length - 1) hijos.add(TextSpan(text: '\n', style: base));
    }
    return TextSpan(style: base, children: hijos);
  }

  void _enLineaSpans(String linea, TextStyle base, TextStyle marca, List<InlineSpan> out) {
    var i = 0;
    for (final m in _enLinea.allMatches(linea)) {
      if (m.start > i) out.add(TextSpan(text: linea.substring(i, m.start), style: base));
      final String abre;
      final String cuerpo;
      final TextStyle estilo;
      if (m.group(1) != null) {
        abre = '**';
        cuerpo = m.group(2)!;
        estilo = base.copyWith(fontWeight: FontWeight.w800);
      } else if (m.group(3) != null) {
        abre = '++';
        cuerpo = m.group(4)!;
        estilo = base.copyWith(decoration: TextDecoration.underline);
      } else if (m.group(5) != null) {
        abre = '==';
        cuerpo = m.group(6)!;
        estilo = base.copyWith(backgroundColor: colorResaltado);
      } else {
        abre = '_';
        cuerpo = m.group(8)!;
        estilo = base.copyWith(fontStyle: FontStyle.italic);
      }
      out
        ..add(TextSpan(text: abre, style: marca))
        ..add(TextSpan(text: cuerpo, style: estilo))
        ..add(TextSpan(text: abre, style: marca));
      i = m.end;
    }
    if (i < linea.length) out.add(TextSpan(text: linea.substring(i), style: base));
  }

  /// Envuelve lo seleccionado con una marca (o la quita si ya la tenía).
  void envolver(String marca) {
    final sel = selection;
    if (!sel.isValid) {
      value = TextEditingValue(text: '$text$marca$marca', selection: TextSelection.collapsed(offset: text.length + marca.length));
      return;
    }
    final antes = text.substring(0, sel.start);
    final medio = text.substring(sel.start, sel.end);
    final despues = text.substring(sel.end);
    if (antes.endsWith(marca) && despues.startsWith(marca)) {
      final nuevo = antes.substring(0, antes.length - marca.length) + medio + despues.substring(marca.length);
      value = TextEditingValue(
        text: nuevo,
        selection: TextSelection(baseOffset: sel.start - marca.length, extentOffset: sel.end - marca.length),
      );
      return;
    }
    final nuevo = '$antes$marca$medio$marca$despues';
    value = TextEditingValue(
      text: nuevo,
      selection: medio.isEmpty
          ? TextSelection.collapsed(offset: sel.start + marca.length)
          : TextSelection(baseOffset: sel.start + marca.length, extentOffset: sel.end + marca.length),
    );
  }

  /// Pone o quita un prefijo al comienzo de la línea actual (título o viñeta).
  void alternarPrefijo(String prefijo) {
    final pos = selection.isValid ? selection.start : text.length;
    final inicio = text.lastIndexOf('\n', pos == 0 ? 0 : pos - 1) + 1;
    final resto = text.substring(inicio);
    String nuevo;
    int delta;
    final existente = RegExp(r'^(#{1,3} |- )').firstMatch(resto);
    if (existente != null && existente.group(0) == prefijo) {
      nuevo = text.substring(0, inicio) + resto.substring(prefijo.length);
      delta = -prefijo.length;
    } else if (existente != null) {
      nuevo = text.substring(0, inicio) + prefijo + resto.substring(existente.end);
      delta = prefijo.length - existente.end;
    } else {
      nuevo = text.substring(0, inicio) + prefijo + resto;
      delta = prefijo.length;
    }
    value = TextEditingValue(text: nuevo, selection: TextSelection.collapsed(offset: (pos + delta).clamp(0, nuevo.length).toInt()));
  }

  /// Inserta texto donde está el cursor (por ejemplo, lo dictado).
  void insertar(String t) {
    final sel = selection.isValid ? selection : TextSelection.collapsed(offset: text.length);
    final antes = text.substring(0, sel.start);
    final despues = text.substring(sel.end);
    final espacio = antes.isEmpty || antes.endsWith(' ') || antes.endsWith('\n') ? '' : ' ';
    final nuevo = '$antes$espacio$t$despues';
    value = TextEditingValue(text: nuevo, selection: TextSelection.collapsed(offset: antes.length + espacio.length + t.length));
  }

  /// Qué formatos tiene el cursor ahora, para encender los botones.
  Set<String> formatosActivos() {
    final pos = selection.isValid ? selection.start : -1;
    if (pos < 0) return {};
    final activos = <String>{};
    final inicio = text.lastIndexOf('\n', pos == 0 ? 0 : pos - 1) + 1;
    final fin = text.indexOf('\n', pos);
    final linea = text.substring(inicio, fin == -1 ? text.length : fin);
    if (RegExp(r'^#{1,3} ').hasMatch(linea)) activos.add('#');
    if (linea.startsWith('- ')) activos.add('-');
    final rel = pos - inicio;
    for (final m in _enLinea.allMatches(linea)) {
      if (rel > m.start && rel < m.end) {
        if (m.group(1) != null) activos.add('**');
        if (m.group(3) != null) activos.add('++');
        if (m.group(5) != null) activos.add('==');
        if (m.group(7) != null) activos.add('_');
      }
    }
    return activos;
  }
}
