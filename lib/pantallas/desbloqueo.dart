import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/papel.dart';

/// La nota se puede mostrar en listas generales (no está en un espacio cerrado).
bool notaVisible(Nota n) => bloqueo.candado(almacen.espacio(n.espacioId), almacen.espacio) == null;

/// Si el espacio (o uno de arriba) tiene candado, pide rostro, huella o PIN.
Future<bool> asegurarAcceso(BuildContext context, Espacio? e) async {
  final c = bloqueo.candado(e, almacen.espacio);
  if (c == null) return true;
  final ok = await Navigator.of(context).push<bool>(
    PageRouteBuilder(
      transitionDuration: Movimiento.largo,
      reverseTransitionDuration: Movimiento.medio,
      pageBuilder: (_, __, ___) => PantallaDesbloqueo(espacio: c),
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Movimiento.curva),
        child: ScaleTransition(scale: Tween(begin: 1.04, end: 1.0).animate(CurvedAnimation(parent: a, curve: Movimiento.curva)), child: child),
      ),
    ),
  );
  return ok ?? false;
}

/// Crear o cambiar el PIN.
Future<bool> configurarPin(BuildContext context) async {
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const PantallaDesbloqueo(crear: true)));
  return ok ?? false;
}

class PantallaDesbloqueo extends StatefulWidget {
  const PantallaDesbloqueo({super.key, this.espacio, this.crear = false});
  final Espacio? espacio;
  final bool crear;

  @override
  State<PantallaDesbloqueo> createState() => _PantallaDesbloqueoState();
}

class _PantallaDesbloqueoState extends State<PantallaDesbloqueo> with SingleTickerProviderStateMixin {
  String _pin = '';
  String? _primero;
  bool _error = false;
  bool _abierto = false;
  bool _esperandoBio = false;
  late final AnimationController _sacudir =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  bool get _usarBio => !widget.crear && ajustes.usarBiometria && bloqueo.hayBiometria;

