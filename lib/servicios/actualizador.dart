import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Una versión publicada en GitHub Releases.
class VersionNueva {
  const VersionNueva({required this.nombre, required this.numero, required this.notas, required this.apk, required this.pagina, required this.bytes});
  final String nombre;
  final int numero;
  final String notas;
  final String apk;
  final String pagina;
  final int bytes;
}

/// Actualizador: busca versiones nuevas en GitHub Releases, descarga el APK
/// dentro de la app y abre el instalador de Android.
class Actualizador extends ChangeNotifier {
  static const repo = 'nikalbazu24/Synapse';

  String versionActual = '';
  int numeroActual = 0;
  VersionNueva? disponible;
  bool buscando = false;
  double? progreso;
  String? error;

  Future<void> cargar() async {
    try {
      final info = await PackageInfo.fromPlatform();
      versionActual = info.version;
      numeroActual = int.tryParse(info.buildNumber) ?? 0;
    } catch (_) {}
    _borrarDescargas();
  }

  /// Borra los instaladores ya usados: cada uno ocupa decenas de MB.
  Future<void> _borrarDescargas() async {
    try {
      await for (final f in (await getTemporaryDirectory()).list()) {
        final nombre = f.uri.pathSegments.last;
        if (f is File && nombre.startsWith('Synapse-') && nombre.endsWith('.apk')) await f.delete();
      }
    } catch (_) {}
  }

  /// Revisa una vez al día al abrir la app, sin molestar si no hay internet.
  Future<void> revisarDiario() async {
    final p = await SharedPreferences.getInstance();
    final ultima = DateTime.tryParse(p.getString('ultima_revision') ?? '');
    if (ultima != null && DateTime.now().difference(ultima).inHours < 20) return;
    await buscar();
    await p.setString('ultima_revision', DateTime.now().toIso8601String());
  }

  Future<VersionNueva?> buscar() async {
    buscando = true;
    error = null;
    notifyListeners();
    try {
      final r = await http
          .get(Uri.parse('https://api.github.com/repos/$repo/releases/latest'), headers: {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 12));
      if (r.statusCode != 200) throw 'GitHub respondió ${r.statusCode}';
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final tag = (j['tag_name'] as String? ?? '').replaceFirst('v', '');
      final numero = int.tryParse(tag.split('.').last) ?? 0;
      final archivos = (j['assets'] as List? ?? []).cast<Map>();
      final apk = archivos.where((a) => (a['name'] as String? ?? '').endsWith('.apk')).toList();
      disponible = (numero > numeroActual && apk.isNotEmpty)
          ? VersionNueva(
              nombre: tag,
              numero: numero,
              notas: j['body'] as String? ?? '',
              apk: apk.first['browser_download_url'] as String,
              pagina: j['html_url'] as String? ?? 'https://github.com/$repo/releases',
              bytes: apk.first['size'] as int? ?? 0,
            )
          : null;
    } catch (e) {
      error = 'No pude revisar si hay versiones nuevas ($e)';
    }
    buscando = false;
    notifyListeners();
    return disponible;
  }

  /// Descarga el APK mostrando el avance y abre el instalador.
  Future<void> instalar() async {
    final v = disponible;
    if (v == null || progreso != null) return;
    progreso = 0;
    error = null;
    notifyListeners();
    try {
      final dir = await getTemporaryDirectory();
      final archivo = File('${dir.path}/Synapse-${v.nombre}.apk');
      final cliente = http.Client();
      final resp = await cliente.send(http.Request('GET', Uri.parse(v.apk)));
      if (resp.statusCode != 200) throw 'GitHub respondió ${resp.statusCode}';
      final total = resp.contentLength ?? v.bytes;
      final salida = archivo.openWrite();
      var recibidos = 0;
      await for (final trozo in resp.stream) {
        salida.add(trozo);
        recibidos += trozo.length;
        if (total > 0) {
          final avance = recibidos / total;
          // Se avisa a la pantalla cada 1 %, no por cada trozo.
          if (avance - (progreso ?? 0) >= 0.01) {
            progreso = avance;
            notifyListeners();
          }
        }
      }
      await salida.close();
      cliente.close();
      if (total > 0 && recibidos != total) throw 'la descarga quedó incompleta';
      progreso = 1;
      notifyListeners();
      final r = await OpenFilex.open(archivo.path, type: 'application/vnd.android.package-archive');
      if (r.type != ResultType.done) {
        error = 'Android no abrió el instalador (${r.message}). Puedes descargarlo desde la página.';
      }
    } catch (e) {
      error = 'No se pudo descargar: $e';
    }
    progreso = null;
    notifyListeners();
  }

  Future<void> abrirPagina() async {
    final v = disponible;
    await launchUrl(Uri.parse(v?.pagina ?? 'https://github.com/$repo/releases'), mode: LaunchMode.externalApplication);
  }
}
