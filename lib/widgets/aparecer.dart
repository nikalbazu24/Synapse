import 'package:flutter/material.dart';

/// Hace que algo entre suave: aparece y sube un poco, con un retraso para
/// que los elementos de una lista entren uno tras otro.
class Aparecer extends StatefulWidget {
  const Aparecer({super.key, required this.child, this.orden = 0, this.desde = 18});

  final Widget child;
  final int orden;
  final double desde;

  @override
  State<Aparecer> createState() => _AparecerState();
}

class _AparecerState extends State<Aparecer> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    final retraso = Duration(milliseconds: 45 * widget.orden.clamp(0, 10).toInt());
    Future.delayed(retraso, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(offset: Offset(0, widget.desde * (1 - _a.value)), child: child),
      ),
      child: widget.child,
    );
  }
}
