import 'package:flutter/material.dart';

import '../ajustes.dart';
import '../modelos.dart';
import '../tema.dart';
import 'papel.dart';

/// Cubierta de un espacio: color, patrón e ícono. Se encoge un poco al tocarla.
class TarjetaEspacio extends StatefulWidget {
  const TarjetaEspacio({
    super.key,
    required this.espacio,
    required this.ajustes,
    required this.cantidad,
    required this.onTap,
    this.grande = true,
    this.detalle,
  });

  final Espacio espacio;
  final Ajustes ajustes;
  final int cantidad;
  final VoidCallback onTap;
  final bool grande;
  final String? detalle;

  @override
  State<TarjetaEspacio> createState() => _TarjetaEspacioState();
}

class _TarjetaEspacioState extends State<TarjetaEspacio> {
  bool _presionada = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.espacio;
    final pal = paletaDe(e);
    final r = widget.ajustes.radio;
    final forma = BorderRadius.only(
      topLeft: Radius.circular(r),
      topRight: Radius.circular(r),
      bottomRight: Radius.circular(r),
      bottomLeft: Radius.circular(r < 8 ? r : 6),
    );
    final icono = Container(
      width: widget.grande ? 36 : 30,
      height: widget.grande ? 36 : 30,
      decoration: BoxDecoration(color: pal.base, borderRadius: BorderRadius.circular(r < 8 ? 4 : 11)),
      child: Icon(iconosEspacio[e.icono.clamp(0, iconosEspacio.length - 1).toInt()],
          color: Colors.white, size: widget.grande ? 20 : 17),
    );
    final texto = widget.detalle ?? '${widget.cantidad} ${widget.cantidad == 1 ? 'nota' : 'notas'}${e.conPin ? ' · PIN' : ''}';

    return Semantics(
      button: true,
      label: '${e.nombre}, $texto',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _presionada = true),
        onTapCancel: () => setState(() => _presionada = false),
        onTapUp: (_) => setState(() => _presionada = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _presionada ? 0.96 : 1,
          duration: Movimiento.corto,
          curve: Movimiento.curva,
          child: AnimatedContainer(
            duration: Movimiento.medio,
            curve: Movimiento.curva,
            height: widget.grande ? 150 : 64,
            decoration: BoxDecoration(color: pal.tinta, borderRadius: forma),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              Positioned.fill(
                child: CustomPaint(painter: PintorPatron(tipo: e.cubierta, color: pal.linea, paso: 12)),
              ),
              Padding(
                padding: EdgeInsets.all(widget.grande ? 14 : 12),
                child: widget.grande
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Hero(tag: 'icono-${e.id}', child: icono),
                          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e.nombre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: letraTitulo(widget.ajustes, size: 22, color: pal.texto)),
                            const SizedBox(height: 2),
                            Text(texto, style: TextStyle(fontSize: 12, color: pal.texto)),
                          ]),
                        ],
                      )
                    : Row(children: [
                        Hero(tag: 'icono-${e.id}', child: icono),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(e.nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: pal.texto)),
                        ),
                      ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
