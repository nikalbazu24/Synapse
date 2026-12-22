import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ia/fechas.dart';
import '../main.dart';
import '../modelos.dart';
import '../servicios/recordatorios.dart';
import '../tema.dart';
import '../widgets/aparecer.dart';
import '../widgets/papel.dart';
import 'actualizar.dart';
import 'desbloqueo.dart';
import 'editor.dart';
import 'recordatorio.dart';
import 'sugerencia.dart';

/// Marca un recordatorio como hecho (o lo vuelve a activar) y reprograma su aviso.
void marcarHecho(Nota n, bool hecho) {
  n.hecho = hecho;
  almacen.guardarNota(n);
}

/// Sección de recordatorios: notificaciones, alertas y alarmas, ordenadas por
/// fecha o por espacio, con una barra para crearlos escribiendo.
class PantallaRecordatorios extends StatefulWidget {
  const PantallaRecordatorios({super.key, this.espacioInicial});
  final String? espacioInicial;

  @override
  State<PantallaRecordatorios> createState() => _PantallaRecordatoriosState();
}

class _PantallaRecordatoriosState extends State<PantallaRecordatorios> {
  final _texto = TextEditingController();
  RecordatorioDetectado? _det;
  int _aviso = 0;
  bool _avisoElegido = false;
  String? _espacioNuevo;
  bool _espacioElegido = false;

  /// Filtro por espacio: null = todos; '' = sin ordenar.
  late String? _filtro = widget.espacioInicial;
  bool _porEspacio = false;
  bool _verHechos = false;

  @override
  void initState() {
    super.initState();
    _texto.addListener(_leer);
  }

  @override
  void dispose() {
    _espera?.cancel();
    _texto.dispose();
    super.dispose();
  }

  Timer? _espera;
  String _leido = '';

  /// Espera una pausa al escribir antes de analizar el texto.
  void _leer() {
    if (_texto.text.trim() == _leido) return;
    _espera?.cancel();
    if (_texto.text.trim().isEmpty) {
      _leerAhora();
    } else {
      _espera = Timer(const Duration(milliseconds: 180), _leerAhora);
    }
  }

  void _leerAhora() {
    _espera?.cancel();
    if (!mounted) return;
    final t = _texto.text.trim();
    _leido = t;
    if (t.isEmpty) {
      setState(() => _det = null);
      return;
    }
    final d = detectarRecordatorio(t, DateTime.now());
    setState(() {
      _det = d;
      if (!_avisoElegido) _aviso = d.aviso;
      if (!_espacioElegido) {
        final n = Nota(id: '_', tipo: TipoNota.texto, titulo: d.titulo);
        _espacioNuevo = almacen.sugerirPara(n).espacioId;
      }
    });
  }

