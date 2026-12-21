import 'package:flutter/material.dart';

import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/aparecer.dart';
import '../widgets/papel.dart';
import '../widgets/tarjeta_nota.dart';
import 'desbloqueo.dart';
import 'editor.dart';
import 'nuevo_espacio.dart';
import 'recordatorios.dart';

/// Lista de notas: de un espacio o de una colección que se arma sola.
class PantallaListaNotas extends StatelessWidget {
  const PantallaListaNotas._({required this.titulo, required this.filtro, this.espacio, this.vacio = 'No hay notas aquí todavía.'});

  factory PantallaListaNotas.deEspacio(Espacio e) => PantallaListaNotas._(
        titulo: e.nombre,
        espacio: e,
        filtro: (n) => almacen.notasDe(e.id).contains(n),
        vacio: 'Este espacio está vacío. Las notas que traten de este tema llegarán solas.',
      );

  factory PantallaListaNotas.vozSemana() {
    final semana = DateTime.now().subtract(const Duration(days: 7));
    return PantallaListaNotas._(
      titulo: 'Voz de esta semana',
      filtro: (n) => n.tipo == TipoNota.voz && n.creada.isAfter(semana),
    );
  }

  factory PantallaListaNotas.listas() =>
      PantallaListaNotas._(titulo: 'Listas', filtro: (n) => n.tipo == TipoNota.lista);

  factory PantallaListaNotas.fijadas() =>
      PantallaListaNotas._(titulo: 'Fijadas', filtro: (n) => n.fijada);

  factory PantallaListaNotas.sinOrdenar() => PantallaListaNotas._(
        titulo: 'Sin ordenar',
        filtro: (n) => n.espacioId == null,
        vacio: 'Todo está en su lugar.',
      );

  final String titulo;
  final bool Function(Nota) filtro;
  final Espacio? espacio;
  final String vacio;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([almacen, ajustes]),
      builder: (context, _) {
        final t = Tinta.de(context);
        final notas = almacen.recientes.where((n) => filtro(n) && (espacio != null || notaVisible(n))).toList()
          ..sort((a, b) => (b.fijada ? 1 : 0).compareTo(a.fijada ? 1 : 0));
        final e = espacio;
        final pal = paletaDe(e);
        final hijos = e == null ? <Espacio>[] : almacen.hijos(e.id);
        return Scaffold(
          appBar: AppBar(
            backgroundColor: e == null ? t.fondo : pal.tinta,
            foregroundColor: e == null ? t.texto : pal.texto,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Row(children: [
              if (e != null)
                Hero(
                  tag: 'icono-${e.id}',
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(color: pal.base, borderRadius: BorderRadius.circular(10)),
                    child: Icon(iconosEspacio[e.icono.clamp(0, iconosEspacio.length - 1).toInt()],
                        color: Colors.white, size: 18),
                  ),
                ),
              if (e != null) const SizedBox(width: 10),
              Flexible(
                child: Text(titulo,
                    overflow: TextOverflow.ellipsis,
                    style: letraTitulo(ajustes, size: 22, color: e == null ? t.texto : pal.texto)),
              ),
            ]),
            actions: [
              if (e != null)
                IconButton(
                  tooltip: 'Editar espacio',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => mostrarNuevoEspacio(context, editar: e),
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => PantallaEditor(tipoNuevo: TipoNota.texto, espacioInicial: e?.id))),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Nota'),
          ),
          body: FondoPapel(
            tipo: e?.cubierta ?? ajustes.papel,
            fondo: t.fondo,
            puntos: t.puntos,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
              children: [
                if (hijos.isNotEmpty) ...[
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final h in hijos)
                      ActionChip(
                        avatar: CircleAvatar(radius: 5, backgroundColor: paletaDe(h).base),
                        label: Text('${h.nombre} · ${almacen.notasDe(h.id).length}'),
                        backgroundColor: t.superficie,
                        side: BorderSide(color: t.borde),
                        onPressed: () async {
                          if (!await asegurarAcceso(context, h)) return;
                          if (context.mounted) {
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => PantallaListaNotas.deEspacio(h)));
                          }
                        },
                      ),
                  ]),
                  const SizedBox(height: 16),
                ],
                if (e != null) ..._recordatoriosDe(context, t, e),
                if (notas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Text(vacio, textAlign: TextAlign.center, style: TextStyle(color: t.textoSuave)),
                  ),
                for (var i = 0; i < notas.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Aparecer(
                      orden: i,
                      child: TarjetaNota(key: ValueKey(notas[i].id), nota: notas[i], mostrarEspacio: e == null),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Apartado de recordatorios dentro de un espacio.
List<Widget> _recordatoriosDe(BuildContext context, Tinta t, Espacio e) {
  final recs = almacen.notasDe(e.id).where((n) => n.recordatorio != null && !n.hecho).toList()
    ..sort((a, b) => a.recordatorio!.compareTo(b.recordatorio!));
  if (recs.isEmpty) return [];
  final ahora = DateTime.now();
  return [
    Row(children: [
      Icon(Icons.notifications_active_outlined, size: 16, color: t.textoSuave),
      const SizedBox(width: 6),
      Expanded(
        child: Text('RECORDATORIOS',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: t.textoSuave)),
      ),
      TextButton(
        onPressed: () =>
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => PantallaRecordatorios(espacioInicial: e.id))),
        child: Text('Ver todos (${recs.length})'),
      ),
    ]),
    for (final n in recs.take(4))
      FilaRecordatorio(
        nota: n,
        mostrarEspacio: n.espacioId != e.id,
        atrasado: n.repetir == 0 && n.recordatorio!.isBefore(ahora),
      ),
    const SizedBox(height: 12),
    Text('NOTAS', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: t.textoSuave)),
    const SizedBox(height: 8),
  ];
}

/// Búsqueda en todas las notas, mientras escribes.
class PantallaBuscar extends StatefulWidget {
  const PantallaBuscar({super.key});

  @override
  State<PantallaBuscar> createState() => _PantallaBuscarState();
}

class _PantallaBuscarState extends State<PantallaBuscar> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final r = almacen.buscar(_q).where(notaVisible).toList();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.fondo,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: TextField(
          autofocus: true,
          onChanged: (v) => setState(() => _q = v),
          decoration: const InputDecoration(hintText: 'Buscar en todas tus notas', border: InputBorder.none),
        ),
      ),
      body: AnimatedSwitcher(
        duration: Movimiento.medio,
        child: ListView.builder(
          key: ValueKey(_q),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          itemCount: r.isEmpty ? 1 : r.length,
          itemBuilder: (_, i) => r.isEmpty
              ? Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Text('No encontré notas con "$_q".',
                      textAlign: TextAlign.center, style: TextStyle(color: t.textoSuave)),
                )
              : Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Aparecer(orden: i, child: TarjetaNota(nota: r[i])),
                ),
        ),
      ),
    );
  }
}
