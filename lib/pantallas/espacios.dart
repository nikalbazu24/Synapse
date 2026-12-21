import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/aparecer.dart';
import '../widgets/papel.dart';
import '../widgets/tarjeta_espacio.dart';
import 'desbloqueo.dart';
import 'lista_notas.dart';
import 'nuevo_espacio.dart';

/// Organizar espacios: mantén presionado un espacio y suéltalo sobre otro para
/// meterlo dentro. También se puede ver como estantería.
class PantallaEspacios extends StatefulWidget {
  const PantallaEspacios({super.key});

  @override
  State<PantallaEspacios> createState() => _PantallaEspaciosState();
}

class _PantallaEspaciosState extends State<PantallaEspacios> {
  bool _arbol = true;
  final Set<String> _abiertos = {};
  String? _sobre;

  void _mover(String id, String? padre) {
    if (almacen.moverDentro(id, padre)) {
      HapticFeedback.mediumImpact();
      if (padre != null) _abiertos.add(padre);
      final e = almacen.espacio(id);
      final p = almacen.espacio(padre);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(p == null ? '${e?.nombre} quedó en el nivel principal' : '${e?.nombre} ahora está dentro de ${p.nombre}'),
      ));
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No se puede meter un espacio dentro de sí mismo')));
    }
  }

  Future<void> _abrir(Espacio e) async {
    if (!await asegurarAcceso(context, e)) return;
    if (mounted) Navigator.of(context).push(MaterialPageRoute(builder: (_) => PantallaListaNotas.deEspacio(e)));
  }

  void _subirBajar(Espacio e, int delta) {
    final hermanos = e.padreId == null ? almacen.raices : almacen.hijos(e.padreId!);
    final i = hermanos.indexOf(e);
    final j = (i + delta).clamp(0, hermanos.length - 1).toInt();
    if (i == j) return;
    hermanos
      ..removeAt(i)
      ..insert(j, e);
    almacen.reordenar(hermanos);
  }

  Future<void> _borrar(Espacio e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Borrar ${e.nombre}?'),
        content: const Text('Sus notas no se borran: pasan al espacio de arriba o quedan sin ordenar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Borrar espacio')),
        ],
      ),
    );
    if (ok == true) almacen.borrarEspacio(e);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([almacen, ajustes]),
      builder: (context, _) {
        final t = Tinta.de(context);
        return Scaffold(
          appBar: AppBar(
            backgroundColor: t.fondo,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text('Organiza a tu manera', style: letraTitulo(ajustes, size: 22, color: t.texto)),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => mostrarNuevoEspacio(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Espacio'),
          ),
          body: FondoPapel(
            tipo: ajustes.papel,
            fondo: t.fondo,
            puntos: t.puntos,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              children: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Árbol'), icon: Icon(Icons.account_tree_outlined)),
                    ButtonSegment(value: false, label: Text('Estantería'), icon: Icon(Icons.grid_view_rounded)),
                  ],
                  selected: {_arbol},
                  onSelectionChanged: (s) => setState(() => _arbol = s.first),
                ),
                const SizedBox(height: 16),
                AnimatedSwitcher(
                  duration: Movimiento.medio,
                  switchInCurve: Movimiento.curva,
                  child: _arbol ? _vistaArbol(t) : _vistaEstanteria(t),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _vistaEstanteria(Tinta t) => GridView.count(
        key: const ValueKey('estanteria'),
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.05,
        children: [
          for (var i = 0; i < almacen.espacios.length; i++)
            Aparecer(
              orden: i,
              child: TarjetaEspacio(
                espacio: almacen.espacios[i],
                ajustes: ajustes,
                cantidad: almacen.notasDe(almacen.espacios[i].id).length,
                onTap: () => _abrir(almacen.espacios[i]),
              ),
            ),
        ],
      );

  Widget _vistaArbol(Tinta t) {
    final filas = <Widget>[];
    void agregar(Espacio e, int nivel) {
      filas.add(_fila(t, e, nivel));
      if (_abiertos.contains(e.id)) {
        for (final h in almacen.hijos(e.id)) {
          agregar(h, nivel + 1);
        }
      }
    }

    for (final e in almacen.raices) {
      agregar(e, 0);
    }

    return Column(
      key: const ValueKey('arbol'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: t.superficie,
            borderRadius: BorderRadius.circular(ajustes.radio),
            border: Border.all(color: t.borde),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: AnimatedSize(
            duration: Movimiento.medio,
            curve: Movimiento.curva,
            alignment: Alignment.topCenter,
            child: Column(children: filas),
          ),
        ),
        const SizedBox(height: 12),
        DragTarget<String>(
          onWillAcceptWithDetails: (d) => almacen.espacio(d.data)?.padreId != null,
          onAcceptWithDetails: (d) => _mover(d.data, null),
          builder: (_, candidatos, __) => AnimatedContainer(
            duration: Movimiento.corto,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: candidatos.isNotEmpty ? t.superficie : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: t.textoSuave.withValues(alpha: 0.4)),
            ),
            child: Text('Suelta aquí para dejarlo en el nivel principal',
                style: TextStyle(fontSize: 13, color: t.textoSuave)),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Mantén presionado un espacio y arrástralo sobre otro para meterlo dentro.',
          style: TextStyle(fontSize: 13, color: t.textoSuave, height: 1.5),
        ),
      ],
    );
  }

  Widget _fila(Tinta t, Espacio e, int nivel) {
    final pal = paletaDe(e);
    final hijos = almacen.hijos(e.id);
    final abierto = _abiertos.contains(e.id);
    final resaltada = _sobre == e.id;

    final contenido = Row(children: [
      SizedBox(width: 8.0 + nivel * 22),
      Icon(Icons.drag_indicator_rounded, size: 18, color: t.textoSuave),
      const SizedBox(width: 6),
      Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(color: pal.base, borderRadius: BorderRadius.circular(10)),
        child: Icon(iconosEspacio[e.icono.clamp(0, iconosEspacio.length - 1).toInt()], color: Colors.white, size: 17),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(e.nombre,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: nivel == 0 ? FontWeight.w600 : FontWeight.w400, fontSize: 15, color: t.texto)),
      ),
      if (e.conPin) Icon(Icons.lock_outline_rounded, size: 15, color: t.textoSuave),
      const SizedBox(width: 6),
      Text('${almacen.notasDe(e.id).length}', style: TextStyle(fontSize: 13, color: t.textoSuave)),
      if (hijos.isNotEmpty)
        IconButton(
          tooltip: abierto ? 'Cerrar' : 'Abrir',
          onPressed: () => setState(() => abierto ? _abiertos.remove(e.id) : _abiertos.add(e.id)),
          icon: AnimatedRotation(
            turns: abierto ? 0.25 : 0,
            duration: Movimiento.medio,
            child: const Icon(Icons.chevron_right_rounded),
          ),
        )
      else
        const SizedBox(width: 12),
      PopupMenuButton<String>(
        tooltip: 'Opciones de ${e.nombre}',
        onSelected: (v) {
          switch (v) {
            case 'subir':
              _subirBajar(e, -1);
            case 'bajar':
              _subirBajar(e, 1);
            case 'raiz':
              _mover(e.id, null);
            case 'editar':
              mostrarNuevoEspacio(context, editar: e);
            case 'borrar':
              _borrar(e);
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'subir', child: Text('Subir')),
          const PopupMenuItem(value: 'bajar', child: Text('Bajar')),
          if (e.padreId != null) const PopupMenuItem(value: 'raiz', child: Text('Sacar al nivel principal')),
          const PopupMenuItem(value: 'editar', child: Text('Editar')),
          const PopupMenuItem(value: 'borrar', child: Text('Borrar')),
        ],
      ),
    ]);

    return DragTarget<String>(
      key: ValueKey(e.id),
      onWillAcceptWithDetails: (d) {
        final ok = d.data != e.id;
        if (ok) setState(() => _sobre = e.id);
        return ok;
      },
      onLeave: (_) => setState(() => _sobre = null),
      onAcceptWithDetails: (d) {
        setState(() => _sobre = null);
        _mover(d.data, e.id);
      },
      builder: (_, __, ___) => LongPressDraggable<String>(
        data: e.id,
        onDragStarted: () => HapticFeedback.selectionClick(),
        feedback: Material(
          color: Colors.transparent,
          child: Transform.rotate(
            angle: -0.04,
            child: Container(
              width: 260,
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: t.superficie,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: pal.base, width: 2),
                boxShadow: const [BoxShadow(color: Color(0x30000000), blurRadius: 24, offset: Offset(0, 10))],
              ),
              child: Row(children: [
                Container(width: 24, height: 24, decoration: BoxDecoration(color: pal.base, borderRadius: BorderRadius.circular(8))),
                const SizedBox(width: 10),
                Text(e.nombre, style: TextStyle(fontWeight: FontWeight.w600, color: t.texto)),
              ]),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: SizedBox(height: 52, child: contenido)),
        child: InkWell(
          onTap: () => _abrir(e),
          child: AnimatedContainer(
            duration: Movimiento.corto,
            height: 52,
            decoration: BoxDecoration(
              color: resaltada ? pal.tinta : Colors.transparent,
              border: resaltada ? Border.all(color: pal.base, width: 2) : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: contenido,
          ),
        ),
      ),
    );
  }
}