  Future<void> _agregar() async {
    _leerAhora();
    final d = _det;
    if (d == null || _texto.text.trim().isEmpty) return;
    var fecha = d.fecha?.fecha;
    var repetir = 0;
    var aviso = _aviso;
    if (fecha == null) {
      // Sin fecha escrita: se elige en la hoja.
      final r = await elegirRecordatorio(context, textoNota: _texto.text, tituloNota: d.titulo, aviso: _aviso);
      if (r == null || r.fecha == null) return;
      fecha = r.fecha;
      repetir = r.repetir;
      aviso = r.aviso;
    }
    final n = Nota(
      id: almacen.nuevoId(),
      tipo: TipoNota.texto,
      titulo: d.titulo,
      espacioId: _espacioNuevo,
      recordatorio: fecha,
      repetir: repetir,
      aviso: aviso,
    );
    almacen.guardarNota(n);
    final permiso = await Recordatorios.pedirPermiso(exacta: true);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    _texto.clear();
    setState(() {
      _avisoElegido = false;
      _espacioElegido = false;
    });
    if (!mounted) return;
    final e = almacen.espacio(n.espacioId);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(!permiso
          ? 'Quedó guardado, pero Android tiene bloqueadas las notificaciones de Synapse. Actívalas en Ajustes para que te avise.'
          : '${Recordatorios.nombresAviso[aviso]} · ${describirFecha(fecha!)}${e == null ? '' : ' · ${e.nombre}'}'),
      action: SnackBarAction(label: 'Deshacer', onPressed: () => almacen.borrarNota(n)),
    ));
  }

  Future<void> _cambiar(Nota n) async {
    final r = await elegirRecordatorio(
      context,
      textoNota: n.textoCompleto,
      tituloNota: n.tituloVisible,
      actual: n.recordatorio,
      repetir: n.repetir,
      aviso: n.aviso,
    );
    if (r == null) return;
    n
      ..recordatorio = r.fecha
      ..repetir = r.fecha == null ? 0 : r.repetir
      ..aviso = r.aviso
      ..hecho = false;
    almacen.guardarNota(n);
  }

  Future<void> _elegirEspacioNuevo() async {
    final d = await elegirEspacio(context, _espacioNuevo);
    if (d == null) return;
    setState(() {
      _espacioNuevo = d.espacioId;
      _espacioElegido = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([almacen, ajustes, bloqueo]),
      builder: (context, _) {
        final t = Tinta.de(context);
        final todos = almacen.notas.where((n) => n.recordatorio != null).toList()
          ..sort((a, b) => a.recordatorio!.compareTo(b.recordatorio!));
        final filtrados = todos.where((n) {
          if (_filtro == null) return true;
          if (_filtro!.isEmpty) return n.espacioId == null;
          return almacen.notasDe(_filtro!).contains(n);
        }).toList();
        final pendientes = filtrados.where((n) => !n.hecho).toList();
        final hechos = filtrados.where((n) => n.hecho).toList();
        final espaciosCon = <String?>{for (final n in todos) n.espacioId};

        return Scaffold(
          appBar: AppBar(
            backgroundColor: t.fondo,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text('Avisos', style: letraTitulo(ajustes, size: 26, color: t.texto)),
            actions: [
              IconButton(
                tooltip: _porEspacio ? 'Ordenar por fecha' : 'Agrupar por espacio',
                onPressed: () => setState(() => _porEspacio = !_porEspacio),
                icon: AnimatedSwitcher(
                  duration: Movimiento.corto,
                  child: Icon(_porEspacio ? Icons.event_note_rounded : Icons.auto_stories_outlined, key: ValueKey(_porEspacio)),
                ),
              ),
            ],
          ),
          body: FondoPapel(
            tipo: ajustes.papel,
            fondo: t.fondo,
            puntos: t.puntos,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
              children: [
                const AvisoActualizacion(),
                _barra(t),
                const SizedBox(height: 12),
                // Filtro por espacio.
                SizedBox(
                  height: 40,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    _filtroChip(t, null, 'Todos', null),
                    for (final e in almacen.espacios.where((e) => espaciosCon.contains(e.id) || _filtro == e.id))
                      _filtroChip(t, e.id, e.nombre, paletaDe(e).base),
                    if (espaciosCon.contains(null)) _filtroChip(t, '', 'Sin ordenar', t.textoSuave),
                  ]),
                ),
                const SizedBox(height: 8),
                if (pendientes.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Text(
                      'No hay recordatorios pendientes. Escribe arriba algo como\n"recuérdame llamar al apoderado el jueves a las 10".',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.textoSuave, height: 1.5),
                    ),
                  ),
                ...(_porEspacio ? _gruposPorEspacio(t, pendientes) : _gruposPorFecha(t, pendientes)),
                if (hechos.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _verHechos = !_verHechos),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(children: [
                        Text('HECHOS · ${hechos.length}',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: t.textoSuave)),
                        const Spacer(),
                        AnimatedRotation(
                          turns: _verHechos ? 0.5 : 0,
                          duration: Movimiento.medio,
                          child: Icon(Icons.expand_more_rounded, color: t.textoSuave),
                        ),
                      ]),
                    ),
                  ),
                  AnimatedSize(
                    duration: Movimiento.medio,
                    curve: Movimiento.curva,
                    alignment: Alignment.topCenter,
                    child: _verHechos
                        ? Column(children: [for (final n in hechos) _fila(t, n, atrasado: false)])
                        : const SizedBox(width: double.infinity),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _barra(Tinta t) {
    final d = _det;
    final acento = Theme.of(context).colorScheme.primary;
    final e = almacen.espacio(_espacioNuevo);
    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
        decoration: BoxDecoration(color: t.barra, borderRadius: BorderRadius.circular(ajustes.radio * 0.9)),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _texto,
              style: TextStyle(color: t.textoBarra, fontSize: 15),
              cursorColor: t.textoBarra,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _agregar(),
              decoration: InputDecoration(
                hintText: 'Recuérdame…',
                hintStyle: TextStyle(color: t.textoBarra.withValues(alpha: 0.6)),
                border: InputBorder.none,
              ),
            ),
          ),
          Material(
            color: acento,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _agregar,
              child: const SizedBox(
                width: 44,
                height: 44,
                child: Icon(Icons.add_alarm_rounded, color: Colors.white, semanticLabel: 'Agregar recordatorio'),
              ),
            ),
          ),
        ]),
      ),
      AnimatedSize(
        duration: Movimiento.medio,
        curve: Movimiento.curva,
        alignment: Alignment.topCenter,
        child: d == null
            ? const SizedBox(width: double.infinity)
            : Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.superficie,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: t.borde),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const SimboloSinapsis(tamano: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        d.fecha == null
                            ? 'Sinapsis: "${d.titulo}". No veo fecha; al agregar te pregunto cuándo.'
                            : 'Sinapsis: "${d.titulo}" · ${describirFecha(d.fecha!.fecha)}',
                        style: TextStyle(fontSize: 13, color: t.texto),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    for (var i = 0; i < 3; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: i < 2 ? 6 : 0),
                          child: ChoiceChip(
                            showCheckmark: false,
                            avatar: Icon(iconosAviso[i], size: 16),
                            label: Text(Recordatorios.nombresAviso[i], style: const TextStyle(fontSize: 12)),
                            selected: _aviso == i,
                            onSelected: (_) => setState(() {
                              _aviso = i;
                              _avisoElegido = true;
                            }),
                          ),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 6),
                  ActionChip(
                    avatar: CircleAvatar(radius: 5, backgroundColor: e == null ? t.textoSuave : paletaDe(e).base),
                    label: Text(e == null ? 'Sin ordenar · cambiar' : 'En ${e.nombre} · cambiar'),
                    onPressed: _elegirEspacioNuevo,
                  ),
                ]),
              ),
      ),
    ]);
  }

  Widget _filtroChip(Tinta t, String? id, String texto, Color? color) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          showCheckmark: false,
          avatar: color == null ? null : CircleAvatar(radius: 5, backgroundColor: color),
          label: Text(texto),
          selected: _filtro == id,
          onSelected: (_) => setState(() => _filtro = id),
        ),
      );

  List<Widget> _gruposPorFecha(Tinta t, List<Nota> notas) {
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final grupos = <String, List<Nota>>{'Atrasados': [], 'Hoy': [], 'Mañana': [], 'Próximos': []};
    for (final n in notas) {
      final f = n.recordatorio!;
      final dia = DateTime(f.year, f.month, f.day);
      if (f.isBefore(ahora) && n.repetir == 0) {
        grupos['Atrasados']!.add(n);
      } else if (dia == hoy) {
        grupos['Hoy']!.add(n);
      } else if (dia.difference(hoy).inDays == 1) {
        grupos['Mañana']!.add(n);
      } else {
        grupos['Próximos']!.add(n);
      }
    }
    return [
      for (final g in grupos.entries)
        if (g.value.isNotEmpty) ...[
          _titulo(t, g.key, rojo: g.key == 'Atrasados'),
          for (var i = 0; i < g.value.length; i++)
            Aparecer(orden: i, child: _fila(t, g.value[i], atrasado: g.key == 'Atrasados')),
        ],
    ];
  }

  List<Widget> _gruposPorEspacio(Tinta t, List<Nota> notas) {
    final grupos = <String?, List<Nota>>{};
    for (final n in notas) {
      grupos.putIfAbsent(n.espacioId, () => []).add(n);
    }
    final ahora = DateTime.now();
    return [
      for (final g in grupos.entries) ...[
        _titulo(t, almacen.espacio(g.key)?.nombre ?? 'Sin ordenar', color: g.key == null ? null : paletaDe(almacen.espacio(g.key)).base),
        for (var i = 0; i < g.value.length; i++)
          Aparecer(
            orden: i,
            child: _fila(t, g.value[i], atrasado: g.value[i].repetir == 0 && g.value[i].recordatorio!.isBefore(ahora)),
          ),
      ],
    ];
  }

  Widget _titulo(Tinta t, String texto, {bool rojo = false, Color? color}) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Row(children: [
          if (color != null) ...[CircleAvatar(radius: 5, backgroundColor: color), const SizedBox(width: 8)],
          Text(texto.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
                color: rojo ? const Color(0xFFB3261E) : t.textoSuave,
              )),
        ]),
      );

  Widget _fila(Tinta t, Nota n, {required bool atrasado}) => FilaRecordatorio(
        nota: n,
        atrasado: atrasado,
        onCambiar: () => _cambiar(n),
      );
}

