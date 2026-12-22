import 'package:flutter/material.dart';

import '../servicios/recordatorios.dart';
import '../tema.dart';
import 'recordatorio.dart' show iconosAviso;

/// Panel para revisar y probar los avisos en este teléfono.
class PanelAvisos extends StatefulWidget {
  const PanelAvisos({super.key});

  @override
  State<PanelAvisos> createState() => _PanelAvisosState();
}

class _PanelAvisosState extends State<PanelAvisos> {
  EstadoAvisos? _estado;
  late final AppLifecycleListener _ciclo;

  @override
  void initState() {
    super.initState();
    // Al volver de los Ajustes de Android se actualiza solo.
    _ciclo = AppLifecycleListener(onResume: _revisar);
    _revisar();
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  Future<void> _revisar() async {
    final e = await Recordatorios.estado();
    if (mounted) setState(() => _estado = e);
  }

  Future<void> _probar(int aviso) async {
    final permiso = await Recordatorios.pedirPermiso(exacta: true);
    final ok = permiso && await Recordatorios.probar(aviso);
    await _revisar();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok
          ? 'Llega en 10 segundos. Puedes bloquear el teléfono o salir de la app.'
          : permiso
              ? 'No se pudo programar la prueba.'
              : 'Android tiene bloqueadas las notificaciones de Synapse. Actívalas en Ajustes.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final e = _estado;
    Widget fila(String texto, bool bien, String siNo) => ListTile(
          dense: true,
          leading: Icon(bien ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
              color: bien ? const Color(0xFF0E8C7A) : const Color(0xFFE0613A)),
          title: Text(texto, style: const TextStyle(fontSize: 15)),
          subtitle: bien ? null : Text(siNo),
          onTap: bien
              ? null
              : () async {
                  await Recordatorios.pedirPermiso(exacta: true);
                  await _revisar();
                },
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (e != null) ...[
        fila('Permiso de notificaciones', e.permiso, 'Bloqueado: toca para darlo'),
        fila('Alarmas a la hora exacta', e.exactas, 'Sin permiso pueden atrasarse: toca para darlo'),
        ListTile(
          dense: true,
          leading: Icon(Icons.schedule_rounded, color: t.textoSuave),
          title: Text('${e.programados} ${e.programados == 1 ? 'aviso programado' : 'avisos programados'} en Android',
              style: const TextStyle(fontSize: 15)),
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Text('Probar en 10 segundos', style: TextStyle(fontSize: 13, color: t.textoSuave)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Wrap(spacing: 8, runSpacing: 4, children: [
          for (var i = 0; i < 3; i++)
            ActionChip(
              avatar: Icon(iconosAviso[i], size: 16),
              label: Text(Recordatorios.nombresAviso[i]),
              onPressed: () => _probar(i),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Text(
          'Si la prueba llega con la app abierta pero no con la app cerrada, en Ajustes › Aplicaciones › Synapse › Batería elige "Sin restricciones".',
          style: TextStyle(fontSize: 12, height: 1.4, color: t.textoSuave),
        ),
      ),
    ]);
  }
}
