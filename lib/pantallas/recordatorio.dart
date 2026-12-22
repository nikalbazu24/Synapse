import 'package:flutter/material.dart';

import '../ia/fechas.dart';
import '../main.dart';
import '../tema.dart';
import 'sugerencia.dart' show SimboloSinapsis;

/// Lo que eligió la persona en la hoja de recordatorio.
class EleccionRecordatorio {
  const EleccionRecordatorio(this.fecha, this.repetir, [this.aviso = 0]);

  /// 0 notificación, 1 alerta, 2 alarma.
  final int aviso;

  /// null = quitar el recordatorio.
  final DateTime? fecha;
  final int repetir;
}

const nombresRepetir = ['Una vez', 'Cada día', 'Días hábiles', 'Cada semana'];

String describirFecha(DateTime f, {DateTime? ahora}) {
  final a = ahora ?? DateTime.now();
  final hoy = DateTime(a.year, a.month, a.day);
  final dia = DateTime(f.year, f.month, f.day);
  final hh = f.hour.toString().padLeft(2, '0');
  final mm = f.minute.toString().padLeft(2, '0');
  final diff = dia.difference(hoy).inDays;
  const dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
  final cuando = switch (diff) {
    0 => 'Hoy',
    1 => 'Mañana',
    > 1 && < 7 => '${dias[f.weekday - 1][0].toUpperCase()}${dias[f.weekday - 1].substring(1)}',
    _ => '${f.day}/${f.month}',
  };
  return '$cuando, $hh:$mm';
}

Future<EleccionRecordatorio?> elegirRecordatorio(
  BuildContext context, {
  required String textoNota,
  required String tituloNota,
  DateTime? actual,
  int repetir = 0,
  int aviso = 0,
}) {
  return showModalBottomSheet<EleccionRecordatorio>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Tinta.de(context).superficie,
    sheetAnimationStyle: AnimationStyle(duration: Movimiento.largo, curve: Movimiento.curva),
    builder: (_) => _HojaRecordatorio(texto: textoNota, titulo: tituloNota, actual: actual, repetir: repetir, aviso: aviso),
  );
}

class _HojaRecordatorio extends StatefulWidget {
  const _HojaRecordatorio({required this.texto, required this.titulo, this.actual, required this.repetir, required this.aviso});
  final int aviso;
  final String texto;
  final String titulo;
  final DateTime? actual;
  final int repetir;

  @override
  State<_HojaRecordatorio> createState() => _HojaRecordatorioState();
}

class _HojaRecordatorioState extends State<_HojaRecordatorio> {
  late int _repetir = widget.repetir;
  late int _aviso = widget.aviso;
  late DateTime? _elegida = widget.actual;
  late final FechaDetectada? _detectada = detectarFecha(widget.texto, DateTime.now());

  List<(String, DateTime)> get _rapidas {
    final a = DateTime.now();
    final enUnaHora = a.add(const Duration(hours: 1));
    var tarde = DateTime(a.year, a.month, a.day, 18);
    if (!tarde.isAfter(a)) tarde = tarde.add(const Duration(days: 1));
    final manana = DateTime(a.year, a.month, a.day + 1, 8, 30);
    return [
      ('En 1 hora', DateTime(enUnaHora.year, enUnaHora.month, enUnaHora.day, enUnaHora.hour, enUnaHora.minute)),
      (tarde.day == a.day ? 'Esta tarde' : 'Mañana en la tarde', tarde),
      ('Mañana temprano', manana),
    ];
  }

