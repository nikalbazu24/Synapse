import 'package:flutter/material.dart';

import '../main.dart';
import '../tema.dart';

/// Hoja con la versión nueva, sus novedades y el botón para instalar.
Future<void> mostrarActualizacion(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Tinta.de(context).superficie,
    sheetAnimationStyle: AnimationStyle(duration: Movimiento.largo, curve: Movimiento.curva),
    builder: (_) => const _HojaActualizar(),
  );
}

/// Quita el Markdown básico de las notas de la versión para leerlas en la app.
String _textoPlano(String md) => md
    .replaceAll(RegExp(r'^#+\s*', multiLine: true), '')
    .replaceAll('**', '')
    .replaceAll('`', '')
    .replaceAll(RegExp(r'^- ', multiLine: true), '• ')
    .trim();

class _HojaActualizar extends StatelessWidget {
  const _HojaActualizar();

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    return ListenableBuilder(
      listenable: actualizador,
      builder: (context, _) {
        final a = actualizador;
        final v = a.disponible;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(v == null ? 'Synapse está al día' : 'Synapse ${v.nombre}', style: letraTitulo(ajustes, size: 24, color: t.texto)),
              Text('Tienes la versión ${a.versionActual}', style: TextStyle(fontSize: 14, color: t.textoSuave)),
              const SizedBox(height: 12),
              if (v != null)
                Flexible(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: t.fondo, borderRadius: BorderRadius.circular(16)),
                    child: SingleChildScrollView(
                      child: Text(_textoPlano(v.notas), style: TextStyle(fontSize: 14, height: 1.5, color: t.texto)),
                    ),
                  ),
                ),
              if (a.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(a.error!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 13)),
                ),
              const SizedBox(height: 16),
              if (v != null) ...[
                AnimatedSwitcher(
                  duration: Movimiento.medio,
                  child: a.progreso != null
                      ? Column(key: const ValueKey('bajando'), children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(value: a.progreso, minHeight: 10),
                          ),
                          const SizedBox(height: 8),
                          Text('Descargando… ${((a.progreso ?? 0) * 100).round()} %', style: TextStyle(color: t.textoSuave)),
                        ])
                      : SizedBox(
                          key: const ValueKey('boton'),
                          width: double.infinity,
                          height: 52,
                          child: FilledButton.icon(
                            onPressed: a.instalar,
                            icon: const Icon(Icons.system_update_rounded),
                            label: Text('Descargar e instalar${v.bytes > 0 ? ' · ${(v.bytes / 1e6).round()} MB' : ''}'),
                            style: FilledButton.styleFrom(
                              backgroundColor: t.barra,
                              foregroundColor: t.textoBarra,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Android te pedirá confirmar la instalación. Tus notas se mantienen.',
                  style: TextStyle(fontSize: 12, color: t.textoSuave),
                ),
                Center(child: TextButton(onPressed: a.abrirPagina, child: const Text('Ver en GitHub'))),
              ] else
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: a.buscando ? null : a.buscar,
                    icon: a.buscando
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.refresh_rounded),
                    label: Text(a.buscando ? 'Buscando…' : 'Buscar de nuevo'),
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }
}

/// Aviso animado en el inicio cuando hay una versión nueva.
class AvisoActualizacion extends StatelessWidget {
  const AvisoActualizacion({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: actualizador,
      builder: (context, _) {
        final v = actualizador.disponible;
        final acento = Theme.of(context).colorScheme.primary;
        return AnimatedSize(
          duration: Movimiento.largo,
          curve: Movimiento.curva,
          child: v == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Material(
                    color: acento,
                    borderRadius: BorderRadius.circular(ajustes.radio * 0.8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(ajustes.radio * 0.8),
                      onTap: () => mostrarActualizacion(context),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                        child: Row(children: [
                          const Icon(Icons.auto_awesome_rounded, color: Colors.white),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('Synapse ${v.nombre} está lista. Toca para ver qué trae e instalarla.',
                                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: Colors.white),
                        ]),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}
