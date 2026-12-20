import 'package:flutter/material.dart';

import '../ia/clasificador.dart';
import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/aparecer.dart';

/// Resultado de preguntarle a la persona dónde va una nota.
class Destino {
  const Destino(this.espacioId);

  /// null = dejar sin ordenar.
  final String? espacioId;
}

/// Hoja que aparece cuando Sinapsis no encuentra dónde guardar la nota:
/// propone crear un espacio con el tema de la nota, o elegir uno existente.
Future<Destino?> preguntarDestino(BuildContext context, Nota nota, Sugerencia s) {
  return showModalBottomSheet<Destino>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Tinta.de(context).superficie,
    sheetAnimationStyle: AnimationStyle(duration: Movimiento.largo, curve: Movimiento.curva),
    builder: (_) => _HojaDestino(nota: nota, sugerencia: s),
  );
}

class _HojaDestino extends StatefulWidget {
  const _HojaDestino({required this.nota, required this.sugerencia});
  final Nota nota;
  final Sugerencia sugerencia;

  @override
  State<_HojaDestino> createState() => _HojaDestinoState();
}

class _HojaDestinoState extends State<_HojaDestino> {
  late final _nombre = TextEditingController(text: widget.sugerencia.temaPropuesto);
  late int _color = almacen.espacios.length % paletas.length;
  String? _padre;
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  void _crear() {
    if (_nombre.text.trim().isEmpty) {
      setState(() => _error = 'Escribe un nombre para el espacio');
      return;
    }
    final e = almacen.crearEspacio(
      nombre: _nombre.text,
      color: _color,
      icono: 11,
      padreId: _padre,
      palabrasClave: widget.sugerencia.palabras,
    );
    Navigator.of(context).pop(Destino(e.id));
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final pal = paletas[_color];
    final palabras = widget.sugerencia.palabras;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Aparecer(
              child: Row(children: [
                const _Chispa(),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      widget.sugerencia.encontro
                          ? 'Sinapsis cree que va en ${almacen.espacio(widget.sugerencia.espacioId)?.nombre}'
                          : 'Sinapsis no encontró dónde va esta nota',
                      style: letraTitulo(ajustes, size: 19, color: t.texto)),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Aparecer(
              orden: 1,
              child: Text(
                palabras.isEmpty
                    ? '¿Quieres crear un espacio nuevo para ella?'
                    : 'Parece que trata de ${palabras.take(3).join(', ')}. ¿Creamos un espacio para este tema?',
                style: TextStyle(fontSize: 15, color: t.textoSuave, height: 1.4),
              ),
            ),
            if (widget.sugerencia.encontro) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(Destino(widget.sugerencia.espacioId)),
                  style: FilledButton.styleFrom(
                    backgroundColor: paletaDe(almacen.espacio(widget.sugerencia.espacioId)).base,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  child: Text('Guardar en ${almacen.espacio(widget.sugerencia.espacioId)?.nombre}',
                      style: const TextStyle(fontSize: 16)),
                ),
              ),
              const SizedBox(height: 8),
              Text('O crea un espacio nuevo:', style: TextStyle(fontSize: 13, color: t.textoSuave)),
            ],
            const SizedBox(height: 16),
            Aparecer(
              orden: 2,
              child: AnimatedContainer(
                duration: Movimiento.medio,
                curve: Movimiento.curva,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: pal.tinta, borderRadius: BorderRadius.circular(ajustes.radio)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  TextField(
                    controller: _nombre,
                    onChanged: (_) => setState(() => _error = null),
                    style: letraTitulo(ajustes, size: 22, color: pal.texto),
                    decoration: InputDecoration(
                      labelText: 'Nombre del espacio',
                      labelStyle: TextStyle(color: pal.texto),
                      errorText: _error,
                      border: InputBorder.none,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: paletas.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => Semantics(
                        button: true,
                        selected: i == _color,
                        label: paletas[i].nombre,
                        child: GestureDetector(
                          onTap: () => setState(() => _color = i),
                          child: AnimatedContainer(
                            duration: Movimiento.corto,
                            width: 36,
                            height: 36,
                            margin: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: paletas[i].base,
                              shape: BoxShape.circle,
                              border: Border.all(color: i == _color ? t.texto : Colors.transparent, width: 3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (almacen.raices.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('Dentro de', style: TextStyle(fontSize: 13, color: pal.texto)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      ChoiceChip(
                        label: const Text('Ninguno'),
                        selected: _padre == null,
                        onSelected: (_) => setState(() => _padre = null),
                      ),
                      for (final e in almacen.raices)
                        ChoiceChip(
                          label: Text(e.nombre),
                          selected: _padre == e.id,
                          onSelected: (_) => setState(() => _padre = e.id),
                        ),
                    ]),
                  ],
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Aparecer(
              orden: 3,
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _crear,
                  style: FilledButton.styleFrom(
                    backgroundColor: t.barra,
                    foregroundColor: t.textoBarra,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  child: const Text('Crear espacio y guardar', style: TextStyle(fontSize: 16)),
                ),
              ),
            ),
            if (almacen.espacios.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text('O guárdala en un espacio que ya tienes', style: TextStyle(fontSize: 13, color: t.textoSuave)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in almacen.espacios)
                  ActionChip(
                    avatar: CircleAvatar(radius: 5, backgroundColor: paletaDe(e).base),
                    label: Text(e.nombre),
                    onPressed: () => Navigator.of(context).pop(Destino(e.id)),
                  ),
              ]),
            ],
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(const Destino(null)),
                child: Text('Dejar sin ordenar', style: TextStyle(color: t.textoSuave)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Elegir a mano el espacio de una nota.
Future<Destino?> elegirEspacio(BuildContext context, String? actual) {
  final t = Tinta.de(context);
  return showModalBottomSheet<Destino>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: t.superficie,
    builder: (context) {
      Widget fila(Espacio? e, int nivel) {
        final pal = paletaDe(e);
        final sel = (e?.id) == actual;
        return ListTile(
          contentPadding: EdgeInsets.only(left: 20.0 + nivel * 22, right: 20),
          leading: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: e == null ? t.borde : pal.base,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              e == null ? Icons.inbox_outlined : iconosEspacio[e.icono.clamp(0, iconosEspacio.length - 1).toInt()],
              color: e == null ? t.texto : Colors.white,
              size: 17,
            ),
          ),
          title: Text(e?.nombre ?? 'Sin ordenar'),
          trailing: sel ? Icon(Icons.check_rounded, color: t.texto) : null,
          onTap: () => Navigator.of(context).pop(Destino(e?.id)),
        );
      }

      List<Widget> arbol(String? padre, int nivel) => [
            for (final e in padre == null ? almacen.raices : almacen.hijos(padre)) ...[
              fila(e, nivel),
              ...arbol(e.id, nivel + 1),
            ],
          ];

      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: ListView(shrinkWrap: true, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Mover a', style: letraTitulo(ajustes, size: 20, color: t.texto)),
          ),
          ...arbol(null, 0),
          fila(null, 0),
          const SizedBox(height: 16),
        ]),
      );
    },
  );
}

/// Pequeño símbolo animado de Sinapsis: tres nodos que laten.
class _Chispa extends StatefulWidget {
  const _Chispa();

