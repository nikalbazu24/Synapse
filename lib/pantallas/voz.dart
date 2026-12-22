import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/papel.dart';
import 'editor.dart';

/// Dictado: transcribe lo que dices mientras hablas. Al terminar abre el
/// editor con el texto, y Sinapsis se encarga de ordenarlo.
class PantallaVoz extends StatefulWidget {
  const PantallaVoz({super.key});

  @override
  State<PantallaVoz> createState() => _PantallaVozState();
}

class _PantallaVozState extends State<PantallaVoz> with TickerProviderStateMixin {
  final _voz = SpeechToText();
  final _barras = List<double>.filled(36, 0.08);
  late final AnimationController _pulso =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  bool _disponible = false;
  bool _escuchando = false;
  String _confirmado = '';
  String _parcial = '';
  String? _error;
  String _idioma = 'es_CL';
  Duration _tiempo = Duration.zero;
  Timer? _reloj;

  String get _texto => [_confirmado, _parcial].where((s) => s.isNotEmpty).join(' ').trim();

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _pulso.dispose();
    _voz.cancel();
    super.dispose();
  }

  Future<void> _iniciar() async {
    try {
      _disponible = await _voz.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && _escuchando && mounted) {
            // Android corta tras un silencio: seguimos escuchando hasta que la persona pare.
            _confirmar();
            _escuchar();
          }
        },
        onError: (e) {
          if (!mounted) return;
          if (e.errorMsg == 'error_no_match' || e.errorMsg == 'error_speech_timeout') return;
          setState(() => _error = 'No pude escuchar bien (${e.errorMsg}). Toca el micrófono para seguir.');
          _parar(guardar: false);
        },
      );
      if (!mounted) return;
      if (_disponible) {
        final idiomas = await _voz.locales();
        final ids = idiomas.map((l) => l.localeId).toList();
        _idioma = ids.firstWhere((i) => i.startsWith('es_CL') || i.startsWith('es-CL'),
            orElse: () => ids.firstWhere((i) => i.startsWith('es'), orElse: () => 'es_CL'));
        _escuchar();
      } else {
        setState(() => _error = 'El dictado no está disponible. Revisa el permiso de micrófono en Ajustes de Android.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo iniciar el dictado: $e');
    }
    if (mounted) setState(() {});
  }

  void _escuchar() {
    if (!_disponible || !mounted) return;
    _voz.listen(
      onResult: _alResultado,
      localeId: _idioma,
      listenFor: const Duration(minutes: 5),
      pauseFor: const Duration(seconds: 8),
      onSoundLevelChange: _alNivel,
      listenOptions: SpeechListenOptions(
        partialResults: true,
        listenMode: ListenMode.dictation,
        cancelOnError: false,
      ),
    );
    if (!_escuchando) {
      HapticFeedback.mediumImpact();
      _pulso.repeat(reverse: true);
      _reloj?.cancel();
      _reloj = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _tiempo += const Duration(seconds: 1));
      });
    }
    setState(() {
      _escuchando = true;
      _error = null;
    });
  }

  void _alResultado(SpeechRecognitionResult r) {
    if (!mounted) return;
    setState(() {
      if (r.finalResult) {
        _parcial = r.recognizedWords;
        _confirmar();
      } else {
        _parcial = r.recognizedWords;
      }
    });
  }

  void _confirmar() {
    if (_parcial.isNotEmpty) {
      _confirmado = [_confirmado, _parcial].where((s) => s.isNotEmpty).join(' ');
      _parcial = '';
    }
  }

  void _alNivel(double nivel) {
    if (!mounted) return;
    // Android entrega aprox. -2 a 10 dB.
    final v = ((nivel + 2) / 12).clamp(0.05, 1.0).toDouble();
    setState(() {
      _barras.removeAt(0);
      _barras.add(v);
    });
  }

  Future<void> _parar({bool guardar = true}) async {
    _reloj?.cancel();
    _pulso.stop();
    setState(() => _escuchando = false);
    await _voz.stop();
    _confirmar();
    if (!guardar || !mounted) return;
    final texto = _texto;
    if (texto.isEmpty) {
      setState(() => _error = 'No escuché nada todavía.');
      return;
    }
    HapticFeedback.mediumImpact();
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: Movimiento.largo,
      pageBuilder: (_, __, ___) => PantallaEditor(tipoNuevo: TipoNota.voz, textoInicial: _mayuscula(texto)),
      transitionsBuilder: (_, a, __, c) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Movimiento.curva),
        child: c,
      ),
    ));
  }

  String _mayuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String get _reloj2 {
    final m = _tiempo.inMinutes.toString().padLeft(2, '0');
    final s = (_tiempo.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    const coral = Color(0xFFE0613A);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.fondo,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Cancelar',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        centerTitle: true,
        title: const Text('Nota de voz', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ),
      body: FondoPapel(
        tipo: ajustes.papel,
        fondo: t.fondo,
        puntos: t.puntos,
        child: SafeArea(
          top: false,
          child: Column(children: [
            const SizedBox(height: 8),
            AnimatedSwitcher(
              duration: Movimiento.medio,
              child: Container(
                key: ValueKey(_escuchando),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: _escuchando ? const Color(0xFFFBDCD0) : t.superficie,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _escuchando ? '● Escuchando' : 'En pausa',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _escuchando ? const Color(0xFF7F2F14) : t.textoSuave,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(_reloj2, style: letraTitulo(ajustes, size: 56, color: t.texto)),
            const SizedBox(height: 16),
            SizedBox(
              height: 110,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _barras.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      curve: Curves.easeOut,
                      width: 4,
                      height: max(6, 104 * _barras[i]),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: _escuchando ? coral : t.borde,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: t.superficie,
                  borderRadius: BorderRadius.circular(ajustes.radio),
                  border: Border.all(color: t.borde),
                ),
                child: SingleChildScrollView(
                  reverse: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('TRANSCRIPCIÓN EN VIVO',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: t.textoSuave)),
                    const SizedBox(height: 10),
                    if (_error != null)
                      Text(_error!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 15)),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: _confirmado, style: TextStyle(color: t.texto)),
                        if (_parcial.isNotEmpty) TextSpan(text: ' $_parcial', style: TextStyle(color: t.textoSuave)),
                        if (_texto.isEmpty && _error == null)
                          TextSpan(text: 'Habla y aquí verás lo que dices…', style: TextStyle(color: t.textoSuave)),
                      ]),
                      style: const TextStyle(fontSize: 17, height: 1.6),
                    ),
                  ]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 20, 32, 28),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                _Redondo(
                  tamano: 56,
                  etiqueta: 'Descartar',
                  fondo: t.superficie,
                  borde: t.borde,
                  onTap: () => Navigator.of(context).pop(),
                  child: Icon(Icons.delete_outline_rounded, color: t.texto),
                ),
                AnimatedBuilder(
                  animation: _pulso,
                  builder: (_, child) => Container(
                    padding: EdgeInsets.all(6 + 6 * _pulso.value),
                    decoration: BoxDecoration(color: coral.withValues(alpha: 0.18), shape: BoxShape.circle),
                    child: child,
                  ),
                  child: _Redondo(
                    tamano: 76,
                    etiqueta: _escuchando ? 'Pausar' : 'Seguir grabando',
                    fondo: coral,
                    onTap: () {
                      if (_escuchando) {
                        _parar(guardar: false);
                      } else {
                        _escuchar();
                      }
                    },
                    child: AnimatedSwitcher(
                      duration: Movimiento.corto,
                      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                      child: Icon(
                        _escuchando ? Icons.pause_rounded : Icons.mic_rounded,
                        key: ValueKey(_escuchando),
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),
                ),
                _Redondo(
                  tamano: 56,
                  etiqueta: 'Terminar y guardar',
                  fondo: t.barra,
                  onTap: () => _parar(),
                  child: Icon(Icons.check_rounded, color: t.textoBarra),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Redondo extends StatelessWidget {
  const _Redondo({
    required this.tamano,
    required this.etiqueta,
    required this.fondo,
    required this.onTap,
    required this.child,
    this.borde,
  });

  final double tamano;
  final String etiqueta;
  final Color fondo;
  final Color? borde;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: etiqueta,
        child: Material(
          color: fondo,
          shape: CircleBorder(side: borde == null ? BorderSide.none : BorderSide(color: borde!)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: tamano, height: tamano, child: Center(child: child)),
          ),
        ),
      );
}
