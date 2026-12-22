import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../modelos.dart';
import '../servicios/recordatorios.dart';
import '../tema.dart';
import 'desbloqueo.dart';
import 'editor.dart';

/// La app solo se muestra sobre la pantalla bloqueada mientras suena una alarma.
/// Al responderla vuelve a quedar detrás del bloqueo del teléfono.
Future<void> ocultarSobreBloqueo() async {
  try {
    await const MethodChannel('synapse/pantalla').invokeMethod<void>('ocultarSobreBloqueo');
  } catch (_) {
    // En computadores y en las pruebas no existe.
  }
}

/// Detiene el aviso que está sonando. Si se repite, deja programado el próximo;
/// si era de una sola vez, queda como hecho.
Future<void> apagarAviso(Nota n) async {
  await Recordatorios.cancelar(n);
  if (n.repetir == 0) {
    n.hecho = true;
  }
  almacen.guardarNota(n);
}

/// Posterga el aviso 10 minutos.
Future<void> posponerAviso(Nota n) async {
  await Recordatorios.cancelar(n);
  if (n.repetir != 0) almacen.guardarNota(n);
  final (espacio, privada) = almacen.datosAviso(n);
  await Recordatorios.posponer(n, espacio: espacio, privada: privada);
}

/// Pantalla completa de una alarma sonando.
class PantallaAlarma extends StatefulWidget {
  const PantallaAlarma({super.key, required this.nota});
  final Nota nota;

  @override
  State<PantallaAlarma> createState() => _PantallaAlarmaState();
}

class _PantallaAlarmaState extends State<PantallaAlarma> with SingleTickerProviderStateMixin {
  late final AnimationController _latido =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);

  @override
  void dispose() {
    _latido.dispose();
    super.dispose();
  }

  Future<void> _apagar() async {
    HapticFeedback.heavyImpact();
    await apagarAviso(widget.nota);
    await ocultarSobreBloqueo();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _posponer() async {
    HapticFeedback.mediumImpact();
    await posponerAviso(widget.nota);
    await ocultarSobreBloqueo();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Te aviso de nuevo en 10 minutos')));
    Navigator.of(context).pop();
  }

  Future<void> _abrirNota() async {
    await Recordatorios.cancelar(widget.nota);
    if (widget.nota.repetir != 0) almacen.guardarNota(widget.nota);
    await ocultarSobreBloqueo();
    if (!mounted) return;
    if (!await asegurarAcceso(context, almacen.espacio(widget.nota.espacioId))) return;
    if (mounted) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => PantallaEditor(nota: widget.nota)));
    }
  }

  @override
  Widget build(BuildContext context) {
    const coral = Color(0xFFE0613A);
    final n = widget.nota;
    final f = n.recordatorio ?? DateTime.now();
    final hora = '${f.hour.toString().padLeft(2, '0')}:${f.minute.toString().padLeft(2, '0')}';
    final e = almacen.espacio(n.espacioId);
    final reducir = MediaQuery.of(context).disableAnimations;
    if (reducir) _latido.stop();
    return Scaffold(
      backgroundColor: const Color(0xFF16161D),
      body: AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent), child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 48, 28, 28),
          child: Column(children: [
            Text('${Recordatorios.nombresAviso[n.aviso.clamp(0, 2).toInt()]} de Synapse',
                style: const TextStyle(color: Color(0xFFC9C8D2), fontSize: 14)),
            const SizedBox(height: 8),
            Text(hora, style: letraTitulo(ajustes, size: 84, color: Colors.white)),
            const Spacer(),
            AnimatedBuilder(
              animation: _latido,
              builder: (_, child) => Stack(alignment: Alignment.center, children: [
                Container(
                  width: 180 + 40 * _latido.value,
                  height: 180 + 40 * _latido.value,
                  decoration: BoxDecoration(color: coral.withValues(alpha: 0.25 - 0.15 * _latido.value), shape: BoxShape.circle),
                ),
                child!,
              ]),
              child: Container(
                width: 120,
                height: 120,
                decoration: const BoxDecoration(color: coral, shape: BoxShape.circle),
                child: const Icon(Icons.alarm_rounded, color: Colors.white, size: 56),
              ),
            ),
            const Spacer(),
            Text(notaVisible(n) ? n.tituloVisible : 'Recordatorio privado',
                textAlign: TextAlign.center, style: letraTitulo(ajustes, size: 26, color: Colors.white)),
            if (e != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(e.nombre, style: const TextStyle(color: Color(0xFFC9C8D2), fontSize: 14)),
              ),
            const Spacer(),
            Row(children: [
              Expanded(
                child: FilledButton(
                  onPressed: _posponer,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2C2C36),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size.fromHeight(60),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: const FittedBox(child: Text('Posponer 10 min', style: TextStyle(fontSize: 16))),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _apagar,
                  style: FilledButton.styleFrom(
                    backgroundColor: coral,
                    minimumSize: const Size.fromHeight(60),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: const Text('Apagar', style: TextStyle(fontSize: 16)),
                ),
              ),
            ]),
            TextButton(
              onPressed: _abrirNota,
              child: const Text('Abrir la nota', style: TextStyle(color: Color(0xFFC9C8D2))),
            ),
          ]),
        ),
      )),
    );
  }
}
