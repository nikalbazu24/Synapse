import 'package:animations/animations.dart';
import 'package:flutter/material.dart';

import '../main.dart';
import '../modelos.dart';
import '../pantallas/editor.dart';
import '../tema.dart';

/// Una nota en una lista. Al tocarla se expande hasta convertirse en el editor.
class TarjetaNota extends StatelessWidget {
  const TarjetaNota({super.key, required this.nota, this.mostrarEspacio = true});

  final Nota nota;
  final bool mostrarEspacio;

  IconData get _icono => switch (nota.tipo) {
        TipoNota.lista => Icons.checklist_rounded,
        TipoNota.voz => Icons.mic_none_rounded,
        TipoNota.texto => Icons.notes_rounded,
      };

  String _cuando(DateTime d) {
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final dia = DateTime(d.year, d.month, d.day);
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    if (dia == hoy) return '$hh:$mm';
    if (hoy.difference(dia).inDays == 1) return 'Ayer';
    return '${d.day}/${d.month}';
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final e = almacen.espacio(nota.espacioId);
    final pal = paletaDe(e);
    final r = ajustes.radio * 0.75;
    final subtitulo = [
      if (mostrarEspacio) e?.nombre ?? 'Sin ordenar',
      if (nota.resumen.isNotEmpty) nota.resumen,
    ].join(' · ');

    return OpenContainer(
      transitionType: ContainerTransitionType.fadeThrough,
      transitionDuration: Movimiento.largo,
      closedElevation: 0,
      openElevation: 0,
      closedColor: t.superficie,
      openColor: t.fondo,
      middleColor: t.fondo,
      closedShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(r),
        side: BorderSide(color: t.borde),
      ),
      openBuilder: (context, _) => PantallaEditor(nota: nota),
      closedBuilder: (context, abrir) => InkWell(
        onTap: abrir,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: pal.tinta, borderRadius: BorderRadius.circular(r * 0.7)),
              child: Icon(_icono, color: pal.texto, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(nota.tituloVisible,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: t.texto)),
                if (subtitulo.isNotEmpty)
                  Text(subtitulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: t.textoSuave)),
              ]),
            ),
            const SizedBox(width: 8),
            if (nota.fijada) Icon(Icons.push_pin_outlined, size: 16, color: t.textoSuave),
            const SizedBox(width: 4),
            Text(_cuando(nota.editada), style: TextStyle(fontSize: 12, color: t.textoSuave)),
          ]),
        ),
      ),
    );
  }
}