  @override
  State<_Chispa> createState() => _ChispaState();
}

class _ChispaState extends State<_Chispa> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) _c.stop();
    return SimboloSinapsis(animacion: _c);
  }
}

/// Logo de nodos conectados de Synapse.
class SimboloSinapsis extends StatelessWidget {
  const SimboloSinapsis({super.key, this.animacion, this.tamano = 32});
  final Animation<double>? animacion;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final a = animacion ?? const AlwaysStoppedAnimation(0.0);
    return AnimatedBuilder(
      animation: a,
      builder: (_, __) => CustomPaint(
        size: Size.square(tamano),
        painter: _PintorSimbolo(a.value, Tinta.de(context).texto),
      ),
    );
  }
}

class _PintorSimbolo extends CustomPainter {
  _PintorSimbolo(this.v, this.centro);
  final double v;
  final Color centro;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 32;
    final linea = Paint()
      ..color = const Color(0xFF6A4FE0)
      ..strokeWidth = 2.4 * s
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final c = Offset(16 * s, 16 * s);
    final a = Offset(8 * s, 9 * s);
    final b = Offset(24 * s, 9 * s);
    final d = Offset(16 * s, 25 * s);
    canvas.drawLine(a, c, linea);
    canvas.drawLine(b, c, linea);
    canvas.drawLine(d, c, linea);
    final r = (3.6 + 0.8 * v) * s;
    canvas.drawCircle(a, r, Paint()..color = const Color(0xFF0E8C7A));
    canvas.drawCircle(b, (4.4 - 0.8 * v) * s, Paint()..color = const Color(0xFF6A4FE0));
    canvas.drawCircle(d, r, Paint()..color = const Color(0xFFE0613A));
    canvas.drawCircle(c, 3 * s, Paint()..color = centro);
  }

  @override
  bool shouldRepaint(_PintorSimbolo old) => old.v != v || old.centro != centro;
}
