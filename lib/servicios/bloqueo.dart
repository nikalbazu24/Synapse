import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../modelos.dart';

/// Bloqueo de espacios con rostro, huella o PIN.
///
/// El PIN nunca se guarda tal cual: se guarda su huella criptográfica (SHA-256
/// con sal). Los espacios desbloqueados se vuelven a cerrar al salir de la app.
class Bloqueo extends ChangeNotifier {
  final _auth = LocalAuthentication();
  SharedPreferences? _p;
  final Set<String> _abiertos = {};

  bool hayRostro = false;
  bool hayHuella = false;

  bool get hayBiometria => hayRostro || hayHuella;
  bool get tienePin => (_p?.getString('pin_hash') ?? '').isNotEmpty;

  Future<void> cargar() async {
    _p = await SharedPreferences.getInstance();
    await revisarBiometria();
  }

  Future<void> revisarBiometria() async {
    try {
      if (!await _auth.isDeviceSupported()) return;
      final tipos = await _auth.getAvailableBiometrics();
      hayRostro = tipos.contains(BiometricType.face);
      hayHuella = tipos.contains(BiometricType.fingerprint) ||
          (!hayRostro && (tipos.contains(BiometricType.strong) || tipos.contains(BiometricType.weak)));
      notifyListeners();
    } catch (e) {
      debugPrint('Biometría no disponible: $e');
    }
  }

  String _hash(String pin, String sal) => sha256.convert(utf8.encode('$sal:$pin')).toString();

  Future<void> crearPin(String pin) async {
    final r = Random.secure();
    final sal = base64Url.encode(List<int>.generate(16, (_) => r.nextInt(256)));
    await _p?.setString('pin_sal', sal);
    await _p?.setString('pin_hash', _hash(pin, sal));
    notifyListeners();
  }

  bool verificarPin(String pin) {
    final sal = _p?.getString('pin_sal') ?? '';
    final h = _p?.getString('pin_hash') ?? '';
    return h.isNotEmpty && _hash(pin, sal) == h;
  }

  /// Pide rostro o huella al sistema. Android decide qué sensor usar según lo
  /// que la persona tenga configurado.
  Future<bool> conBiometria(String motivo) async {
    try {
      return await _auth.authenticate(
        localizedReason: motivo,
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
    } catch (e) {
      debugPrint('Fallo biometría: $e');
      return false;
    }
  }

  bool estaAbierto(String espacioId) => _abiertos.contains(espacioId);

  void abrir(String espacioId) {
    _abiertos.add(espacioId);
    notifyListeners();
  }

  /// Se cierran todos al salir de la app.
  void cerrarTodo() {
    if (_abiertos.isEmpty) return;
    _abiertos.clear();
    notifyListeners();
  }

  /// El espacio con PIN que protege a este (él mismo o uno de arriba), si está cerrado.
  Espacio? candado(Espacio? e, Espacio? Function(String?) buscar) {
    var actual = e;
    var vueltas = 0;
    while (actual != null && vueltas++ < 20) {
      if (actual.conPin && !estaAbierto(actual.id)) return actual;
      actual = buscar(actual.padreId);
    }
    return null;
  }
}
