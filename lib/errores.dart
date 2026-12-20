import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Reporte de errores automático: cada error queda anotado en el teléfono y la
/// app ofrece enviarlo con un toque. El reporte llega como "issue" al
/// repositorio de GitHub de Synapse, y GitHub le avisa por correo a su dueño.
class Errores {
  static const repo = 'nikalbazu24/Synapse';
  static const version = '0.1.0';
  static final pendiente = ValueNotifier<String?>(null);

  static void instalar() {
    FlutterError.onError = (detalles) {
      FlutterError.presentError(detalles);
      _anotar(detalles.exceptionAsString(), detalles.stack);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      _anotar(error.toString(), stack);
      return true;
    };
  }

  static Future<void> _anotar(String error, StackTrace? stack) async {
    final pila = (stack?.toString() ?? '').split('\n').take(25).join('\n');
    final texto = 'Versión: $version\nSistema: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n'
        'Fecha: ${DateTime.now().toIso8601String()}\n\nError: $error\n\n$pila';
    pendiente.value = texto;
    try {
      final d = await getApplicationDocumentsDirectory();
      await File('${d.path}/synapse_errores.log')
          .writeAsString('$texto\n\n-----\n\n', mode: FileMode.append);
    } catch (_) {}
  }

  static Future<void> enviar(String texto) async {
    final titulo = Uri.encodeComponent('Error en Synapse $version');
    final cuerpo = Uri.encodeComponent('```\n${texto.length > 5000 ? texto.substring(0, 5000) : texto}\n```');
    final url = Uri.parse('https://github.com/$repo/issues/new?title=$titulo&body=$cuerpo&labels=error');
    await launchUrl(url, mode: LaunchMode.externalApplication);
    pendiente.value = null;
  }
}

/// Aviso que aparece abajo cuando hubo un error, con el botón para enviarlo.
class AvisoDeError extends StatelessWidget {
  const AvisoDeError({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      child,
      ValueListenableBuilder<String?>(
        valueListenable: Errores.pendiente,
        builder: (context, texto, _) => AnimatedPositioned(
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutBack,
          left: 16,
          right: 16,
          bottom: texto == null ? -140 : 104,
          child: Material(
            color: const Color(0xFF16161D),
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(children: [
                const Icon(Icons.bug_report_outlined, color: Colors.white),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('Algo falló. ¿Enviar el reporte?',
                      style: TextStyle(color: Colors.white, fontSize: 14)),
                ),
                TextButton(
                  onPressed: () => Errores.pendiente.value = null,
                  child: const Text('Ahora no', style: TextStyle(color: Color(0xFFC9C8D2))),
                ),
                FilledButton(
                  onPressed: texto == null ? null : () => Errores.enviar(texto),
                  child: const Text('Enviar'),
                ),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}