  @override
  void initState() {
    super.initState();
    if (!widget.crear && !bloqueo.tienePin && !bloqueo.hayBiometria) {
      // Sin PIN ni biometría no hay cómo proteger: se pide crear el PIN primero.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final ok = await configurarPin(context);
        if (!mounted) return;
        if (ok) {
          _exito();
        } else {
          Navigator.of(context).pop(false);
        }
      });
    } else if (_usarBio) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _biometria());
    }
  }

  @override
  void dispose() {
    _sacudir.dispose();
    super.dispose();
  }

  Future<void> _biometria() async {
    if (_esperandoBio || _abierto) return;
    setState(() => _esperandoBio = true);
    final ok = await bloqueo.conBiometria('Desbloquear ${widget.espacio?.nombre ?? 'Synapse'}');
    if (!mounted) return;
    setState(() => _esperandoBio = false);
    if (ok) _exito();
  }

  void _exito() {
    HapticFeedback.mediumImpact();
    final e = widget.espacio;
    if (e != null) bloqueo.abrir(e.id);
    setState(() => _abierto = true);
    Future.delayed(const Duration(milliseconds: 550), () {
      if (mounted) Navigator.of(context).pop(true);
    });
  }

  void _fallo() {
    HapticFeedback.heavyImpact();
    _sacudir.forward(from: 0);
    setState(() {
      _pin = '';
      _error = true;
    });
  }

  Future<void> _tecla(String d) async {
    if (_abierto || _pin.length >= 4) return;
    HapticFeedback.selectionClick();
    setState(() {
      _pin += d;
      _error = false;
    });
    if (_pin.length < 4) return;
    await Future.delayed(const Duration(milliseconds: 140));
    if (!mounted) return;
    if (widget.crear) {
      if (_primero == null) {
        setState(() {
          _primero = _pin;
          _pin = '';
        });
      } else if (_primero == _pin) {
        await bloqueo.crearPin(_pin);
        if (!mounted) return;
        setState(() => _abierto = true);
        HapticFeedback.mediumImpact();
        Future.delayed(const Duration(milliseconds: 550), () {
          if (mounted) Navigator.of(context).pop(true);
        });
      } else {
        _primero = null;
        _fallo();
      }
      return;
    }
    if (bloqueo.verificarPin(_pin)) {
      _exito();
    } else {
      _fallo();
    }
  }

  void _borrar() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  String get _mensaje {
    if (_abierto) return widget.crear ? 'PIN guardado' : 'Desbloqueado';
    if (widget.crear) {
      if (_error) return 'Los PIN no coinciden. Empieza de nuevo';
      return _primero == null ? 'Elige un PIN de 4 dígitos' : 'Escríbelo otra vez para confirmar';
    }
    if (_error) return 'PIN incorrecto, intenta de nuevo';
    if (_esperandoBio) return bloqueo.hayRostro ? 'Mirando tu rostro…' : 'Pon tu dedo en el sensor…';
    if (_usarBio) return 'Usa tu rostro, tu huella o tu PIN';
    return 'Escribe tu PIN';
  }

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final e = widget.espacio;
    final pal = paletaDe(e);
    final fondo = e == null ? t.fondo : pal.tinta;
    final tinta = e == null ? t.texto : pal.texto;
    final fuerte = e == null ? t.barra : pal.base;

    Widget tecla(String texto, {VoidCallback? onTap, Widget? icono, String? etiqueta}) => Semantics(
          button: true,
          label: etiqueta ?? texto,
          child: Material(
            color: onTap == null || icono != null ? Colors.transparent : Colors.white.withValues(alpha: 0.7),
            shape: CircleBorder(side: BorderSide(color: onTap == null || icono != null ? Colors.transparent : (e == null ? t.borde : pal.linea))),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 72,
                height: 72,
                child: Center(child: icono ?? Text(texto, style: letraTitulo(ajustes, size: 26, color: tinta))),
              ),
            ),
          ),
        );

    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: fondo,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: tinta,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Volver',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ),
        body: FondoPapel(
          tipo: e?.cubierta ?? Cubierta.liso,
          fondo: fondo,
          puntos: e == null ? t.puntos : pal.linea,
          child: SafeArea(
            top: false,
            child: Center(
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  AnimatedContainer(
                    duration: Movimiento.medio,
                    curve: Curves.easeOutBack,
                    width: _abierto ? 76 : 64,
                    height: _abierto ? 76 : 64,
                    decoration: BoxDecoration(color: fuerte, borderRadius: BorderRadius.circular(20)),
                    child: AnimatedSwitcher(
                      duration: Movimiento.medio,
                      transitionBuilder: (c, a) => RotationTransition(turns: Tween(begin: -0.1, end: 0.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                      child: Icon(
                        _abierto ? Icons.lock_open_rounded : (widget.crear ? Icons.pin_outlined : Icons.lock_outline_rounded),
                        key: ValueKey(_abierto),
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(widget.crear ? 'Tu PIN' : (e?.nombre ?? 'Synapse'), style: letraTitulo(ajustes, size: 32, color: tinta)),
                  const SizedBox(height: 6),
                  AnimatedSwitcher(
                    duration: Movimiento.corto,
                    child: Text(_mensaje, key: ValueKey(_mensaje), textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: tinta)),
                  ),
                  const SizedBox(height: 24),
                  AnimatedBuilder(
                    animation: _sacudir,
                    builder: (_, child) => Transform.translate(
                      offset: Offset(sin(_sacudir.value * pi * 6) * 10 * (1 - _sacudir.value), 0),
                      child: child,
                    ),
                    child: Semantics(
                      label: '${_pin.length} de 4 dígitos',
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        for (var i = 0; i < 4; i++)
                          AnimatedContainer(
                            duration: Movimiento.corto,
                            curve: Curves.easeOutBack,
                            width: i < _pin.length ? 18 : 16,
                            height: i < _pin.length ? 18 : 16,
                            margin: const EdgeInsets.symmetric(horizontal: 9),
                            decoration: BoxDecoration(
                              color: i < _pin.length ? fuerte : Colors.transparent,
                              shape: BoxShape.circle,
                              border: Border.all(color: fuerte, width: 2),
                            ),
                          ),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (_usarBio)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (bloqueo.hayHuella)
                          _BotonBio(icono: Icons.fingerprint_rounded, texto: 'Huella', color: fuerte, onTap: _biometria),
                        if (bloqueo.hayHuella && bloqueo.hayRostro) const SizedBox(width: 10),
                        if (bloqueo.hayRostro)
                          _BotonBio(icono: Icons.face_retouching_natural_outlined, texto: 'Rostro', color: fuerte, onTap: _biometria),
                      ]),
                    ),
                  if (bloqueo.tienePin || widget.crear)
                    SizedBox(
                      width: 280,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        runSpacing: 12,
                        children: [
                          for (final d in ['1', '2', '3', '4', '5', '6', '7', '8', '9']) tecla(d, onTap: () => _tecla(d)),
                          tecla(''),
                          tecla('0', onTap: () => _tecla('0')),
                          tecla('', onTap: _borrar, etiqueta: 'Borrar', icono: Icon(Icons.backspace_outlined, color: tinta)),
                        ],
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BotonBio extends StatelessWidget {
  const _BotonBio({required this.icono, required this.texto, required this.color, required this.onTap});
  final IconData icono;
  final String texto;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        onPressed: onTap,
        icon: Icon(icono),
        label: Text(texto),
        style: FilledButton.styleFrom(
          backgroundColor: color,
          minimumSize: const Size(130, 52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      );
}
