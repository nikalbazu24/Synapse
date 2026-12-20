import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ia/clasificador.dart';
import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/aparecer.dart';
import '../widgets/papel.dart';
import 'sugerencia.dart';

/// Editor de notas. Mientras escribes, Sinapsis (la IA de la app) lee la nota
/// y te dice dónde la guardaría. Al salir la guarda sola, o te pregunta si
/// quieres crear un espacio nuevo con ese tema.
class PantallaEditor extends StatefulWidget {
  const PantallaEditor({
    super.key,
    this.nota,
    this.tipoNuevo = TipoNota.texto,
    this.espacioInicial,
    this.textoInicial,
  });

  final Nota? nota;
  final TipoNota tipoNuevo;
  final String? espacioInicial;

  /// Texto dictado por voz que llega desde la pantalla de grabación.
  final String? textoInicial;

  @override
  State<PantallaEditor> createState() => _PantallaEditorState();
}

class _PantallaEditorState extends State<PantallaEditor> {
  late final Nota _nota;
  late final bool _esNueva;
  late final TextEditingController _titulo;
  late final TextEditingController _cuerpo;
  final _nuevoItem = TextEditingController();
  final _focoItem = FocusNode();

  /// La persona eligió el espacio a mano: la IA no lo cambia.
  bool _espacioManual = false;
  bool _saliendo = false;
  Sugerencia? _sugerencia;
  Timer? _espera;

  @override
  void initState() {
    super.initState();
    _esNueva = widget.nota == null;
    _nota = widget.nota ??
        Nota(
          id: almacen.nuevoId(),
          tipo: widget.tipoNuevo,
          cuerpo: widget.textoInicial ?? '',
          espacioId: widget.espacioInicial,
        );
    _espacioManual = _nota.espacioId != null;
    _titulo = TextEditingController(text: _nota.titulo);
    _cuerpo = TextEditingController(text: _nota.cuerpo);
    _titulo.addListener(_alCambiar);
    _cuerpo.addListener(_alCambiar);
    if (_nota.textoCompleto.trim().isNotEmpty) _pensar();
  }

  @override
  void dispose() {
    _espera?.cancel();
    _titulo.dispose();
    _cuerpo.dispose();
    _nuevoItem.dispose();
    _focoItem.dispose();
    super.dispose();
  }

