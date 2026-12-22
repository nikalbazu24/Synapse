import 'dart:async';

import 'package:flutter/material.dart';

/// A veces Android no avisa que el teclado se cerró (por ejemplo, al salir de la
/// app mientras escribías) y su espacio queda reservado: la pantalla se ve cortada
/// por la mitad. Si no hay ningún campo de texto activo, ese espacio se ignora.
class SinTecladoFantasma extends StatefulWidget {
  const SinTecladoFantasma({super.key, required this.child});
  final Widget child;

  @override
  State<SinTecladoFantasma> createState() => _SinTecladoFantasmaState();
}

class _SinTecladoFantasmaState extends State<SinTecladoFantasma> {
  bool _escribiendo = false;
  Timer? _espera;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_revisar);
  }

  @override
  void dispose() {
    _espera?.cancel();
    FocusManager.instance.removeListener(_revisar);
    super.dispose();
  }

  void _revisar() {
    final c = FocusManager.instance.primaryFocus?.context;
    final ahora = c != null && c.mounted && c.findAncestorStateOfType<EditableTextState>() != null;
    _espera?.cancel();
    if (ahora) {
      if (!_escribiendo) setState(() => _escribiendo = true);
    } else if (_escribiendo) {
      // Se deja terminar la animación con que se cierra el teclado.
      _espera = Timer(const Duration(milliseconds: 600), () {
        if (mounted) setState(() => _escribiendo = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = MediaQuery.of(context);
    final fantasma = !_escribiendo && m.viewInsets.bottom > 0;
    // Siempre el mismo árbol: así la app no se reinicia al cambiar.
    return MediaQuery(
      data: fantasma ? m.copyWith(viewInsets: EdgeInsets.zero, padding: m.viewPadding) : m,
      child: widget.child,
    );
  }
}
