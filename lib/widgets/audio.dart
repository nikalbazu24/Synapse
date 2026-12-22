import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../main.dart';
import '../tema.dart';

String formatoTiempo(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Resultado de una grabación.
class Grabacion {
  const Grabacion(this.archivo, this.duracion);
  final String archivo;
  final Duration duracion;
}

/// Hoja para grabar audio y guardarlo dentro de la nota.
Future<Grabacion?> grabarAudio(BuildContext context) {
  return showModalBottomSheet<Grabacion>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    showDragHandle: true,
    backgroundColor: Tinta.de(context).superficie,
    sheetAnimationStyle: AnimationStyle(duration: Movimiento.largo, curve: Movimiento.curva),
    builder: (_) => const _HojaGrabar(),
  );
}

class _HojaGrabar extends StatefulWidget {
  const _HojaGrabar();

  @override
  State<_HojaGrabar> createState() => _HojaGrabarState();
}

class _HojaGrabarState extends State<_HojaGrabar> {
  final _grabadora = AudioRecorder();
  final _barras = List<double>.filled(32, 0.06);
  StreamSubscription<Amplitude>? _amp;
  Timer? _reloj;
  Duration _tiempo = Duration.zero;
  String? _nombre;
  String? _error;
  bool _grabando = false;
  bool _cerrada = false;

  @override
  void initState() {
    super.initState();
    _empezar();
  }

  Future<void> _empezar() async {
    try {
      if (!await _grabadora.hasPermission()) {
        setState(() => _error = 'Synapse necesita permiso de micrófono. Puedes darlo en Ajustes de Android.');
        return;
      }
      final carpeta = await almacen.carpetaAudio();
      _nombre = '${almacen.nuevoId()}.m4a';
      await _grabadora.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 96000), path: '$carpeta/$_nombre');
      HapticFeedback.mediumImpact();
      _amp = _grabadora.onAmplitudeChanged(const Duration(milliseconds: 90)).listen((a) {
        // dBFS: -60 (silencio) a 0 (muy fuerte).
        final v = ((a.current + 50) / 50).clamp(0.05, 1.0).toDouble();
        if (mounted) {
          setState(() {
            _barras.removeAt(0);
            _barras.add(v);
          });
        }
      });
      _reloj = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _tiempo += const Duration(seconds: 1));
      });
      setState(() => _grabando = true);
    } catch (e) {
      setState(() => _error = 'No se pudo grabar: $e');
    }
  }

  Future<void> _terminar({required bool guardar}) async {
    if (_cerrada) return;
    _cerrada = true;
    _reloj?.cancel();
    await _amp?.cancel();
    String? ruta;
    try {
      ruta = await _grabadora.stop();
    } catch (_) {}
    await _grabadora.dispose();
    if (!mounted) return;
    if (!guardar || _nombre == null || ruta == null) {
      if (ruta != null) {
        try {
          await File(ruta).delete();
        } catch (_) {}
      }
      Navigator.of(context).pop();
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(Grabacion(_nombre!, _tiempo));
  }

  Future<void> _soltar() async {
    try {
      final ruta = await _grabadora.stop();
      if (ruta != null) await File(ruta).delete();
    } catch (_) {}
    await _grabadora.dispose();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _amp?.cancel();
    // Cerrada con el botón atrás de Android: se suelta el micrófono igual.
    if (!_cerrada) {
      _cerrada = true;
      _soltar();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    const coral = Color(0xFFE0613A);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_grabando ? 'Grabando audio' : 'Audio', style: TextStyle(fontSize: 14, color: t.textoSuave)),
          Text(formatoTiempo(_tiempo), style: letraTitulo(ajustes, size: 48, color: t.texto)),
          const SizedBox(height: 12),
          SizedBox(
            height: 64,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final b in _barras)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 90),
                  width: 4,
                  height: 6 + 58 * b,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(color: _grabando ? coral : t.borde, borderRadius: BorderRadius.circular(2)),
                ),
            ]),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB3261E))),
            ),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _terminar(guardar: false),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                child: const Text('Descartar'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _grabando ? () => _terminar(guardar: true) : null,
                style: FilledButton.styleFrom(backgroundColor: coral, minimumSize: const Size.fromHeight(52)),
                child: const Text('Guardar en la nota'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Reproductor de un audio guardado en la nota.
class ReproductorAudio extends StatefulWidget {
  const ReproductorAudio({super.key, required this.archivo, required this.duracion, this.onBorrar});
  final String archivo;
  final Duration duracion;
  final VoidCallback? onBorrar;

  @override
  State<ReproductorAudio> createState() => _ReproductorAudioState();
}

class _ReproductorAudioState extends State<ReproductorAudio> {
  final _player = AudioPlayer();
  Duration _pos = Duration.zero;
  late Duration _total = widget.duracion;
  bool _sonando = false;
  final _subs = <StreamSubscription<dynamic>>[];

  @override
  void initState() {
    super.initState();
    _subs
      ..add(_player.onPositionChanged.listen((p) => setState(() => _pos = p)))
      ..add(_player.onDurationChanged.listen((d) {
        if (d > Duration.zero) setState(() => _total = d);
      }))
      ..add(_player.onPlayerComplete.listen((_) => setState(() {
            _sonando = false;
            _pos = Duration.zero;
          })));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _alternar() async {
    try {
      if (_sonando) {
        await _player.pause();
        if (mounted) setState(() => _sonando = false);
      } else {
        final carpeta = await almacen.carpetaAudio();
        if (_pos > Duration.zero) {
          await _player.resume();
        } else {
          await _player.play(DeviceFileSource('$carpeta/${widget.archivo}'));
        }
        if (mounted) setState(() => _sonando = true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo reproducir: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    const coral = Color(0xFFE0613A);
    final avance = _total.inMilliseconds == 0 ? 0.0 : (_pos.inMilliseconds / _total.inMilliseconds).clamp(0.0, 1.0).toDouble();
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
      decoration: BoxDecoration(
        color: t.superficie,
        borderRadius: BorderRadius.circular(ajustes.radio * 0.8),
        border: Border.all(color: t.borde),
      ),
      child: Row(children: [
        Material(
          color: coral,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: _alternar,
            child: SizedBox(
              width: 44,
              height: 44,
              child: AnimatedSwitcher(
                duration: Movimiento.corto,
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: Icon(
                  _sonando ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  key: ValueKey(_sonando),
                  color: Colors.white,
                  semanticLabel: _sonando ? 'Pausar audio' : 'Escuchar audio',
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: avance,
                minHeight: 6,
                color: coral,
                backgroundColor: t.borde,
              ),
            ),
            const SizedBox(height: 6),
            Text('${formatoTiempo(_pos)} / ${formatoTiempo(_total)} · audio guardado',
                style: TextStyle(fontSize: 12, color: t.textoSuave)),
          ]),
        ),
        if (widget.onBorrar != null)
          IconButton(
            tooltip: 'Quitar audio',
            onPressed: widget.onBorrar,
            icon: Icon(Icons.close_rounded, color: t.textoSuave, size: 20),
          ),
      ]),
    );
  }
}
