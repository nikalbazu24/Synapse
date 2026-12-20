import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:animations/animations.dart';

import 'ajustes.dart';
import 'modelos.dart';

/// Colores de un espacio: base fuerte, tinta clara, texto sobre la tinta y líneas de la cubierta.
class PaletaEspacio {
  const PaletaEspacio(this.nombre, this.base, this.tinta, this.texto, this.linea);
  final String nombre;
  final Color base;
  final Color tinta;
  final Color texto;
  final Color linea;
}

const List<PaletaEspacio> paletas = [
  PaletaEspacio('Verde azulado', Color(0xFF0E8C7A), Color(0xFFD7F0E9), Color(0xFF0A5A4E), Color(0xFFB6E2D6)),
  PaletaEspacio('Violeta', Color(0xFF6A4FE0), Color(0xFFE6E0FF), Color(0xFF3B2A99), Color(0xFFC7BCFF)),
  PaletaEspacio('Coral', Color(0xFFE0613A), Color(0xFFFBDCD0), Color(0xFF7F2F14), Color(0xFFF3B9A3)),
  PaletaEspacio('Ámbar', Color(0xFFB57A10), Color(0xFFF6E3BA), Color(0xFF6B4204), Color(0xFFEDCF8F)),
  PaletaEspacio('Azul', Color(0xFF2F6FD1), Color(0xFFDCE8FB), Color(0xFF163E7E), Color(0xFFB5CDF3)),
  PaletaEspacio('Rosa', Color(0xFFC2417A), Color(0xFFF9DDE8), Color(0xFF6E1D42), Color(0xFFEFB4CB)),
  PaletaEspacio('Verde', Color(0xFF4E8A1F), Color(0xFFE2F0D3), Color(0xFF2B4F0E), Color(0xFFC2DEA4)),
  PaletaEspacio('Grafito', Color(0xFF16161D), Color(0xFFE3E3E8), Color(0xFF16161D), Color(0xFFC6C7CF)),
];

PaletaEspacio paletaDe(Espacio? e) =>
    e == null ? paletas[7] : paletas[e.color.clamp(0, paletas.length - 1).toInt()];

/// Colores de acento que se pueden elegir en Personalizar.
const List<Color> acentos = [
  Color(0xFF6A4FE0),
  Color(0xFF0E8C7A),
  Color(0xFFE0613A),
  Color(0xFF2F6FD1),
  Color(0xFFC2417A),
  Color(0xFF16161D),
];

const List<String> nombresAcentos = ['Violeta', 'Verde azulado', 'Coral', 'Azul', 'Rosa', 'Grafito'];

/// Tokens de color de la interfaz (claro u oscuro).
class Tinta {
  const Tinta({
    required this.fondo,
    required this.superficie,
    required this.texto,
    required this.textoSuave,
    required this.borde,
    required this.puntos,
    required this.barra,
    required this.textoBarra,
  });

  final Color fondo;
  final Color superficie;
  final Color texto;
  final Color textoSuave;
  final Color borde;
  final Color puntos;
  final Color barra;
  final Color textoBarra;

  static const claro = Tinta(
    fondo: Color(0xFFECEDF1),
    superficie: Color(0xFFFFFFFF),
    texto: Color(0xFF16161D),
    textoSuave: Color(0xFF55545F),
    borde: Color(0xFFD9DAE0),
    puntos: Color(0xFFC3C5CF),
    barra: Color(0xFF16161D),
    textoBarra: Color(0xFFFFFFFF),
  );

  static const oscuro = Tinta(
    fondo: Color(0xFF15151B),
    superficie: Color(0xFF212129),
    texto: Color(0xFFF2F2F5),
    textoSuave: Color(0xFFAEADB8),
    borde: Color(0xFF34343F),
    puntos: Color(0xFF2E2E38),
    barra: Color(0xFFF2F2F5),
    textoBarra: Color(0xFF16161D),
  );

  static Tinta de(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? oscuro : claro;
}

/// Letra de los títulos según lo que eligió la persona.
TextStyle letraTitulo(Ajustes a, {double size = 24, Color? color}) {
  final familia = switch (a.letra) {
    1 => 'Fraunces',
    2 => 'JetBrains Mono',
    _ => 'Bricolage Grotesque',
  };
  try {
    return GoogleFonts.getFont(familia,
        fontSize: size, fontWeight: FontWeight.w800, color: color, height: 1.1);
  } catch (_) {
    return TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color, height: 1.1);
  }
}

TextTheme _textos(TextTheme base) {
  try {
    return GoogleFonts.interTextTheme(base);
  } catch (_) {
    return base;
  }
}

/// Curva y duraciones de todas las animaciones, para que todo se sienta igual.
class Movimiento {
  static const corto = Duration(milliseconds: 180);
  static const medio = Duration(milliseconds: 320);
  static const largo = Duration(milliseconds: 520);
  static const curva = Curves.easeOutCubic;
}

ThemeData construirTema(Ajustes a, Brightness brillo) {
  final t = brillo == Brightness.dark ? Tinta.oscuro : Tinta.claro;
  final acento = acentos[a.acento.clamp(0, acentos.length - 1).toInt()];
  final base = ThemeData(
    useMaterial3: true,
    brightness: brillo,
    colorScheme: ColorScheme.fromSeed(
      seedColor: acento,
      brightness: brillo,
      primary: acento,
      surface: t.superficie,
    ),
    scaffoldBackgroundColor: t.fondo,
  );
  return base.copyWith(
    textTheme: _textos(base.textTheme).apply(bodyColor: t.texto, displayColor: t.texto),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: SharedAxisPageTransitionsBuilder(
          transitionType: SharedAxisTransitionType.horizontal),
      TargetPlatform.iOS: SharedAxisPageTransitionsBuilder(
          transitionType: SharedAxisTransitionType.horizontal),
      TargetPlatform.windows: FadeThroughPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeThroughPageTransitionsBuilder(),
      TargetPlatform.linux: FadeThroughPageTransitionsBuilder(),
    }),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: t.barra,
      contentTextStyle: TextStyle(color: t.textoBarra, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
