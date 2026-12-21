import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/papel.dart';
import 'desbloqueo.dart';

/// Crear o editar un espacio. La cubierta de arriba muestra en vivo cómo queda.
Future<void> mostrarNuevoEspacio(BuildContext context, {Espacio? editar}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Tinta.de(context).superficie,
    sheetAnimationStyle: AnimationStyle(duration: Movimiento.largo, curve: Movimiento.curva),
    builder: (_) => _HojaEspacio(editar: editar),
  );
}

class _HojaEspacio extends StatefulWidget {
  const _HojaEspacio({this.editar});
  final Espacio? editar;

  @override
  State<_HojaEspacio> createState() => _HojaEspacioState();
}

class _HojaEspacioState extends State<_HojaEspacio> {
  late final _nombre = TextEditingController(text: widget.editar?.nombre ?? '');
  final _clave = TextEditingController();
  late int _color = widget.editar?.color ?? almacen.espacios.length % paletas.length;
  late int _icono = widget.editar?.icono ?? 0;
  late Cubierta _cubierta = widget.editar?.cubierta ?? Cubierta.puntos;
  late String? _padre = widget.editar?.padreId;
  late bool _pin = widget.editar?.conPin ?? false;
  late final List<String> _claves = [...?widget.editar?.palabrasClave];
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _clave.dispose();
    super.dispose();
  }

  void _agregarClave() {
    final c = _clave.text.trim();
    if (c.isEmpty) return;
    setState(() {
      if (!_claves.contains(c)) _claves.add(c);
      _clave.clear();
    });
  }

  void _guardar() {
    if (_nombre.text.trim().isEmpty) {
      setState(() => _error = 'Escribe un nombre');
      return;
    }
    _agregarClave();
    HapticFeedback.mediumImpact();
    final e = widget.editar;
    if (e == null) {
      almacen.crearEspacio(
        nombre: _nombre.text,
        color: _color,
        icono: _icono,
        cubierta: _cubierta,
        padreId: _padre,
        palabrasClave: _claves,
        conPin: _pin,
      );
    } else {
      e
        ..nombre = _nombre.text.trim()
        ..color = _color
        ..icono = _icono
        ..cubierta = _cubierta
        ..conPin = _pin
        ..palabrasClave = _claves;
      almacen.actualizarEspacio(e);
      if (_padre != e.padreId) almacen.moverDentro(e.id, _padre);
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final pal = paletas[_color];
    final r = ajustes.radio;
    final posiblesPadres = almacen.espacios.where((x) => x.id != widget.editar?.id).toList();

    Widget etiqueta(String s) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(s, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textoSuave)),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.editar == null ? 'Nuevo espacio' : 'Editar espacio',
              style: letraTitulo(ajustes, size: 24, color: t.texto)),
          const SizedBox(height: 14),
          // Cubierta en vivo.
          AnimatedContainer(
            duration: Movimiento.medio,
            curve: Movimiento.curva,
            height: 118,
            decoration: BoxDecoration(
              color: pal.tinta,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(r),
                topRight: Radius.circular(r),
                bottomRight: Radius.circular(r),
                bottomLeft: Radius.circular(r < 8 ? r : 6),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: Movimiento.medio,
                  child: CustomPaint(
                    key: ValueKey('$_cubierta$_color'),
                    painter: PintorPatron(tipo: _cubierta, color: pal.linea, paso: 12),
                    size: Size.infinite,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    AnimatedContainer(
                      duration: Movimiento.medio,
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: pal.base, borderRadius: BorderRadius.circular(12)),
                      child: AnimatedSwitcher(
                        duration: Movimiento.corto,
                        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                        child: Icon(iconosEspacio[_icono], key: ValueKey(_icono), color: Colors.white, size: 20),
                      ),
                    ),
                    Text(
                      _nombre.text.trim().isEmpty ? 'Nombre del espacio' : _nombre.text.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: letraTitulo(ajustes, size: 24, color: pal.texto),
                    ),
                  ],
                ),
              ),
            ]),
          ),
          etiqueta('Nombre'),
          TextField(
            controller: _nombre,
            autofocus: widget.editar == null,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              hintText: 'Por ejemplo: Taller de emociones',
              errorText: _error,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          etiqueta('Color'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < paletas.length; i++)
              Semantics(
                button: true,
                selected: i == _color,
                label: paletas[i].nombre,
                child: GestureDetector(
                  onTap: () => setState(() => _color = i),
                  child: AnimatedContainer(
                    duration: Movimiento.corto,
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: paletas[i].base,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: i == _color ? t.texto : Colors.transparent, width: 3),
                    ),
                  ),
                ),
              ),
          ]),
          etiqueta('Cubierta'),
          Row(children: [
            for (final c in Cubierta.values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => setState(() => _cubierta = c),
                    child: AnimatedContainer(
                      duration: Movimiento.corto,
                      height: 48,
                      decoration: BoxDecoration(
                        color: pal.tinta,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c == _cubierta ? t.texto : t.borde, width: c == _cubierta ? 2 : 1),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(alignment: Alignment.center, children: [
                        Positioned.fill(child: CustomPaint(painter: PintorPatron(tipo: c, color: pal.linea, paso: 8))),
                        Text(
                          const {Cubierta.liso: 'Liso', Cubierta.puntos: 'Puntos', Cubierta.lineas: 'Líneas', Cubierta.cuadros: 'Cuadros'}[c]!,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: pal.texto),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
          etiqueta('Ícono'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < iconosEspacio.length; i++)
              Tooltip(
                message: nombresIconos[i],
                child: GestureDetector(
                  onTap: () => setState(() => _icono = i),
                  child: AnimatedContainer(
                    duration: Movimiento.corto,
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: i == _icono ? pal.base : t.fondo,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(iconosEspacio[i], color: i == _icono ? Colors.white : t.texto, size: 22),
                  ),
                ),
              ),
          ]),
          etiqueta('Palabras que le enseñan a Sinapsis de qué trata'),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in _claves)
              InputChip(
                label: Text(c),
                onDeleted: () => setState(() => _claves.remove(c)),
                backgroundColor: pal.tinta,
                labelStyle: TextStyle(color: pal.texto),
                side: BorderSide.none,
              ),
          ]),
          const SizedBox(height: 6),
          TextField(
            controller: _clave,
            onSubmitted: (_) => _agregarClave(),
            decoration: InputDecoration(
              hintText: 'Agregar palabra y presionar Enter',
              suffixIcon: IconButton(tooltip: 'Agregar palabra', icon: const Icon(Icons.add), onPressed: _agregarClave),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          if (posiblesPadres.isNotEmpty) ...[
            etiqueta('Dentro de'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              ChoiceChip(label: const Text('Ninguno'), selected: _padre == null, onSelected: (_) => setState(() => _padre = null)),
              for (final p in posiblesPadres)
                ChoiceChip(label: Text(p.nombre), selected: _padre == p.id, onSelected: (_) => setState(() => _padre = p.id)),
            ]),
          ],
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Bloquear con rostro, huella o PIN'),
            subtitle: Text(bloqueo.tienePin
                ? 'Se pedirá al abrir el espacio. Sus notas no aparecen en el inicio ni en la búsqueda hasta desbloquearlo.'
                : 'Primero crearás un PIN de respaldo.'),
            value: _pin,
            onChanged: (v) async {
              if (v && !bloqueo.tienePin) {
                final ok = await configurarPin(context);
                if (!ok) return;
              }
              setState(() => _pin = v);
            },
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _guardar,
              style: FilledButton.styleFrom(
                backgroundColor: t.barra,
                foregroundColor: t.textoBarra,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              child: Text(widget.editar == null ? 'Crear espacio' : 'Guardar cambios', style: const TextStyle(fontSize: 16)),
            ),
          ),
        ]),
      ),
    );
  }
}
