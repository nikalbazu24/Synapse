import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../ia/fechas.dart';
import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import 'editor.dart';
import 'recordatorio.dart';
import 'sugerencia.dart' show SimboloSinapsis;

/// Lo que Sinapsis sacó de una foto.
class LecturaFoto {
  const LecturaFoto({required this.titulo, required this.texto, this.fecha});
  final String titulo;
  final String texto;
  final FechaDetectada? fecha;
}

/// Ordena el texto leído: la primera línea con sentido es el título y el
/// resto es el cuerpo. Busca fecha y hora en todo el texto.
LecturaFoto analizarTextoFoto(String crudo, DateTime ahora) {
  final lineas = crudo.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  var titulo = '';
  for (final l in lineas.take(4)) {
    final letras = RegExp(r'[A-Za-zÁÉÍÓÚÑáéíóúñ]').allMatches(l).length;
    if (letras >= 4 && l.length <= 60) {
      titulo = l;
      break;
    }
  }
  final resto = [...lineas]..remove(titulo);
  String capital(String s) =>
      s == s.toUpperCase() && s.length > 3 ? s[0] + s.substring(1).toLowerCase() : s;
  return LecturaFoto(
    titulo: capital(titulo),
    texto: resto.join('\n'),
    fecha: detectarFecha(lineas.join('\n'), ahora),
  );
}

/// Toma una foto, la lee en el teléfono y crea una nota con lo que encontró.
class PantallaFoto extends StatefulWidget {
  const PantallaFoto({super.key, this.desdeGaleria = false});
  final bool desdeGaleria;

  @override
  State<PantallaFoto> createState() => _PantallaFotoState();
}

class _PantallaFotoState extends State<PantallaFoto> with SingleTickerProviderStateMixin {
  late final AnimationController _escaner =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  File? _foto;
  String _estado = 'Abriendo la cámara…';
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tomar());
  }

  @override
  void dispose() {
    _escaner.dispose();
    super.dispose();
  }

  Future<void> _tomar() async {
    try {
      final x = await ImagePicker().pickImage(
        source: widget.desdeGaleria ? ImageSource.gallery : ImageSource.camera,
        imageQuality: 85,
        maxWidth: 2200,
      );
      if (x == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      final carpeta = await almacen.carpetaFotos();
      final nombre = '${almacen.nuevoId()}.jpg';
      final copia = await File(x.path).copy('$carpeta/$nombre');
      setState(() {
        _foto = copia;
        _estado = 'Sinapsis está leyendo la foto…';
      });
      HapticFeedback.lightImpact();

      final lector = TextRecognizer(script: TextRecognitionScript.latin);
      final resultado = await lector.processImage(InputImage.fromFilePath(copia.path));
      await lector.close();
      final lectura = analizarTextoFoto(resultado.text, DateTime.now());
      if (!mounted) return;

      final bloques = <Bloque>[
        Bloque(tipo: TipoBloque.imagen, archivo: nombre),
        Bloque.texto(lectura.texto),
      ];
      final nota = Nota(
        id: almacen.nuevoId(),
        tipo: TipoNota.texto,
        titulo: lectura.titulo,
        bloques: bloques,
        recordatorio: lectura.fecha?.fecha,
      );
      final aviso = lectura.texto.isEmpty && lectura.titulo.isEmpty
          ? 'No encontré texto en la foto. La guardé igual en la nota.'
          : lectura.fecha != null
              ? 'Sinapsis leyó la foto y puso un recordatorio: ${describirFecha(lectura.fecha!.fecha)}.'
              : 'Sinapsis leyó la foto. Revisa el texto y guarda.';
      HapticFeedback.mediumImpact();
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: Movimiento.largo,
        pageBuilder: (_, __, ___) => PantallaEditor(notaNueva: nota, aviso: aviso),
        transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: CurvedAnimation(parent: a, curve: Movimiento.curva), child: c),
      ));
    } catch (e) {
      if (mounted) setState(() => _error = 'No pude leer la foto: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final acento = Theme.of(context).colorScheme.primary;
    return Scaffold(
      backgroundColor: t.fondo,
      appBar: AppBar(backgroundColor: t.fondo, elevation: 0, scrolledUnderElevation: 0),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_foto != null)
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(ajustes.radio),
                  child: Stack(children: [
                    Image.file(_foto!, fit: BoxFit.contain),
                    if (_error == null)
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: _escaner,
                          builder: (_, __) => Align(
                            alignment: Alignment(0, _escaner.value * 2 - 1),
                            child: Container(height: 3, color: acento, margin: const EdgeInsets.symmetric(horizontal: 8)),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            const SizedBox(height: 20),
            Row(mainAxisSize: MainAxisSize.min, children: [
              SimboloSinapsis(animacion: _escaner, tamano: 28),
              const SizedBox(width: 10),
              Flexible(child: Text(_error ?? _estado, style: TextStyle(fontSize: 15, color: _error == null ? t.texto : const Color(0xFFB3261E)))),
            ]),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Volver')),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Toma una foto (o la elige de la galería), la guarda y la lee.
/// Para agregar una foto dentro de una nota que ya estás escribiendo.
Future<(String, LecturaFoto)?> tomarYLeerFoto({bool galeria = false}) async {
  final x = await ImagePicker().pickImage(
    source: galeria ? ImageSource.gallery : ImageSource.camera,
    imageQuality: 85,
    maxWidth: 2200,
  );
  if (x == null) return null;
  final carpeta = await almacen.carpetaFotos();
  final nombre = '${almacen.nuevoId()}.jpg';
  final copia = await File(x.path).copy('$carpeta/$nombre');
  var lectura = const LecturaFoto(titulo: '', texto: '');
  try {
    final lector = TextRecognizer(script: TextRecognitionScript.latin);
    final r = await lector.processImage(InputImage.fromFilePath(copia.path));
    await lector.close();
    lectura = analizarTextoFoto(r.text, DateTime.now());
  } catch (_) {}
  return (nombre, lectura);
}