/// Una fila de recordatorio: casilla de hecho, hora, título, espacio y tipo.
/// Se desliza para quitar el recordatorio (la nota se mantiene).
class FilaRecordatorio extends StatelessWidget {
  const FilaRecordatorio({super.key, required this.nota, this.atrasado = false, this.onCambiar, this.mostrarEspacio = true});
  final Nota nota;
  final bool atrasado;
  final VoidCallback? onCambiar;
  final bool mostrarEspacio;

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final n = nota;
    final f = n.recordatorio!;
    final e = almacen.espacio(n.espacioId);
    final hora = '${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';
    final detalle = [
      describirFecha(f).split(', ').first,
      if (n.repetir != 0) nombresRepetir[n.repetir].toLowerCase(),
      if (mostrarEspacio) e?.nombre ?? 'Sin ordenar',
    ].join(' · ');
    const colores = [Color(0xFFE6E0FF), Color(0xFFFBDCD0), Color(0xFF16161D)];
    const textos = [Color(0xFF3B2A99), Color(0xFF7F2F14), Color(0xFFFFFFFF)];
    final a = n.aviso.clamp(0, 2).toInt();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ObjectKey(n),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(color: const Color(0xFFB3261E), borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.alarm_off_rounded, color: Colors.white),
        ),
        onDismissed: (_) {
          final antes = (n.recordatorio, n.repetir, n.aviso);
          n
            ..recordatorio = null
            ..repetir = 0;
          almacen.guardarNota(n);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: const Text('Recordatorio quitado (la nota se mantiene)'),
            action: SnackBarAction(
              label: 'Deshacer',
              onPressed: () {
                n
                  ..recordatorio = antes.$1
                  ..repetir = antes.$2
                  ..aviso = antes.$3;
                almacen.guardarNota(n);
              },
            ),
          ));
        },
        child: Material(
          color: t.superficie,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: atrasado ? const Color(0xFFF3B9A3) : t.borde),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () async {
              if (!await asegurarAcceso(context, e)) return;
              if (context.mounted) {
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => PantallaEditor(nota: n)));
              }
            },
            onLongPress: onCambiar,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
              child: Row(children: [
                Checkbox(
                  value: n.hecho,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    marcarHecho(n, v ?? false);
                  },
                ),
                SizedBox(
                  width: 52,
                  child: Text(hora, style: letraTitulo(ajustes, size: 16, color: atrasado ? const Color(0xFFB3261E) : t.texto)),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    AnimatedDefaultTextStyle(
                      duration: Movimiento.medio,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: n.hecho ? t.textoSuave : t.texto,
                        decoration: n.hecho ? TextDecoration.lineThrough : TextDecoration.none,
                      ),
                      child: Text(notaVisible(n) ? n.tituloVisible : 'Recordatorio privado', maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: t.textoSuave)),
                  ]),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: colores[a], borderRadius: BorderRadius.circular(10)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(iconosAviso[a], size: 13, color: textos[a]),
                    const SizedBox(width: 3),
                    Text(Recordatorios.nombresAviso[a], style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textos[a])),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
