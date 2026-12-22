import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ajustes.dart';
import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/papel.dart';
import 'actualizar.dart';
import 'avisos.dart';
import 'desbloqueo.dart';

/// Personalizar: cada cambio se ve en la vista previa y en toda la app al instante.
class PantallaPersonalizar extends StatelessWidget {
  const PantallaPersonalizar({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([ajustes, bloqueo]),
      builder: (context, _) {
        final t = Tinta.de(context);
        final acento = Theme.of(context).colorScheme.primary;
        void cambiar(void Function(Ajustes a) c) {
          HapticFeedback.selectionClick();
          ajustes.cambiar(c);
        }

        Widget etiqueta(String s) => Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Text(s, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textoSuave)),
            );

        Widget opcion(String texto, bool sel, VoidCallback onTap, {TextStyle? estilo, Widget? fondo, double? radio}) =>
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Semantics(
                  button: true,
                  selected: sel,
                  child: GestureDetector(
                    onTap: onTap,
                    child: AnimatedContainer(
                      duration: Movimiento.medio,
                      curve: Movimiento.curva,
                      height: 48,
                      decoration: BoxDecoration(
                        color: sel ? t.barra : t.superficie,
                        borderRadius: BorderRadius.circular(radio ?? 12),
                        border: Border.all(color: sel ? t.barra : t.borde, width: sel ? 2 : 1),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(alignment: Alignment.center, children: [
                        if (fondo != null) Positioned.fill(child: fondo),
                        AnimatedDefaultTextStyle(
                          duration: Movimiento.medio,
                          style: (estilo ?? const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))
                              .copyWith(color: sel ? t.textoBarra : t.texto),
                          child: Text(texto),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            );

        return Scaffold(
          appBar: AppBar(
            backgroundColor: t.fondo,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text('Tu Synapse', style: letraTitulo(ajustes, size: 24, color: t.texto)),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: [
              // Vista previa.
              AnimatedContainer(
                duration: Movimiento.medio,
                curve: Movimiento.curva,
                height: 150,
                decoration: BoxDecoration(
                  color: t.fondo,
                  borderRadius: BorderRadius.circular(ajustes.radio),
                  border: Border.all(color: t.borde),
                ),
                clipBehavior: Clip.antiAlias,
                child: FondoPapel(
                  tipo: ajustes.papel,
                  fondo: t.fondo,
                  puntos: t.puntos,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      AnimatedSwitcher(
                        duration: Movimiento.medio,
                        child: Text('Tu cuaderno',
                            key: ValueKey(ajustes.letra), style: letraTitulo(ajustes, size: 22, color: t.texto)),
                      ),
                      const SizedBox(height: 10),
                      AnimatedContainer(
                        duration: Movimiento.medio,
                        height: 38,
                        padding: const EdgeInsets.only(left: 12, right: 6),
                        decoration: BoxDecoration(color: t.barra, borderRadius: BorderRadius.circular(ajustes.radio * 0.7)),
                        child: Row(children: [
                          Expanded(
                            child: Text('Captura algo…',
                                style: TextStyle(fontSize: 13, color: t.textoBarra.withValues(alpha: 0.7))),
                          ),
                          AnimatedContainer(
                            duration: Movimiento.medio,
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(color: acento, borderRadius: BorderRadius.circular(ajustes.radio * 0.4)),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 10),
                      Row(children: [
                        for (final p in [paletas[0], PaletaEspacio('', acento, acento, Colors.white, acento)])
                          Expanded(
                            child: AnimatedContainer(
                              duration: Movimiento.medio,
                              height: 34,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(color: p.tinta, borderRadius: BorderRadius.circular(ajustes.radio * 0.6)),
                            ),
                          ),
                      ]),
                    ]),
                  ),
                ),
              ),
              etiqueta('Modo'),
              Row(children: [
                opcion('Sistema', ajustes.modo == 0, () => cambiar((a) => a.modo = 0)),
                opcion('Claro', ajustes.modo == 1, () => cambiar((a) => a.modo = 1)),
                opcion('Oscuro', ajustes.modo == 2, () => cambiar((a) => a.modo = 2)),
              ]),
              etiqueta('Color de acento'),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (var i = 0; i < acentos.length; i++)
                  Semantics(
                    button: true,
                    selected: ajustes.acento == i,
                    label: nombresAcentos[i],
                    child: GestureDetector(
                      onTap: () => cambiar((a) => a.acento = i),
                      child: AnimatedContainer(
                        duration: Movimiento.medio,
                        curve: Curves.easeOutBack,
                        width: ajustes.acento == i ? 52 : 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: acentos[i],
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: ajustes.acento == i ? t.texto : Colors.transparent, width: 3),
                        ),
                      ),
                    ),
                  ),
              ]),
              etiqueta('Papel'),
              Row(children: [
                for (final c in Cubierta.values)
                  opcion(
                    const {Cubierta.liso: 'Liso', Cubierta.puntos: 'Puntos', Cubierta.lineas: 'Líneas', Cubierta.cuadros: 'Cuadros'}[c]!,
                    ajustes.papel == c,
                    () => cambiar((a) => a.papel = c),
                    fondo: ajustes.papel == c
                        ? null
                        : CustomPaint(painter: PintorPatron(tipo: c, color: t.puntos, paso: 9)),
                  ),
              ]),
              etiqueta('Forma de las esquinas'),
              Row(children: [
                opcion('Redonda', ajustes.forma == 0, () => cambiar((a) => a.forma = 0), radio: 22),
                opcion('Suave', ajustes.forma == 1, () => cambiar((a) => a.forma = 1), radio: 12),
                opcion('Recta', ajustes.forma == 2, () => cambiar((a) => a.forma = 2), radio: 4),
              ]),
              etiqueta('Letra de los títulos'),
              Row(children: [
                for (var i = 0; i < 3; i++)
                  opcion(
                    const ['Grotesca', 'Clásica', 'Máquina'][i],
                    ajustes.letra == i,
                    () => cambiar((a) => a.letra = i),
                    estilo: letraTitulo(Ajustes()..letra = i, size: 15),
                  ),
              ]),
              etiqueta('Qué aparece en tu inicio'),
              Container(
                decoration: BoxDecoration(
                  color: t.superficie,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.borde),
                ),
                child: Column(children: [
                  SwitchListTile(
                    title: const Text('Barra de captura'),
                    value: ajustes.verCaptura,
                    onChanged: (v) => cambiar((a) => a.verCaptura = v),
                  ),
                  SwitchListTile(
                    title: const Text('Resumen de hoy'),
                    value: ajustes.verHoy,
                    onChanged: (v) => cambiar((a) => a.verHoy = v),
                  ),
                  SwitchListTile(
                    title: const Text('Espacios'),
                    value: ajustes.verEspacios,
                    onChanged: (v) => cambiar((a) => a.verEspacios = v),
                  ),
                  SwitchListTile(
                    title: const Text('Colecciones que se arman solas'),
                    value: ajustes.verColecciones,
                    onChanged: (v) => cambiar((a) => a.verColecciones = v),
                  ),
                  SwitchListTile(
                    title: const Text('Pestañas laterales'),
                    value: ajustes.verPestanas,
                    onChanged: (v) => cambiar((a) => a.verPestanas = v),
                  ),
                ]),
              ),
              etiqueta('Avisos y alarmas'),
              Material(
                color: t.superficie,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: t.borde)),
                clipBehavior: Clip.antiAlias,
                child: const PanelAvisos(),
              ),
              etiqueta('Seguridad'),
              Container(
                decoration: BoxDecoration(
                  color: t.superficie,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.borde),
                ),
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.pin_outlined),
                    title: Text(bloqueo.tienePin ? 'Cambiar PIN' : 'Crear PIN'),
                    subtitle: const Text('Respaldo para los espacios con candado'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      if (bloqueo.tienePin) {
                        final ok = await Navigator.of(context).push<bool>(
                            MaterialPageRoute(builder: (_) => const PantallaDesbloqueo()));
                        if (ok != true || !context.mounted) return;
                      }
                      final listo = await configurarPin(context);
                      if (listo && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PIN guardado')));
                      }
                    },
                  ),
                  SwitchListTile(
                    secondary: Icon(bloqueo.hayRostro ? Icons.face_retouching_natural_outlined : Icons.fingerprint_rounded),
                    title: const Text('Usar rostro o huella'),
                    subtitle: Text(bloqueo.hayBiometria
                        ? 'Disponible en este teléfono: ${[if (bloqueo.hayRostro) 'rostro', if (bloqueo.hayHuella) 'huella'].join(' y ')}'
                        : 'Configura tu rostro o huella en los Ajustes de Android para usarlos aquí'),
                    value: ajustes.usarBiometria && bloqueo.hayBiometria,
                    onChanged: bloqueo.hayBiometria ? (v) => cambiar((a) => a.usarBiometria = v) : null,
                  ),
                ]),
              ),
              etiqueta('Sinapsis, la IA de la app'),
              Container(
                decoration: BoxDecoration(
                  color: t.superficie,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.borde),
                ),
                child: SwitchListTile(
                  title: const Text('Ordenar las notas sola'),
                  subtitle: const Text(
                      'Si está segura del tema, guarda la nota en su espacio. Si no, te pregunta. Funciona sin internet.'),
                  value: ajustes.iaAutomatica,
                  onChanged: (v) => cambiar((a) => a.iaAutomatica = v),
                ),
              ),
              etiqueta('Actualizaciones'),
              Container(
                decoration: BoxDecoration(
                  color: t.superficie,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.borde),
                ),
                child: ListTile(
                  leading: const Icon(Icons.system_update_rounded),
                  title: Text('Synapse ${actualizador.versionActual}'),
                  subtitle: const Text('Toca para buscar una versión nueva'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    actualizador.buscar();
                    mostrarActualizacion(context);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
