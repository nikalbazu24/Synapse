import 'dart:math';

import 'package:flutter/material.dart';

import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/aparecer.dart';
import '../widgets/papel.dart';
import '../widgets/pestanas.dart';
import '../widgets/tarjeta_espacio.dart';
import '../widgets/tarjeta_nota.dart';
import 'desbloqueo.dart';
import 'editor.dart';
import 'espacios.dart';
import 'foto.dart';
import 'lista_notas.dart';
import 'nuevo_espacio.dart';
import 'personalizar.dart';
import 'recordatorios.dart';
import 'voz.dart';

class PantallaInicio extends StatefulWidget {
  const PantallaInicio({super.key});

  @override
  State<PantallaInicio> createState() => _PantallaInicioState();
}

const double _anchoPestanas = 26;

class _PantallaInicioState extends State<PantallaInicio> {
  final _scroll = ScrollController();
  bool _menuAbierto = false;

  /// Lo último de ancho completo (la barra de captura, o el saludo si está oculta).
  final _ancho = GlobalKey();
  final _pila = GlobalKey();

  /// Dónde termina, medido en la pantalla: así sirve con cualquier tamaño de letra.
  double _bajoCaptura = 176;

  void _medir() {
    if (!mounted) return;
    final barra = _ancho.currentContext?.findRenderObject() as RenderBox?;
    final pila = _pila.currentContext?.findRenderObject() as RenderBox?;
    if (barra == null || pila == null || !barra.hasSize || !barra.attached) return;
    final fin = barra.localToGlobal(Offset(0, barra.size.height), ancestor: pila).dy + _scroll.offset + 18;
    if ((fin - _bajoCaptura).abs() > 0.5) setState(() => _bajoCaptura = fin);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Recordatorios pendientes para hoy (y atrasados).
  int get _recordatoriosHoy {
    final a = DateTime.now();
    final manana = DateTime(a.year, a.month, a.day + 1);
    return almacen.notas.where((n) => n.recordatorio != null && !n.hecho && n.recordatorio!.isBefore(manana)).length;
  }

  String get _saludo {
    final h = DateTime.now().hour;
    if (h < 6) return 'Buenas noches';
    if (h < 13) return 'Buenos días';
    if (h < 20) return 'Buenas tardes';
    return 'Buenas noches';
  }

  void _ir(Widget pantalla) {
    setState(() => _menuAbierto = false);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => pantalla));
  }

  Future<void> _abrirEspacio(Espacio e) async {
    setState(() => _menuAbierto = false);
    if (!await asegurarAcceso(context, e)) return;
    if (mounted) _ir(PantallaListaNotas.deEspacio(e));
  }

  void _nuevoEspacio() => mostrarNuevoEspacio(context);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([almacen, ajustes, bloqueo]),
      builder: (context, _) {
        final t = Tinta.de(context);
        final raices = almacen.raices;
        WidgetsBinding.instance.addPostFrameCallback((_) => _medir());
        var orden = 0;
        // El saludo y la barra de captura usan todo el ancho; lo de abajo deja
        // sitio a las pestañas laterales cuando están activadas.
        Widget junto(Widget w) => ajustes.verPestanas
            ? Padding(padding: const EdgeInsets.only(right: _anchoPestanas), child: w)
            : w;
        final bloques = <Widget>[
          KeyedSubtree(key: ajustes.verCaptura ? null : _ancho, child: Aparecer(orden: orden++, child: _encabezado(t))),
          if (ajustes.verCaptura) KeyedSubtree(key: _ancho, child: Aparecer(orden: orden++, child: _barraCaptura(t))),
          if (ajustes.verHoy) Aparecer(orden: orden++, child: junto(_hoy(t))),
          if (ajustes.verEspacios) Aparecer(orden: orden++, child: junto(_espacios(t, raices))),
          if (ajustes.verColecciones) Aparecer(orden: orden++, child: junto(_colecciones(t))),
          Aparecer(orden: orden++, child: junto(_recientes(t))),
        ];

        return Scaffold(
          // Aquí no se escribe: el teclado de otra pantalla no debe encoger el inicio.
          resizeToAvoidBottomInset: false,
          body: FondoPapel(
            tipo: ajustes.papel,
            fondo: t.fondo,
            puntos: t.puntos,
            scroll: _scroll,
            child: SafeArea(
              bottom: false,
              child: Stack(key: _pila, children: [
                ListView.separated(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
                  itemCount: bloques.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 18),
                  itemBuilder: (_, i) => bloques[i],
                ),
                if (ajustes.verPestanas)
                  // Empiezan justo debajo de la barra de captura y suben con ella al
                  // deslizar, hasta quedar fijas arriba. Nunca la tapan.
                  AnimatedBuilder(
                    animation: _scroll,
                    builder: (_, pestanas) => Positioned(
                      right: 0,
                      top: max(16, _bajoCaptura - (_scroll.hasClients ? _scroll.offset : 0)),
                      child: pestanas!,
                    ),
                    child: PestanasEspacios(
                      espacios: raices,
                      onElegir: _abrirEspacio,
                      onNuevo: _nuevoEspacio,
                    ),
                  ),
                // Velo cuando el menú de "nueva nota" está abierto.
                IgnorePointer(
                  ignoring: !_menuAbierto,
                  child: AnimatedOpacity(
                    opacity: _menuAbierto ? 1 : 0,
                    duration: Movimiento.medio,
                    child: GestureDetector(
                      onTap: () => setState(() => _menuAbierto = false),
                      child: Container(color: Colors.black.withValues(alpha: 0.35)),
                    ),
                  ),
                ),
                _menuNueva(t),
                Positioned(left: 20, right: 20, bottom: 20, child: SafeArea(top: false, child: _dock(t))),
              ]),
            ),
          ),
        );
      },
    );
  }

  Widget _encabezado(Tinta t) => Row(
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_saludo, style: TextStyle(fontSize: 13, color: t.textoSuave)),
              Text('Tu cuaderno', style: letraTitulo(ajustes, size: 30, color: t.texto)),
            ]),
          ),
          IconButton(
            tooltip: 'Buscar',
            onPressed: () => _ir(const PantallaBuscar()),
            icon: Icon(Icons.search_rounded, color: t.texto),
          ),
          // Todos los avisos juntos: recordatorios de hoy y versiones nuevas.
          ListenableBuilder(
            listenable: actualizador,
            builder: (_, __) {
              final n = _recordatoriosHoy + (actualizador.disponible != null ? 1 : 0);
              return IconButton(
                tooltip: n == 0 ? 'Avisos' : 'Avisos: $n',
                onPressed: () => _ir(const PantallaRecordatorios()),
                icon: Badge(
                  isLabelVisible: n > 0,
                  label: Text('$n'),
                  backgroundColor: const Color(0xFFE0613A),
                  textColor: Colors.white,
                  child: Icon(n > 0 ? Icons.notifications_active_outlined : Icons.notifications_none_rounded, color: t.texto),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Editar inicio',
            onPressed: () => _ir(const PantallaPersonalizar()),
            icon: Icon(Icons.edit_outlined, color: t.texto),
          ),
        ],
      );

  Widget _barraCaptura(Tinta t) => Material(
        color: t.barra,
        borderRadius: BorderRadius.circular(ajustes.radio * 0.9),
        child: InkWell(
          borderRadius: BorderRadius.circular(ajustes.radio * 0.9),
          onTap: () => _ir(PantallaEditor(tipoNuevo: TipoNota.texto)),
          child: SizedBox(
            height: 56,
            child: Row(children: [
              const SizedBox(width: 16),
              Expanded(
                child: Text('Captura algo…',
                    style: TextStyle(fontSize: 15, color: t.textoBarra.withValues(alpha: 0.7))),
              ),
              _BotonCuadrado(
                icono: Icons.document_scanner_outlined,
                etiqueta: 'Foto: Sinapsis la lee',
                fondo: t.textoBarra.withValues(alpha: 0.12),
                color: t.textoBarra,
                onTap: () => _ir(const PantallaFoto()),
              ),
              const SizedBox(width: 8),
              _BotonCuadrado(
                icono: Icons.mic_none_rounded,
                etiqueta: 'Dictar nota',
                fondo: t.textoBarra.withValues(alpha: 0.12),
                color: t.textoBarra,
                onTap: () => _ir(const PantallaVoz()),
              ),
              const SizedBox(width: 8),
              _BotonCuadrado(
                icono: Icons.checklist_rounded,
                etiqueta: 'Lista rápida',
                fondo: Theme.of(context).colorScheme.primary,
                color: Colors.white,
                onTap: () => _ir(PantallaEditor(tipoNuevo: TipoNota.lista)),
              ),
              const SizedBox(width: 8),
            ]),
          ),
        ),
      );

  Widget _hoy(Tinta t) {
    final pendientes = almacen.notas
        .where((n) => n.tipo == TipoNota.lista)
        .fold<int>(0, (s, n) => s + n.items.where((i) => !i.hecho).length);
    final sinOrdenar = almacen.sinOrdenar.length;
    Widget dato(int n, String texto, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: Movimiento.medio,
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                color: t.superficie,
                borderRadius: BorderRadius.circular(ajustes.radio * 0.65),
                border: Border.all(color: t.borde),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: n.toDouble()),
                  duration: Movimiento.largo,
                  curve: Movimiento.curva,
                  builder: (_, v, __) => Text('${v.round()}', style: letraTitulo(ajustes, size: 20, color: t.texto)),
                ),
                Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: t.textoSuave)),
              ]),
            ),
          ),
        );
    return Row(children: [
      dato(_recordatoriosHoy, 'avisos hoy', () => _ir(const PantallaRecordatorios())),
      const SizedBox(width: 8),
      dato(pendientes, 'por hacer', () => _ir(PantallaListaNotas.listas())),
      const SizedBox(width: 8),
      dato(sinOrdenar, 'sin ordenar', () => _ir(PantallaListaNotas.sinOrdenar())),
    ]);
  }

  Widget _titulo(Tinta t, String texto, {String? accion, VoidCallback? onAccion}) => Row(
        children: [
          Expanded(child: Text(texto, style: letraTitulo(ajustes, size: 19, color: t.texto))),
          if (accion != null)
            TextButton(
              onPressed: onAccion,
              style: TextButton.styleFrom(foregroundColor: t.texto, minimumSize: const Size(44, 36)),
              child: Text(accion, style: const TextStyle(fontWeight: FontWeight.w500)),
            ),
        ],
      );

  Widget _espacios(Tinta t, List<Espacio> raices) {
    final grandes = raices.take(2).toList();
    final chicos = raices.skip(2).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _titulo(t, 'Espacios', accion: 'Organizar', onAccion: () => _ir(const PantallaEspacios())),
      const SizedBox(height: 6),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.05,
        children: [
          for (final e in grandes)
            TarjetaEspacio(
              espacio: e,
              ajustes: ajustes,
              cantidad: almacen.notasDe(e.id).length,
              detalle: _detalle(e),
              onTap: () => _abrirEspacio(e),
            ),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final e in chicos)
          SizedBox(
            width: (MediaQuery.of(context).size.width - (ajustes.verPestanas ? 66 : 40) - 10) / 2,
            child: TarjetaEspacio(
              espacio: e,
              ajustes: ajustes,
              grande: false,
              cantidad: almacen.notasDe(e.id).length,
              onTap: () => _abrirEspacio(e),
            ),
          ),
        SizedBox(
          width: (MediaQuery.of(context).size.width - (ajustes.verPestanas ? 66 : 40) - 10) / 2,
          height: 64,
          child: OutlinedButton.icon(
            onPressed: _nuevoEspacio,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Nuevo espacio'),
            style: OutlinedButton.styleFrom(
              foregroundColor: t.texto,
              side: BorderSide(color: t.textoSuave.withValues(alpha: 0.5), width: 1.2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ajustes.radio * 0.8)),
            ),
          ),
        ),
      ]),
    ]);
  }

  String _detalle(Espacio e) {
    final n = almacen.notasDe(e.id).length;
    final h = almacen.hijos(e.id).length;
    return [
      '$n ${n == 1 ? 'nota' : 'notas'}',
      if (h > 0) '$h dentro',
      if (e.conPin) 'PIN',
    ].join(' · ');
  }

  Widget _colecciones(Tinta t) {
    final semana = DateTime.now().subtract(const Duration(days: 7));
    final voz = almacen.notas.where((n) => n.tipo == TipoNota.voz && n.creada.isAfter(semana)).length;
    final fijadas = almacen.notas.where((n) => n.fijada).length;
    final listas = almacen.notas.where((n) => n.tipo == TipoNota.lista).length;
    Widget pildora(Color punto, String texto, VoidCallback onTap) => ActionChip(
          onPressed: onTap,
          avatar: CircleAvatar(radius: 4, backgroundColor: punto),
          label: Text(texto),
          labelStyle: TextStyle(fontSize: 13, color: t.texto),
          backgroundColor: t.superficie,
          side: BorderSide(color: t.borde),
          shape: StadiumBorder(side: BorderSide(color: t.borde)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _titulo(t, 'Colecciones que se arman solas'),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        pildora(const Color(0xFFE0613A), 'Voz de esta semana · $voz', () => _ir(PantallaListaNotas.vozSemana())),
        pildora(Theme.of(context).colorScheme.primary, 'Fijadas · $fijadas', () => _ir(PantallaListaNotas.fijadas())),
        pildora(const Color(0xFF0E8C7A), 'Listas · $listas', () => _ir(PantallaListaNotas.listas())),
      ]),
    ]);
  }

  Widget _recientes(Tinta t) {
    final r = almacen.recientes.where(notaVisible).take(6).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _titulo(t, 'Recientes'),
      const SizedBox(height: 8),
      if (r.isEmpty)
        Text('Todavía no hay notas. Toca + para escribir la primera.',
            style: TextStyle(color: t.textoSuave)),
      for (var i = 0; i < r.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Aparecer(orden: i, child: TarjetaNota(key: ValueKey(r[i].id), nota: r[i])),
        ),
    ]);
  }

  Widget _menuNueva(Tinta t) {
    final opciones = [
      (Icons.notes_rounded, 'Texto', () => _ir(PantallaEditor(tipoNuevo: TipoNota.texto))),
      (Icons.checklist_rounded, 'Lista', () => _ir(PantallaEditor(tipoNuevo: TipoNota.lista))),
      (Icons.add_alarm_rounded, 'Recordatorio', () => _ir(const PantallaRecordatorios())),
      (Icons.mic_none_rounded, 'Voz', () => _ir(const PantallaVoz())),
      (Icons.document_scanner_outlined, 'Foto', () => _ir(const PantallaFoto())),
    ];
    return Positioned(
      right: 0,
      left: 0,
      bottom: 104,
      child: IgnorePointer(
        ignoring: !_menuAbierto,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < opciones.length; i++)
              AnimatedSlide(
                offset: _menuAbierto ? Offset.zero : const Offset(0, 0.6),
                duration: Duration(milliseconds: 260 + 60 * (opciones.length - i)),
                curve: Curves.easeOutBack,
                child: AnimatedOpacity(
                  opacity: _menuAbierto ? 1 : 0,
                  duration: Duration(milliseconds: 160 + 50 * (opciones.length - i)),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: t.superficie,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: opciones[i].$3,
                        child: SizedBox(
                          width: 180,
                          height: 52,
                          child: Row(children: [
                            const SizedBox(width: 16),
                            Icon(opciones[i].$1, color: t.texto),
                            const SizedBox(width: 12),
                            Text(opciones[i].$2,
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.texto)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dock(Tinta t) {
    final acento = Theme.of(context).colorScheme.primary;
    Widget item(IconData i, String etiqueta, VoidCallback onTap, {bool activo = false}) => Expanded(
          child: Semantics(
            button: true,
            label: etiqueta,
            child: InkResponse(
              onTap: onTap,
              radius: 28,
              child: SizedBox(
                height: 52,
                child: Icon(i, color: activo ? t.textoBarra : t.textoBarra.withValues(alpha: 0.55)),
              ),
            ),
          ),
        );
    return Container(
      height: 68,
      decoration: BoxDecoration(color: t.barra, borderRadius: BorderRadius.circular(24)),
      child: Row(children: [
        item(Icons.home_outlined, 'Inicio', () {
          setState(() => _menuAbierto = false);
          _scroll.animateTo(0, duration: Movimiento.largo, curve: Movimiento.curva);
        }, activo: true),
        item(Icons.auto_stories_outlined, 'Espacios', () => _ir(const PantallaEspacios())),
        Expanded(
          child: Semantics(
            button: true,
            label: _menuAbierto ? 'Cerrar menú' : 'Nueva nota',
            child: GestureDetector(
              onTap: () => setState(() => _menuAbierto = !_menuAbierto),
              child: Container(
                height: 52,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: acento, borderRadius: BorderRadius.circular(18)),
                child: AnimatedRotation(
                  turns: _menuAbierto ? 0.125 : 0,
                  duration: Movimiento.medio,
                  curve: Curves.easeOutBack,
                  child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
                ),
              ),
            ),
          ),
        ),
        item(Icons.tune_rounded, 'Personalizar', () => _ir(const PantallaPersonalizar())),
      ]),
    );
  }
}

class _BotonCuadrado extends StatelessWidget {
  const _BotonCuadrado({
    required this.icono,
    required this.etiqueta,
    required this.fondo,
    required this.color,
    required this.onTap,
  });
  final IconData icono;
  final String etiqueta;
  final Color fondo;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: etiqueta,
        child: Material(
          color: fondo,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Icon(icono, color: color, size: 22)),
          ),
        ),
      );
}
