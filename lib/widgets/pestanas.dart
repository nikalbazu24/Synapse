import 'package:flutter/material.dart';

import '../modelos.dart';
import '../tema.dart';

/// Pestañas de cuaderno pegadas al borde derecho: lo plano contra el borde del
/// teléfono y lo curvo abierto hacia el contenido. Entran deslizándose una tras otra.
class PestanasEspacios extends StatefulWidget {
  const PestanasEspacios({
    super.key,
    required this.espacios,
    required this.onElegir,
    required this.onNuevo,
    this.activo,
  });

  final List<Espacio> espacios;
  final ValueChanged<Espacio> onElegir;
  final VoidCallback onNuevo;
  final String? activo;

  @override
  State<PestanasEspacios> createState() => _PestanasEspaciosState();
}

class _PestanasEspaciosState extends State<PestanasEspacios> with SingleTickerProviderStateMixin {
  late final AnimationController _entrada =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();

  @override
  void dispose() {
    _entrada.dispose();
    super.dispose();
  }

  Widget _animada(int i, Widget hijo) {
    final inicio = (i * 0.12).clamp(0.0, 0.6).toDouble();
    final anim = CurvedAnimation(
      parent: _entrada,
      curve: Interval(inicio, (inicio + 0.5).clamp(0.0, 1.0).toDouble(), curve: Curves.easeOutBack),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (_, child) => Transform.translate(offset: Offset(36 * (1 - anim.value), 0), child: child),
      child: hijo,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final lista = widget.espacios.take(6).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < lista.length; i++)
          _animada(
            i,
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _Pestana(
                espacio: lista[i],
                activa: lista[i].id == widget.activo,
                onTap: () => widget.onElegir(lista[i]),
              ),
            ),
          ),
        _animada(
          lista.length,
          Semantics(
            button: true,
            label: 'Nuevo espacio',
            child: GestureDetector(
              onTap: widget.onNuevo,
              // El borde derecho queda fuera de la pantalla: lo plano contra el borde.
              child: Transform.translate(
                offset: const Offset(1.5, 0),
                child: Container(
                  width: 27.5,
                  height: 44,
                  decoration: BoxDecoration(
                    color: t.superficie,
                    border: Border.all(color: t.borde),
                    borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
                  ),
                  child: Icon(Icons.add, size: 16, color: t.texto),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Pestana extends StatelessWidget {
  const _Pestana({required this.espacio, required this.activa, required this.onTap});
  final Espacio espacio;
  final bool activa;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pal = paletaDe(espacio);
    return Semantics(
      button: true,
      label: 'Espacio ${espacio.nombre}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Movimiento.medio,
          curve: Movimiento.curva,
          width: activa ? 34 : 26,
          height: 84,
          decoration: BoxDecoration(
            color: pal.base,
            // Lo curvo hacia el contenido (izquierda), lo plano contra el borde.
            borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
          ),
          alignment: Alignment.center,
          child: RotatedBox(
            quarterTurns: 3,
            child: Text(
              espacio.nombre,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}
