import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/papel.dart';

/// Proporción fija del lienzo (ancho / alto), igual en el editor y en la vista previa.
const double proporcionDibujo = 4 / 3;

/// Pinta trazos guardados con coordenadas de 0 a 1.
class PintorTrazos extends CustomPainter {
  PintorTrazos(this.trazos, {this.actual});
  final List<Trazo> trazos;
  final Trazo? actual;

  @override
  void paint(Canvas canvas, Size size) {
    for (final t in [...trazos, if (actual != null) actual!]) {
      if (t.puntos.isEmpty) continue;
      final p = Paint()
        ..color = Color(t.color)
        ..strokeWidth = t.grosor * size.width / 360
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..isAntiAlias = true;
      if (t.puntos.length == 1) {
        final o = Offset(t.puntos.first.dx * size.width, t.puntos.first.dy * size.height);
        canvas.drawCircle(o, p.strokeWidth / 2, p..style = PaintingStyle.fill);
        continue;
      }
      final path = Path()..moveTo(t.puntos.first.dx * size.width, t.puntos.first.dy * size.height);
      for (var i = 1; i < t.puntos.length - 1; i++) {
        // Curvas suaves entre puntos medios.
        final a = Offset(t.puntos[i].dx * size.width, t.puntos[i].dy * size.height);
        final b = Offset(t.puntos[i + 1].dx * size.width, t.puntos[i + 1].dy * size.height);
        path.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      }
      final u = t.puntos.last;
      path.lineTo(u.dx * size.width, u.dy * size.height);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(PintorTrazos old) => true;
}

const _colores = [0xFF16161D, 0xFF6A4FE0, 0xFF0E8C7A, 0xFFE0613A, 0xFF2F6FD1, 0xFFB57A10, 0xFFC2417A];

/// Dibujo a mano alzada, con dedo o lápiz.
class PantallaDibujo extends StatefulWidget {
  const PantallaDibujo({super.key, required this.trazos});
  final List<Trazo> trazos;

  @override
  State<PantallaDibujo> createState() => _PantallaDibujoState();
}

class _PantallaDibujoState extends State<PantallaDibujo> {
  late final List<Trazo> _trazos = [
    for (final t in widget.trazos) Trazo(color: t.color, grosor: t.grosor, puntos: [...t.puntos]),
  ];
  final List<Trazo> _deshechos = [];
  Trazo? _actual;
  int _color = _colores.first;
  double _grosor = 4;
  bool _borrador = false;

  Offset _norm(Offset local, Size s) =>
      Offset((local.dx / s.width).clamp(0.0, 1.0).toDouble(), (local.dy / s.height).clamp(0.0, 1.0).toDouble());

  void _borrarEn(Offset p) {
    const radio = 0.03;
    setState(() => _trazos.removeWhere((t) => t.puntos.any((q) => (q - p).distance < radio)));
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.fondo,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Dibujo', style: letraTitulo(ajustes, size: 22, color: t.texto)),
        actions: [
          IconButton(
            tooltip: 'Deshacer',
            onPressed: _trazos.isEmpty
                ? null
                : () => setState(() => _deshechos.add(_trazos.removeLast())),
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: 'Rehacer',
            onPressed: _deshechos.isEmpty ? null : () => setState(() => _trazos.add(_deshechos.removeLast())),
            icon: const Icon(Icons.redo_rounded),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(_trazos),
            child: const Text('Listo', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: AspectRatio(
                aspectRatio: proporcionDibujo,
                child: LayoutBuilder(builder: (context, c) {
                  final size = Size(c.maxWidth, c.maxHeight);
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(ajustes.radio),
                    child: GestureDetector(
                      onPanStart: (d) {
                        final p = _norm(d.localPosition, size);
                        if (_borrador) {
                          _borrarEn(p);
                          return;
                        }
                        setState(() => _actual = Trazo(color: _color, grosor: _grosor, puntos: [p]));
                      },
                      onPanUpdate: (d) {
                        final p = _norm(d.localPosition, size);
                        if (_borrador) {
                          _borrarEn(p);
                          return;
                        }
                        setState(() => _actual?.puntos.add(p));
                      },
                      onPanEnd: (_) {
                        final a = _actual;
                        if (a == null) return;
                        setState(() {
                          _trazos.add(a);
                          _deshechos.clear();
                          _actual = null;
                        });
                      },
                      child: Container(
                        color: t.superficie,
                        child: CustomPaint(
                          painter: PintorPatron(tipo: Cubierta.puntos, color: t.puntos, paso: 18),
                          foregroundPainter: PintorTrazos(_trazos, actual: _actual),
                          size: Size.infinite,
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: t.barra, borderRadius: BorderRadius.circular(22)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                for (final c in _colores)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: !_borrador && _color == c,
                      label: 'Color',
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _color = c;
                            _borrador = false;
                          });
                        },
                        child: AnimatedContainer(
                          duration: Movimiento.corto,
                          height: 34,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: Color(c == 0xFF16161D && t.barra.computeLuminance() < 0.2 ? 0xFFF2F2F5 : c),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: !_borrador && _color == c ? t.textoBarra : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Borrador',
                  isSelected: _borrador,
                  onPressed: () => setState(() => _borrador = !_borrador),
                  icon: Icon(Icons.auto_fix_normal_outlined, color: t.textoBarra),
                  selectedIcon: Icon(Icons.auto_fix_high_rounded, color: t.textoBarra),
                ),
              ]),
              Row(children: [
                Icon(Icons.line_weight_rounded, color: t.textoBarra.withValues(alpha: 0.7), size: 20),
                Expanded(
                  child: Slider(
                    value: _grosor,
                    min: 1,
                    max: 16,
                    divisions: 15,
                    label: _grosor.round().toString(),
                    onChanged: (v) => setState(() => _grosor = v),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}