  void _alCambiar() {
    _nota.titulo = _titulo.text;
    _nota.cuerpo = _cuerpo.text;
    _nota.etiquetas = RegExp(r'#([A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_]+)')
        .allMatches('${_titulo.text} ${_cuerpo.text}')
        .map((m) => m.group(1)!)
        .toSet()
        .toList();
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 700), _pensar);
  }

  /// Le pregunta a la IA de qué trata la nota.
  void _pensar() {
    if (!mounted) return;
    if (_nota.estaVacia) {
      setState(() => _sugerencia = null);
      return;
    }
    setState(() => _sugerencia = almacen.sugerirPara(_nota));
  }

  void _usarSugerencia() {
    final s = _sugerencia;
    if (s?.espacioId == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _nota.espacioId = s!.espacioId;
      _espacioManual = true;
    });
  }

  Future<void> _elegirEspacio() async {
    final d = await elegirEspacio(context, _nota.espacioId);
    if (d == null) return;
    setState(() {
      _nota.espacioId = d.espacioId;
      _espacioManual = true;
    });
  }

  /// Guarda y, si hace falta, ordena la nota antes de cerrar.
  Future<void> _cerrar() async {
    if (_saliendo) return;
    _espera?.cancel();
    final mensajero = ScaffoldMessenger.of(context);
    String? aviso;

    if (_nota.estaVacia) {
      if (!_esNueva) almacen.borrarNota(_nota);
    } else {
      if (_nota.espacioId == null && !_espacioManual) {
        final s = almacen.sugerirPara(_nota);
        if (s.encontro && ajustes.iaAutomatica) {
          _nota.espacioId = s.espacioId;
          aviso = 'Sinapsis la guardó en ${almacen.espacio(s.espacioId)?.nombre}';
        } else {
          final d = await preguntarDestino(context, _nota, s);
          if (!mounted) return;
          if (d == null) return; // Cerró la hoja: sigue editando.
          _nota.espacioId = d.espacioId;
          final e = almacen.espacio(d.espacioId);
          aviso = e == null ? 'Nota guardada sin ordenar' : 'Guardada en ${e.nombre}';
        }
      }
      almacen.guardarNota(_nota);
    }

    setState(() => _saliendo = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pop();
      if (aviso != null) {
        final nota = _nota;
        mensajero.showSnackBar(SnackBar(
          content: Text(aviso),
          action: SnackBarAction(
            label: 'Cambiar',
            onPressed: () async {
              final ctx = navegador.currentContext;
              if (ctx == null) return;
              final d = await elegirEspacio(ctx, nota.espacioId);
              if (d == null) return;
              nota.espacioId = d.espacioId;
              almacen.guardarNota(nota);
            },
          ),
        ));
      }
    });
  }

  void _borrar() {
    final nota = _nota;
    final mensajero = ScaffoldMessenger.of(context);
    if (!_esNueva) almacen.borrarNota(nota);
    setState(() => _saliendo = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pop();
      if (!_esNueva) {
        mensajero.showSnackBar(SnackBar(
          content: const Text('Nota borrada'),
          action: SnackBarAction(label: 'Deshacer', onPressed: () => almacen.restaurarNota(nota)),
        ));
      }
    });
  }

  void _agregarItem() {
    final texto = _nuevoItem.text.trim();
    if (texto.isEmpty) return;
    setState(() => _nota.items.add(ItemLista(texto: texto)));
    _nuevoItem.clear();
    _focoItem.requestFocus();
    _alCambiar();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final e = almacen.espacio(_nota.espacioId);
    final pal = paletaDe(e);
    return PopScope(
      canPop: _saliendo,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cerrar();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: t.fondo,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Guardar y volver',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _cerrar,
          ),
          titleSpacing: 0,
          title: Align(
            alignment: Alignment.centerLeft,
            child: AnimatedSwitcher(
              duration: Movimiento.medio,
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a),
                  child: c,
                ),
              ),
              child: ActionChip(
                key: ValueKey(e?.id),
                onPressed: _elegirEspacio,
                avatar: CircleAvatar(radius: 5, backgroundColor: e == null ? t.textoSuave : pal.base),
                label: Text(e?.nombre ?? 'Sin ordenar'),
                backgroundColor: e == null ? t.superficie : pal.tinta,
                labelStyle: TextStyle(color: e == null ? t.texto : pal.texto, fontWeight: FontWeight.w600),
                side: BorderSide(color: e == null ? t.borde : pal.tinta),
              ),
            ),
          ),
          actions: [
            IconButton(
              tooltip: _nota.fijada ? 'Desfijar' : 'Fijar',
              icon: AnimatedSwitcher(
                duration: Movimiento.corto,
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: Icon(_nota.fijada ? Icons.push_pin : Icons.push_pin_outlined, key: ValueKey(_nota.fijada)),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                setState(() => _nota.fijada = !_nota.fijada);
              },
            ),
            PopupMenuButton<String>(
              tooltip: 'Más opciones',
              onSelected: (v) {
                if (v == 'md') {
                  Clipboard.setData(ClipboardData(text: _nota.aMarkdown(e?.nombre)));
                  ScaffoldMessenger.of(context)
                      .showSnackBar(const SnackBar(content: Text('Copiada como Markdown')));
                } else if (v == 'borrar') {
                  _borrar();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'md', child: Text('Copiar como Markdown')),
                PopupMenuItem(value: 'borrar', child: Text('Borrar nota')),
              ],
            ),
          ],
        ),
        body: FondoPapel(
          tipo: ajustes.papel,
          fondo: t.fondo,
          puntos: t.puntos,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 120),
            children: [
              TextField(
                controller: _titulo,
                autofocus: _esNueva && widget.textoInicial == null && widget.tipoNuevo == TipoNota.texto,
                textCapitalization: TextCapitalization.sentences,
                style: letraTitulo(ajustes, size: 28, color: t.texto),
                maxLines: null,
                decoration: InputDecoration(
                  hintText: _nota.tipo == TipoNota.lista ? 'Nombre de la lista' : 'Título',
                  hintStyle: letraTitulo(ajustes, size: 28, color: t.textoSuave.withValues(alpha: 0.5)),
                  border: InputBorder.none,
                ),
              ),
              _ChipSinapsis(
                sugerencia: _sugerencia,
                yaEnEspacio: _nota.espacioId != null,
                onUsar: _usarSugerencia,
              ),
              const SizedBox(height: 8),
              if (_nota.tipo == TipoNota.voz)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Icon(Icons.mic_none_rounded, size: 16, color: t.textoSuave),
                    const SizedBox(width: 6),
                    Text('Dictada y transcrita en el teléfono', style: TextStyle(fontSize: 13, color: t.textoSuave)),
                  ]),
                ),
              if (_nota.tipo != TipoNota.lista)
                TextField(
                  controller: _cuerpo,
                  autofocus: _esNueva && widget.textoInicial == null && widget.tipoNuevo != TipoNota.texto,
                  maxLines: null,
                  minLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(fontSize: 17, height: 1.6, color: t.texto),
                  decoration: InputDecoration(
                    hintText: 'Escribe… usa #etiquetas si quieres',
                    hintStyle: TextStyle(color: t.textoSuave.withValues(alpha: 0.6)),
                    border: InputBorder.none,
                  ),
                )
              else
                _listaItems(t),
              if (_nota.etiquetas.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final et in _nota.etiquetas)
                    Aparecer(
                      key: ValueKey(et),
                      child: Chip(
                        label: Text('#$et'),
                        labelStyle: TextStyle(fontSize: 13, color: pal.texto),
                        backgroundColor: pal.tinta,
                        side: BorderSide.none,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _listaItems(Tinta t) {
    return AnimatedSize(
      duration: Movimiento.medio,
      curve: Movimiento.curva,
      alignment: Alignment.topCenter,
      child: Column(children: [
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: _nota.items.length,
          onReorder: (a, b) {
            setState(() {
              if (b > a) b--;
              final it = _nota.items.removeAt(a);
              _nota.items.insert(b, it);
            });
          },
          itemBuilder: (_, i) {
            final it = _nota.items[i];
            return Dismissible(
              key: ObjectKey(it),
              direction: DismissDirection.endToStart,
              onDismissed: (_) {
                setState(() => _nota.items.remove(it));
                _alCambiar();
              },
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 16),
                child: Icon(Icons.delete_outline, color: t.textoSuave),
              ),
              child: Aparecer(
                desde: 8,
                child: Row(children: [
                  ReorderableDragStartListener(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(Icons.drag_indicator_rounded, size: 18, color: t.textoSuave),
                    ),
                  ),
                  Checkbox(
                    value: it.hecho,
                    onChanged: (v) {
                      HapticFeedback.selectionClick();
                      setState(() => it.hecho = v ?? false);
                    },
                  ),
                  Expanded(
                    child: AnimatedDefaultTextStyle(
                      duration: Movimiento.medio,
                      style: TextStyle(
                        fontSize: 16,
                        color: it.hecho ? t.textoSuave : t.texto,
                        decoration: it.hecho ? TextDecoration.lineThrough : TextDecoration.none,
                      ),
                      child: Text(it.texto),
                    ),
                  ),
                ]),
              ),
            );
          },
        ),
        Row(children: [
          const SizedBox(width: 8),
          Icon(Icons.add_rounded, color: t.textoSuave),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _nuevoItem,
              focusNode: _focoItem,
              autofocus: _esNueva && widget.tipoNuevo == TipoNota.lista,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _agregarItem(),
              decoration: const InputDecoration(hintText: 'Agregar elemento', border: InputBorder.none),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// La pista de Sinapsis bajo el título, que cambia con una animación suave.
class _ChipSinapsis extends StatelessWidget {
  const _ChipSinapsis({required this.sugerencia, required this.yaEnEspacio, required this.onUsar});

  final Sugerencia? sugerencia;
  final bool yaEnEspacio;
  final VoidCallback onUsar;

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final s = sugerencia;
    Widget? contenido;
    if (s != null && !yaEnEspacio) {
      final e = almacen.espacio(s.espacioId);
      final pal = paletaDe(e);
      contenido = Material(
        key: ValueKey('${s.espacioId}-${s.temaPropuesto}'),
        color: e == null ? t.superficie : pal.tinta,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: e == null ? null : onUsar,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
            child: Row(children: [
              const SimboloSinapsis(tamano: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  e == null
                      ? 'Sinapsis: parece un tema nuevo, "${s.temaPropuesto}". Te preguntaré al salir.'
                      : 'Sinapsis: esto parece de ${e.nombre}',
                  style: TextStyle(fontSize: 13, color: e == null ? t.textoSuave : pal.texto),
                ),
              ),
              if (e != null)
                Text('Usar', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: pal.texto)),
            ]),
          ),
        ),
      );
    }
    return AnimatedSize(
      duration: Movimiento.medio,
      curve: Movimiento.curva,
      child: AnimatedSwitcher(
        duration: Movimiento.medio,
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.95, end: 1.0).animate(a), child: c),
        ),
        child: contenido ?? const SizedBox(width: double.infinity, key: ValueKey('vacio')),
      ),
    );
  }
}