  Future<void> _elegirFecha() async {
    final base = _elegida ?? DateTime.now().add(const Duration(hours: 1));
    final dia = await showDatePicker(
      context: context,
      initialDate: base.isBefore(DateTime.now()) ? DateTime.now() : base,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (dia == null || !mounted) return;
    final hora = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(base),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (hora == null) return;
    setState(() => _elegida = DateTime(dia.year, dia.month, dia.day, hora.hour, hora.minute));
  }

  bool _igual(DateTime? a, DateTime b) => a != null && a.difference(b).inMinutes.abs() < 1;

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final acento = Theme.of(context).colorScheme.primary;
    Widget opcion(String texto, String hora, bool sel, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: sel ? t.barra : t.fondo,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: AnimatedContainer(
                duration: Movimiento.corto,
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Expanded(child: Text(texto, style: TextStyle(fontSize: 15, color: sel ? t.textoBarra : t.texto))),
                  Text(hora, style: letraTitulo(ajustes, size: 16, color: sel ? t.textoBarra : t.textoSuave)),
                ]),
              ),
            ),
          ),
        );

    final det = _detectada;
    final pasada = _elegida != null && _repetir == 0 && !_elegida!.isAfter(DateTime.now());
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Recordarme', style: letraTitulo(ajustes, size: 24, color: t.texto)),
          if (widget.titulo.trim().isNotEmpty)
            Text(widget.titulo, style: TextStyle(fontSize: 14, color: t.textoSuave)),
          const SizedBox(height: 14),
          if (det != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: _igual(_elegida, det.fecha) ? acento : acento.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => _elegida = det.fecha),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      const SimboloSinapsis(tamano: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Sinapsis leyó "${det.frase}" en la nota. ¿Recordarte ${describirFecha(det.fecha).toLowerCase()}?',
                          style: TextStyle(fontSize: 13, height: 1.35, color: _igual(_elegida, det.fecha) ? Colors.white : t.texto),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          for (final r in _rapidas)
            opcion(r.$1, describirFecha(r.$2).split(', ').last, _igual(_elegida, r.$2), () => setState(() => _elegida = r.$2)),
          opcion(
            'Elegir fecha y hora',
            _elegida != null && !_rapidas.any((r) => _igual(_elegida, r.$2)) && !(det != null && _igual(_elegida, det.fecha))
                ? describirFecha(_elegida!)
                : '›',
            _elegida != null && !_rapidas.any((r) => _igual(_elegida, r.$2)) && !(det != null && _igual(_elegida, det.fecha)),
            _elegirFecha,
          ),
          const SizedBox(height: 8),
          Text('Tipo de aviso', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textoSuave)),
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i < 2 ? 8 : 0),
                  child: _TipoAviso(indice: i, elegido: _aviso == i, onTap: () => setState(() => _aviso = i)),
                ),
              ),
          ]),
          const SizedBox(height: 14),
          Text('Repetir', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textoSuave)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < nombresRepetir.length; i++)
              ChoiceChip(label: Text(nombresRepetir[i]), selected: _repetir == i, onSelected: (_) => setState(() => _repetir = i)),
          ]),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _elegida == null || pasada ? null : () => Navigator.of(context).pop(EleccionRecordatorio(_elegida, _repetir, _aviso)),
              style: FilledButton.styleFrom(
                backgroundColor: t.barra,
                foregroundColor: t.textoBarra,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              child: Text(_elegida == null ? 'Elige cuándo' : pasada ? 'Esa hora ya pasó: elige otra' : 'Recordarme · ${describirFecha(_elegida!)}', style: const TextStyle(fontSize: 16)),
            ),
          ),
          if (widget.actual != null)
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(const EleccionRecordatorio(null, 0)),
                child: Text('Quitar recordatorio', style: TextStyle(color: t.textoSuave)),
              ),
            ),
        ]),
      ),
    );
  }
}

const iconosAviso = [Icons.notifications_none_rounded, Icons.priority_high_rounded, Icons.alarm_rounded];
const explicacionAviso = ['Aviso normal', 'Con sonido y vibración fuertes', 'Suena hasta que la apagas'];

class _TipoAviso extends StatelessWidget {
  const _TipoAviso({required this.indice, required this.elegido, required this.onTap});
  final int indice;
  final bool elegido;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    return Semantics(
      button: true,
      selected: elegido,
      label: '${['Notificación', 'Alerta', 'Alarma'][indice]}: ${explicacionAviso[indice]}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Movimiento.corto,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: elegido ? t.barra : t.fondo,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(children: [
            Icon(iconosAviso[indice], color: elegido ? t.textoBarra : t.texto),
            const SizedBox(height: 4),
            Text(['Notificación', 'Alerta', 'Alarma'][indice],
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: elegido ? t.textoBarra : t.texto)),
            Text(explicacionAviso[indice],
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: elegido ? t.textoBarra.withValues(alpha: 0.8) : t.textoSuave)),
          ]),
        ),
      ),
    );
  }
}
