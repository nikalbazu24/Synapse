import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'modelos.dart';

/// Preferencias de apariencia. Se guardan en el teléfono.
class Ajustes extends ChangeNotifier {
  int acento = 0;
  Cubierta papel = Cubierta.puntos;

  /// 0 redonda, 1 suave, 2 recta.
  int forma = 0;

  /// 0 grotesca, 1 clásica, 2 máquina.
  int letra = 0;

  /// 0 sistema, 1 claro, 2 oscuro.
  int modo = 0;
  bool verCaptura = true;
  bool verHoy = true;
  bool verEspacios = true;
  bool verColecciones = true;
  bool verPestanas = true;

  /// La IA ordena las notas sola cuando está segura.
  bool iaAutomatica = true;

  /// Desbloquear espacios con rostro o huella además del PIN.
  bool usarBiometria = true;

  SharedPreferences? _p;

  double get radio => switch (forma) { 1 => 14.0, 2 => 4.0, _ => 22.0 };

  Future<void> cargar() async {
    _p = await SharedPreferences.getInstance();
    final p = _p!;
    acento = p.getInt('acento') ?? 0;
    papel = Cubierta.values[(p.getInt('papel') ?? 1).clamp(0, 3).toInt()];
    forma = p.getInt('forma') ?? 0;
    letra = p.getInt('letra') ?? 0;
    modo = p.getInt('modo') ?? 0;
    verCaptura = p.getBool('verCaptura') ?? true;
    verHoy = p.getBool('verHoy') ?? true;
    verEspacios = p.getBool('verEspacios') ?? true;
    verColecciones = p.getBool('verColecciones') ?? true;
    verPestanas = p.getBool('verPestanas') ?? true;
    iaAutomatica = p.getBool('iaAutomatica') ?? true;
    usarBiometria = p.getBool('usarBiometria') ?? true;
    notifyListeners();
  }

  void cambiar(void Function(Ajustes a) cambio) {
    cambio(this);
    notifyListeners();
    final p = _p;
    if (p == null) return;
    p.setInt('acento', acento);
    p.setInt('papel', papel.index);
    p.setInt('forma', forma);
    p.setInt('letra', letra);
    p.setInt('modo', modo);
    p.setBool('verCaptura', verCaptura);
    p.setBool('verHoy', verHoy);
    p.setBool('verEspacios', verEspacios);
    p.setBool('verColecciones', verColecciones);
    p.setBool('verPestanas', verPestanas);
    p.setBool('iaAutomatica', iaAutomatica);
    p.setBool('usarBiometria', usarBiometria);
  }
}
