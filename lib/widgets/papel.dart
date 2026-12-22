import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../modelos.dart';

/// Dibuja un patrón de cuaderno: puntos, líneas o cuadros.
class PintorPatron extends CustomPainter {
  PintorPatron({required this.tipo, required this.color, this.paso = 16, this.desplazamiento = 0});

  final Cubierta tipo;
  final Color color;
  final double paso;

  /// Mueve el patrón al hacer scroll, para que el papel se sienta real.
  final double desplazamiento;

  @override
  void paint(Canvas canvas, Size size) {
    if (tipo == Cubierta.liso) return;
    final p = Paint()
      ..color = color
      ..strokeWidth = 1
      ..isAntiAlias = true;
    final inicio = -(desplazamiento % paso);
    switch (tipo) {
      case Cubierta.puntos:
        // Todos los puntos en una sola orden: antes eran más de mil por cuadro.
        canvas.drawPoints(
          PointMode.points,
          [
            for (var y = inicio; y < size.height; y += paso)
              for (var x = paso / 2; x < size.width; x += paso) Offset(x, y),
          ],
          p
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round,
        );
      case Cubierta.lineas:
        final l = paso * 1.7;
        for (var y = -(desplazamiento % l); y < size.height; y += l) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
      case Cubierta.cuadros:
        final c = paso * 1.25;
        for (var y = -(desplazamiento % c); y < size.height; y += c) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
        for (var x = 0.0; x < size.width; x += c) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
        }
      case Cubierta.liso:
        break;
    }
  }

  @override
  bool shouldRepaint(PintorPatron old) =>
      old.tipo != tipo || old.color != color || old.paso != paso || old.desplazamiento != desplazamiento;
}

/// Fondo de papel para toda una pantalla. El cambio de papel se anima con un fundido.
class FondoPapel extends StatelessWidget {
  const FondoPapel({
    super.key,
    required this.tipo,
    required this.fondo,
    required this.puntos,
    required this.child,
    this.scroll,
  });

  final Cubierta tipo;
  final Color fondo;
  final Color puntos;
  final Widget child;
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context) {
    Widget patron(double d) => CustomPaint(
          painter: PintorPatron(tipo: tipo, color: puntos, desplazamiento: d),
          size: Size.infinite,
        );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 320),
      color: fondo,
      child: Stack(children: [
        Positioned.fill(
          child: RepaintBoundary(child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            child: KeyedSubtree(
              key: ValueKey(tipo),
              child: scroll == null
                  ? patron(0)
                  : AnimatedBuilder(
                      animation: scroll!,
                      builder: (_, __) => patron(scroll!.hasClients ? scroll!.offset * 0.5 : 0),
                    ),
            ),
          )),
        ),
        child,
      ]),
    );
  }
}
