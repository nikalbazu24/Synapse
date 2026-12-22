import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../ia/clasificador.dart';
import '../ia/fechas.dart';
import '../main.dart';
import '../modelos.dart';
import '../tema.dart';
import '../widgets/aparecer.dart';
import '../widgets/audio.dart';
import '../widgets/papel.dart';
import '../widgets/texto_formato.dart';
import '../servicios/recordatorios.dart';
import 'dibujo.dart';
import 'foto.dart';
import 'recordatorio.dart';
import 'sugerencia.dart';

/// Editor de notas por bloques: texto con formato, casillas, audio y dibujo.
/// Mientras escribes, Sinapsis (la IA de la app) lee la nota y te dice dónde
/// la guardaría. Al salir la guarda sola, o te pregunta si quieres crear un
/// espacio nuevo con ese tema.
class PantallaEditor extends StatefulWidget {
  const PantallaEditor({
    super.key,
    this.nota,
    this.tipoNuevo = TipoNota.texto,
    this.espacioInicial,
    this.textoInicial,
    this.notaNueva,
    this.aviso,
  });

  final Nota? nota;
  final TipoNota tipoNuevo;
  final String? espacioInicial;

  /// Texto dictado por voz que llega desde la pantalla de grabación.
  final String? textoInicial;

  /// Nota armada fuera del editor (por ejemplo, desde una foto), aún sin guardar.
  final Nota? notaNueva;

  /// Mensaje para mostrar al abrir.
  final String? aviso;

  @override
  State<PantallaEditor> createState() => _PantallaEditorState();
}

class _PantallaEditorState extends State<PantallaEditor> {
  late final Nota _nota;
  late final bool _esNueva;
  late final TextEditingController _titulo;

  final Map<Bloque, ControladorFormato> _textos = {};
  final Map<Bloque, FocusNode> _focos = {};
  final Map<ItemLista, TextEditingController> _itemsCtrl = {};
  final Map<ItemLista, FocusNode> _itemsFoco = {};

  /// El último bloque de texto donde estuvo el cursor.
  Bloque? _activo;
  bool _verFormato = false;
  Set<String> _formatos = {};

  bool _espacioManual = false;

  /// La persona quitó el recordatorio a mano: Sinapsis no lo vuelve a poner.
  bool _recordatorioDescartado = false;

  /// El recordatorio que puso Sinapsis sola, y el texto del que lo sacó.
  RecordatorioDetectado? _automatico;
  String _textoLeido = '';
  bool _saliendo = false;
  Sugerencia? _sugerencia;
  Timer? _espera;

  // Dictado dentro de la nota.
  final _voz = SpeechToText();
  late final AppLifecycleListener _ciclo;
  bool _vozLista = false;
  bool _dictando = false;
  String _parcial = '';

  @override
  void initState() {
    super.initState();
    _esNueva = widget.nota == null;
    // Si sales de la app sin tocar "volver", la nota ya queda guardada.
    _ciclo = AppLifecycleListener(onInactive: _alSalirDeLaApp, onHide: _alSalirDeLaApp);
    _nota = widget.nota ??
        widget.notaNueva ??
        Nota(
          id: almacen.nuevoId(),
          tipo: widget.tipoNuevo,
          cuerpo: widget.textoInicial ?? '',
          items: widget.tipoNuevo == TipoNota.lista ? [ItemLista(texto: '')] : null,
          espacioId: widget.espacioInicial,
        );
    if (_nota.bloques.isEmpty) _nota.bloques.add(Bloque.texto());
    _espacioManual = _nota.espacioId != null;
    _titulo = TextEditingController(text: _nota.titulo)..addListener(_alCambiar);
    if (_nota.textoCompleto.trim().isNotEmpty) _pensar();
    final aviso = widget.aviso;
    if (aviso != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(aviso)));
      });
    }
    if (_esNueva && widget.tipoNuevo == TipoNota.lista) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final primero = _nota.items.isEmpty ? null : _nota.items.first;
        if (primero != null) _itemsFoco[primero]?.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _espera?.cancel();
    _ciclo.dispose();
    _voz.cancel();
    _titulo.dispose();
    for (final c in _textos.values) {
      c.dispose();
    }
    for (final f in _focos.values) {
      f.dispose();
    }
    for (final c in _itemsCtrl.values) {
      c.dispose();
    }
    for (final f in _itemsFoco.values) {
      f.dispose();
    }
    super.dispose();
  }

  // ---------- Controladores por bloque ----------

  ControladorFormato _ctrl(Bloque b) => _textos.putIfAbsent(b, () {
        final t = Tinta.de(context);
        final c = ControladorFormato(
          text: b.texto,
          colorMarca: t.textoSuave.withValues(alpha: 0.45),
          colorResaltado: const Color(0xFFFCE7A6),
        );
        c.addListener(() {
          if (b.texto != c.text) {
            b.texto = c.text;
            _alCambiar();
          }
          if (_activo == b && _verFormato) {
            final f = c.formatosActivos();
            if (f.length != _formatos.length || !f.containsAll(_formatos)) setState(() => _formatos = f);
          }
        });
        return c;
      });

  FocusNode _foco(Bloque b) => _focos.putIfAbsent(b, () {
        final f = FocusNode();
        f.addListener(() {
          if (f.hasFocus && _activo != b) setState(() => _activo = b);
        });
        return f;
      });

  TextEditingController _ctrlItem(ItemLista i) => _itemsCtrl.putIfAbsent(i, () {
        final c = TextEditingController(text: i.texto);
        c.addListener(() {
          if (i.texto != c.text) {
            i.texto = c.text;
            _alCambiar();
          }
        });
        return c;
      });

  FocusNode _focoItem(ItemLista i) => _itemsFoco.putIfAbsent(i, FocusNode.new);

  // ---------- IA ----------

  void _alCambiar() {
    _nota.titulo = _titulo.text;
    final todo = '${_titulo.text} ${_nota.bloques.where((b) => b.tipo == TipoBloque.texto).map((b) => b.texto).join(' ')}';
    _nota.etiquetas = RegExp(r'#([A-Za-zÁÉÍÓÚÜÑáéíóúüñ0-9_]+)').allMatches(todo).map((m) => m.group(1)!).toSet().toList();
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 700), () {
      _pensar();
      _autoguardar();
    });
  }

  /// "Recuérdame regar las plantas en 40 minutos": pone el aviso. Devuelve qué entendió.
  /// Si lo puso Sinapsis y el texto cambia, lo vuelve a leer; si lo elegiste tú, no lo toca.
  RecordatorioDetectado? _ponerRecordatorio() {
    if (_recordatorioDescartado || (_nota.recordatorio != null && _automatico == null)) return null;
    final texto = '${_titulo.text}\n${_nota.cuerpo}';
    if (_automatico != null && texto == _textoLeido) return _automatico;
    final r = detectarRecordatorio(texto, DateTime.now());
    _textoLeido = texto;
    if (!r.esRecordatorio || r.fecha == null) {
      if (_automatico != null) _nota.recordatorio = null;
      return _automatico = null;
    }
    _nota.recordatorio = r.fecha!.fecha;
    _nota.aviso = r.aviso;
    _nota.hecho = false;
    return _automatico = r;
  }

  /// Si sales de la app sin tocar "volver", el aviso queda puesto igual.
  void _alSalirDeLaApp() {
    if (_saliendo) return;
    if (_ponerRecordatorio() != null && mounted) setState(() {});
    _autoguardar();
  }

  /// Una nota sin texto pero con recordatorio también cuenta.
  bool get _sinNada => _nota.estaVacia && _nota.recordatorio == null;

  /// Guarda mientras escribes, sin ordenar ni preguntar nada todavía.
  void _autoguardar() {
    if (_saliendo || _sinNada) return;
    almacen.guardarNota(_nota);
  }

  void _pensar() {
    if (!mounted) return;
    if (_nota.estaVacia) {
      setState(() => _sugerencia = null);
      return;
    }
    setState(() => _sugerencia = almacen.sugerirPara(_nota));
  }

  void _usarSugerencia() {
    final s = _sugerencia;
    if (s?.espacioId == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _nota.espacioId = s!.espacioId;
      _espacioManual = true;
    });
    _autoguardar();
  }

  Future<void> _elegirEspacio() async {
    final d = await elegirEspacio(context, _nota.espacioId);
    if (d == null) return;
    setState(() {
      _nota.espacioId = d.espacioId;
      _espacioManual = true;
    });
    _autoguardar();
  }

  // ---------- Bloques ----------

  /// Inserta un bloque después del bloque activo, y deja un bloque de texto
  /// a continuación para seguir escribiendo.
  void _insertar(Bloque nuevo) {
    final i = _activo == null ? -1 : _nota.bloques.indexOf(_activo!);
    var pos = i == -1 ? _nota.bloques.length : i + 1;
    // Si el bloque activo es un texto vacío, el nuevo bloque toma su lugar.
    if (i != -1 && _activo!.tipo == TipoBloque.texto && _activo!.texto.trim().isEmpty && _nota.bloques.length > 1) {
      _nota.bloques.removeAt(i);
      pos = i;
    }
    setState(() {
      _nota.bloques.insert(pos, nuevo);
      final sigue = pos + 1 < _nota.bloques.length ? _nota.bloques[pos + 1] : null;
      if (sigue == null || sigue.tipo != TipoBloque.texto) {
        final texto = Bloque.texto();
        _nota.bloques.insert(pos + 1, texto);
        _activo = texto;
      }
    });
    HapticFeedback.selectionClick();
    _alCambiar();
  }

  void _quitar(Bloque b) {
    setState(() {
      _nota.bloques.remove(b);
      if (_nota.bloques.isEmpty) _nota.bloques.add(Bloque.texto());
      if (_activo == b) _activo = null;
    });
    if (b.tipo == TipoBloque.imagen && b.archivo != null) {
      almacen.carpetaFotos().then((c) {
        final f = File('$c/${b.archivo}');
        f.exists().then((e) {
          if (e) f.delete();
        });
      });
    }
    if (b.tipo == TipoBloque.audio && b.archivo != null) {
      almacen.carpetaAudio().then((c) {
        final f = File('$c/${b.archivo}');
        f.exists().then((e) {
          if (e) f.delete();
        });
      });
    }
    _alCambiar();
  }

  void _mover(Bloque b, int delta) {
    final i = _nota.bloques.indexOf(b);
    final j = (i + delta).clamp(0, _nota.bloques.length - 1).toInt();
    if (i == j) return;
    setState(() {
      _nota.bloques
        ..removeAt(i)
        ..insert(j, b);
    });
    _autoguardar();
  }

  Future<void> _opcionesBloque(Bloque b) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Tinta.de(context).superficie,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.arrow_upward_rounded), title: const Text('Subir'), onTap: () => Navigator.pop(c, 'subir')),
          ListTile(leading: const Icon(Icons.arrow_downward_rounded), title: const Text('Bajar'), onTap: () => Navigator.pop(c, 'bajar')),
          ListTile(leading: const Icon(Icons.delete_outline_rounded), title: const Text('Quitar de la nota'), onTap: () => Navigator.pop(c, 'quitar')),
        ]),
      ),
    );
    if (v == 'subir') _mover(b, -1);
    if (v == 'bajar') _mover(b, 1);
    if (v == 'quitar') _quitar(b);
  }

  void _agregarItem(Bloque b, {int? despuesDe}) {
    final nuevo = ItemLista(texto: '');
    setState(() => b.items.insert(despuesDe == null ? b.items.length : despuesDe + 1, nuevo));
    WidgetsBinding.instance.addPostFrameCallback((_) => _focoItem(nuevo).requestFocus());
  }

  void _quitarItem(Bloque b, ItemLista i) {
    final idx = b.items.indexOf(i);
    setState(() => b.items.remove(i));
    if (b.items.isEmpty) {
      _quitar(b);
    } else {
      final anterior = b.items[(idx - 1).clamp(0, b.items.length - 1).toInt()];
      WidgetsBinding.instance.addPostFrameCallback((_) => _focoItem(anterior).requestFocus());
    }
    _alCambiar();
  }

  Bloque _bloqueTextoParaEscribir() {
    final a = _activo;
    if (a != null && a.tipo == TipoBloque.texto && _nota.bloques.contains(a)) return a;
    final ultimo = _nota.bloques.lastWhere((b) => b.tipo == TipoBloque.texto, orElse: () {
      final t = Bloque.texto();
      _nota.bloques.add(t);
      return t;
    });
    _activo = ultimo;
    return ultimo;
  }

  // ---------- Herramientas ----------

  void _formato(String marca) {
    final b = _bloqueTextoParaEscribir();
    final c = _ctrl(b);
    HapticFeedback.selectionClick();
    if (marca == '#' || marca == '-') {
      c.alternarPrefijo(marca == '#' ? '# ' : '- ');
    } else {
      c.envolver(marca);
    }
    _foco(b).requestFocus();
    setState(() => _formatos = c.formatosActivos());
  }

  Future<void> _dibujar([Bloque? existente]) async {
    FocusScope.of(context).unfocus();
    final trazos = await Navigator.of(context).push<List<Trazo>>(
      MaterialPageRoute(builder: (_) => PantallaDibujo(trazos: existente?.trazos ?? [])),
    );
    if (trazos == null) return;
    if (existente != null) {
      setState(() => existente.trazos = trazos);
      _autoguardar();
      if (trazos.isEmpty) _quitar(existente);
    } else if (trazos.isNotEmpty) {
      _insertar(Bloque(tipo: TipoBloque.dibujo, trazos: trazos));
    }
  }

  Future<void> _foto() async {
    if (_dictando) await _pararDictado();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    final galeria = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: Tinta.de(context).superficie,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Tomar foto'), onTap: () => Navigator.pop(c, false)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Elegir de la galería'), onTap: () => Navigator.pop(c, true)),
        ]),
      ),
    );
    if (galeria == null) return;
    final r = await tomarYLeerFoto(galeria: galeria);
    if (r == null || !mounted) return;
    final (archivo, lectura) = r;
    _insertar(Bloque(tipo: TipoBloque.imagen, archivo: archivo));
    final texto = [lectura.titulo, lectura.texto].where((s) => s.trim().isNotEmpty).join('\n');
    if (texto.isNotEmpty) _insertar(Bloque.texto(texto));
    if (_titulo.text.trim().isEmpty && lectura.titulo.isNotEmpty) _titulo.text = lectura.titulo;
    var aviso = texto.isEmpty ? 'Foto agregada. No encontré texto en ella.' : 'Sinapsis leyó la foto y agregó el texto.';
    if (lectura.fecha != null && _nota.recordatorio == null) {
      setState(() => _nota.recordatorio = lectura.fecha!.fecha);
      aviso += ' Recordatorio: ${describirFecha(lectura.fecha!.fecha)}.';
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(aviso)));
  }

  Future<void> _grabar() async {
    if (_dictando) await _pararDictado();
    FocusScope.of(context).unfocus();
    final g = await grabarAudio(context);
    if (g == null) return;
    _insertar(Bloque(tipo: TipoBloque.audio, archivo: g.archivo, duracionMs: g.duracion.inMilliseconds));
  }

  Future<void> _alternarDictado() async {
    if (_dictando) {
      await _pararDictado();
      return;
    }
    if (!_vozLista) {
      try {
        _vozLista = await _voz.initialize(
          onStatus: (s) {
            if ((s == 'done' || s == 'notListening') && _dictando && mounted) _escuchar();
          },
          onError: (e) {
            if (e.errorMsg == 'error_no_match' || e.errorMsg == 'error_speech_timeout') return;
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('El dictado se detuvo (${e.errorMsg})')));
              setState(() => _dictando = false);
            }
          },
        );
      } catch (_) {
        _vozLista = false;
      }
      if (!_vozLista) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('El dictado no está disponible. Revisa el permiso de micrófono.')));
        }
        return;
      }
    }
    final b = _bloqueTextoParaEscribir();
    _foco(b).requestFocus();
    HapticFeedback.mediumImpact();
    setState(() {
      _dictando = true;
      _parcial = '';
    });
    _escuchar();
  }

  void _escuchar() {
    _voz.listen(
      onResult: _alDictar,
      localeId: 'es_CL',
      listenFor: const Duration(minutes: 5),
      pauseFor: const Duration(seconds: 8),
      listenOptions: SpeechListenOptions(partialResults: true, listenMode: ListenMode.dictation, cancelOnError: false),
    );
  }

  void _alDictar(SpeechRecognitionResult r) {
    if (!mounted) return;
    if (r.finalResult) {
      final texto = r.recognizedWords.trim();
      if (texto.isNotEmpty) {
        final c = _ctrl(_bloqueTextoParaEscribir());
        final antes = c.text.trimRight();
        final mayus = antes.isEmpty || antes.endsWith('.') || antes.endsWith('\n');
        c.insertar(mayus ? texto[0].toUpperCase() + texto.substring(1) : texto);
      }
      setState(() => _parcial = '');
    } else {
      setState(() => _parcial = r.recognizedWords);
    }
  }

  Future<void> _pararDictado() async {
    setState(() {
      _dictando = false;
      _parcial = '';
    });
    await _voz.stop();
  }

  Future<void> _recordatorio() async {
    FocusScope.of(context).unfocus();
    final r = await elegirRecordatorio(
      context,
      textoNota: '${_titulo.text}\n${_nota.cuerpo}\n${_nota.items.map((i) => i.texto).join('\n')}',
      tituloNota: _nota.tituloVisible,
      actual: _nota.recordatorio,
      repetir: _nota.repetir,
      aviso: _nota.aviso,
    );
    if (r == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _automatico = null;
      _nota.recordatorio = r.fecha;
      _nota.repetir = r.fecha == null ? 0 : r.repetir;
      _nota.aviso = r.aviso;
      _nota.hecho = false;
    });
    if (r.fecha == null) {
      _recordatorioDescartado = true;
      if (almacen.nota(_nota.id) != null) almacen.guardarNota(_nota);
    } else {
      _autoguardar();
    }
    if (r.fecha != null) {
      final ok = await Recordatorios.pedirPermiso(exacta: true);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Sin permiso de notificaciones el aviso no se mostrará. Puedes darlo en Ajustes de Android.')));
      }
    }
  }

  // ---------- Guardar y salir ----------

  void _limpiar() {
    for (final b in _nota.bloques) {
      if (b.tipo == TipoBloque.casillas) b.items.removeWhere((i) => i.texto.trim().isEmpty);
    }
    _nota.bloques.removeWhere((b) => b.estaVacio);
    if (_nota.bloques.isEmpty) _nota.bloques.add(Bloque.texto());
    if (_nota.tipo != TipoNota.voz) {
      final soloCasillas = _nota.bloques.every((b) => b.tipo == TipoBloque.casillas || b.estaVacio) &&
          _nota.bloques.any((b) => b.tipo == TipoBloque.casillas);
      _nota.tipo = soloCasillas ? TipoNota.lista : TipoNota.texto;
    }
  }

  Future<void> _cerrar() async {
    if (_saliendo) return;
    _espera?.cancel();
    if (_dictando) await _pararDictado();
    if (!mounted) return;
    final mensajero = ScaffoldMessenger.of(context);
    String? aviso;

    if (_sinNada) {
      if (almacen.nota(_nota.id) != null) almacen.borrarNota(_nota);
    } else if (_nota.estaVacia) {
      // Solo tiene recordatorio: se guarda igual, con un nombre para reconocerlo.
      _nota.titulo = 'Recordatorio';
      _limpiar();
      almacen.guardarNota(_nota);
      aviso = 'Recordatorio guardado: ${describirFecha(_nota.recordatorio!)}';
    } else {
      // Sinapsis revisa si la nota es un recordatorio ("recuérdame pagar la luz mañana a las 9").
      {
        final r = _ponerRecordatorio();
        if (r != null) {
          if (_nota.titulo.trim().isEmpty) _nota.titulo = r.titulo;
          aviso = 'Sinapsis lo convirtió en ${Recordatorios.nombresAviso[r.aviso].toLowerCase()}: ${describirFecha(r.fecha!.fecha)}';
          await Recordatorios.pedirPermiso(exacta: true);
          if (!mounted) return;
        }
      }
      if (_nota.espacioId == null && !_espacioManual) {
        final s = almacen.sugerirPara(_nota);
        if (s.encontro && ajustes.iaAutomatica) {
          _nota.espacioId = s.espacioId;
          aviso = [aviso, 'Guardada en ${almacen.espacio(s.espacioId)?.nombre}'].whereType<String>().join(' · ');
        } else {
          final d = await preguntarDestino(context, _nota, s);
          if (!mounted) return;
          if (d == null) return; // Cerró la hoja: sigue editando.
          _nota.espacioId = d.espacioId;
          final e = almacen.espacio(d.espacioId);
          aviso = e == null ? 'Nota guardada sin ordenar' : 'Guardada en ${e.nombre}';
        }
      }
      _limpiar();
      almacen.guardarNota(_nota);
    }

    setState(() => _saliendo = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pop();
      if (aviso != null) {
        final nota = _nota;
        mensajero.showSnackBar(SnackBar(
          content: Text(aviso),
          action: SnackBarAction(
            label: 'Cambiar',
            onPressed: () async {
              final ctx = navegador.currentContext;
              if (ctx == null) return;
              final d = await elegirEspacio(ctx, nota.espacioId);
              if (d == null) return;
              nota.espacioId = d.espacioId;
              almacen.guardarNota(nota);
            },
          ),
        ));
      }
    });
  }

  void _borrar() {
    final nota = _nota;
    final mensajero = ScaffoldMessenger.of(context);
    final guardada = almacen.nota(nota.id) != null;
    if (guardada) almacen.borrarNota(nota);
    setState(() => _saliendo = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).pop();
      if (guardada) {
        mensajero.showSnackBar(SnackBar(
          content: const Text('Nota borrada'),
          action: SnackBarAction(label: 'Deshacer', onPressed: () => almacen.restaurarNota(nota)),
        ));
      }
    });
  }

  // ---------- Interfaz ----------

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final e = almacen.espacio(_nota.espacioId);
    final pal = paletaDe(e);
    return PopScope(
      canPop: _saliendo,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cerrar();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: t.fondo,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Guardar y volver',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _cerrar,
          ),
          titleSpacing: 0,
          title: Align(
            alignment: Alignment.centerLeft,
            child: AnimatedSwitcher(
              duration: Movimiento.medio,
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(a), child: c),
              ),
              child: ActionChip(
                key: ValueKey(e?.id),
                onPressed: _elegirEspacio,
                avatar: CircleAvatar(radius: 5, backgroundColor: e == null ? t.textoSuave : pal.base),
                label: Text(e?.nombre ?? 'Sin ordenar'),
                backgroundColor: e == null ? t.superficie : pal.tinta,
                labelStyle: TextStyle(color: e == null ? t.texto : pal.texto, fontWeight: FontWeight.w600),
                side: BorderSide(color: e == null ? t.borde : pal.tinta),
              ),
            ),
          ),
          actions: [
            IconButton(
              tooltip: _nota.recordatorio == null ? 'Poner recordatorio' : 'Cambiar recordatorio',
              onPressed: _recordatorio,
              style: _nota.recordatorio == null
                  ? null
                  : IconButton.styleFrom(backgroundColor: t.barra, foregroundColor: t.textoBarra),
              icon: Icon(_nota.recordatorio == null ? Icons.notifications_none_rounded : Icons.notifications_active_rounded),
            ),
            IconButton(
              tooltip: _nota.fijada ? 'Desfijar' : 'Fijar',
              icon: AnimatedSwitcher(
                duration: Movimiento.corto,
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: Icon(_nota.fijada ? Icons.push_pin : Icons.push_pin_outlined, key: ValueKey(_nota.fijada)),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                setState(() => _nota.fijada = !_nota.fijada);
                _autoguardar();
              },
            ),
            PopupMenuButton<String>(
              tooltip: 'Más opciones',
              onSelected: (v) {
                if (v == 'md') {
                  Clipboard.setData(ClipboardData(text: _nota.aMarkdown(e?.nombre)));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copiada como Markdown')));
                } else if (v == 'borrar') {
                  _borrar();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'md', child: Text('Copiar como Markdown')),
                PopupMenuItem(value: 'borrar', child: Text('Borrar nota')),
              ],
            ),
          ],
        ),
        body: Column(children: [
          Expanded(
            child: FondoPapel(
              tipo: ajustes.papel,
              fondo: t.fondo,
              puntos: t.puntos,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
                children: [
                  TextField(
                    controller: _titulo,
                    autofocus: _esNueva && widget.textoInicial == null && widget.tipoNuevo == TipoNota.texto,
                    textCapitalization: TextCapitalization.sentences,
                    style: letraTitulo(ajustes, size: 28, color: t.texto),
                    maxLines: null,
                    decoration: InputDecoration(
                      hintText: _nota.tipo == TipoNota.lista ? 'Nombre de la lista' : 'Título',
                      hintStyle: letraTitulo(ajustes, size: 28, color: t.textoSuave.withValues(alpha: 0.5)),
                      border: InputBorder.none,
                    ),
                  ),
                  AnimatedSize(
                    duration: Movimiento.medio,
                    curve: Movimiento.curva,
                    alignment: Alignment.topLeft,
                    child: _nota.recordatorio == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: InputChip(
                                avatar: Icon(iconosAviso[_nota.aviso.clamp(0, 2).toInt()], size: 16, color: t.textoBarra),
                                label: Text(
                                  '${Recordatorios.nombresAviso[_nota.aviso.clamp(0, 2).toInt()]} · ${describirFecha(_nota.recordatorio!)}' +
                                      (_nota.repetir == 0 ? '' : ' · ${nombresRepetir[_nota.repetir].toLowerCase()}'),
                                ),
                                labelStyle: TextStyle(color: t.textoBarra, fontSize: 13),
                                backgroundColor: t.barra,
                                side: BorderSide.none,
                                deleteIconColor: t.textoBarra,
                                onPressed: _recordatorio,
                                onDeleted: () {
                                  setState(() {
                                    _automatico = null;
                                    _nota.recordatorio = null;
                                    _nota.repetir = 0;
                                    _recordatorioDescartado = true;
                                  });
                                  if (almacen.nota(_nota.id) != null) almacen.guardarNota(_nota);
                                },
                              ),
                            ),
                          ),
                  ),
                  _ChipSinapsis(sugerencia: _sugerencia, yaEnEspacio: _nota.espacioId != null, onUsar: _usarSugerencia),
                  if (_nota.tipo == TipoNota.voz)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [
                        Icon(Icons.mic_none_rounded, size: 16, color: t.textoSuave),
                        const SizedBox(width: 6),
                        Text('Dictada y transcrita en el teléfono', style: TextStyle(fontSize: 13, color: t.textoSuave)),
                      ]),
                    ),
                  const SizedBox(height: 8),
                  for (final b in _nota.bloques)
                    Padding(
                      key: ObjectKey(b),
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Aparecer(desde: 10, child: _bloque(t, b)),
                    ),
                  if (_nota.etiquetas.isNotEmpty)
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final et in _nota.etiquetas)
                        Chip(
                          label: Text('#$et'),
                          labelStyle: TextStyle(fontSize: 13, color: pal.texto),
                          backgroundColor: pal.tinta,
                          side: BorderSide.none,
                          visualDensity: VisualDensity.compact,
                        ),
                    ]),
                ],
              ),
            ),
          ),
          _herramientas(t),
        ]),
      ),
    );
  }

  Widget _bloque(Tinta t, Bloque b) {
    switch (b.tipo) {
      case TipoBloque.texto:
        final unico = _nota.bloques.where((x) => x.tipo == TipoBloque.texto).length == 1;
        return TextField(
          controller: _ctrl(b),
          focusNode: _foco(b),
          autofocus: _esNueva && widget.textoInicial == null && widget.tipoNuevo == TipoNota.voz,
          maxLines: null,
          minLines: unico ? 6 : 1,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(fontSize: 17, height: 1.6, color: t.texto),
          decoration: InputDecoration(
            isDense: true,
            hintText: unico ? 'Escribe… usa Aa para dar formato y #etiquetas si quieres' : null,
            hintStyle: TextStyle(color: t.textoSuave.withValues(alpha: 0.6)),
            border: InputBorder.none,
          ),
        );
      case TipoBloque.casillas:
        return Column(children: [
          for (final i in b.items)
            Row(key: ObjectKey(i), children: [
              Checkbox(
                value: i.hecho,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => i.hecho = v ?? false);
                  _autoguardar();
                },
              ),
              Expanded(
                child: TextField(
                  controller: _ctrlItem(i),
                  focusNode: _focoItem(i),
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) {
                    if (i.texto.trim().isEmpty) {
                      _quitarItem(b, i);
                    } else {
                      _agregarItem(b, despuesDe: b.items.indexOf(i));
                    }
                  },
                  style: TextStyle(
                    fontSize: 16,
                    color: i.hecho ? t.textoSuave : t.texto,
                    decoration: i.hecho ? TextDecoration.lineThrough : TextDecoration.none,
                  ),
                  decoration: const InputDecoration(isDense: true, border: InputBorder.none, hintText: 'Elemento'),
                ),
              ),
              IconButton(
                tooltip: 'Quitar elemento',
                visualDensity: VisualDensity.compact,
                onPressed: () => _quitarItem(b, i),
                icon: Icon(Icons.close_rounded, size: 18, color: t.textoSuave),
              ),
            ]),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _agregarItem(b),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Agregar casilla'),
              style: TextButton.styleFrom(foregroundColor: t.textoSuave),
            ),
          ),
        ]);
      case TipoBloque.audio:
        return GestureDetector(
          onLongPress: () => _opcionesBloque(b),
          child: ReproductorAudio(
            archivo: b.archivo ?? '',
            duracion: Duration(milliseconds: b.duracionMs),
            onBorrar: () => _quitar(b),
          ),
        );
      case TipoBloque.imagen:
        return GestureDetector(
          onLongPress: () => _opcionesBloque(b),
          child: Builder(
            builder: (context) => ClipRRect(
              borderRadius: BorderRadius.circular(ajustes.radio * 0.8),
              child: almacen.rutaFotos != null
                  ? Image.file(
                      File('${almacen.rutaFotos}/${b.archivo}'),
                      fit: BoxFit.cover,
                      // Se abre al tamaño de la pantalla, no al de la cámara: gasta mucha menos memoria.
                      cacheWidth: (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context)).round(),
                      semanticLabel: 'Foto de la nota',
                      errorBuilder: (_, __, ___) => Container(height: 80, color: t.borde, alignment: Alignment.center, child: const Text('No se encontró la foto')),
                    )
                  : Container(height: 160, color: t.borde),
            ),
          ),
        );
      case TipoBloque.dibujo:
        return GestureDetector(
          onTap: () => _dibujar(b),
          onLongPress: () => _opcionesBloque(b),
          child: Container(
            decoration: BoxDecoration(
              color: t.superficie,
              borderRadius: BorderRadius.circular(ajustes.radio * 0.8),
              border: Border.all(color: t.borde),
            ),
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('DIBUJO', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: t.textoSuave)),
                const Spacer(),
                Text('Toca para seguir dibujando', style: TextStyle(fontSize: 12, color: t.textoSuave)),
              ]),
              const SizedBox(height: 6),
              AspectRatio(
                aspectRatio: proporcionDibujo,
                child: CustomPaint(painter: PintorTrazos(b.trazos), size: Size.infinite),
              ),
            ]),
          ),
        );
    }
  }

  Widget _herramientas(Tinta t) {
    final acento = Theme.of(context).colorScheme.primary;
    const coral = Color(0xFFE0613A);
    Widget herramienta(IconData i, String etiqueta, VoidCallback onTap, {bool activo = false, Color? color}) => Expanded(
          child: Tooltip(
            message: etiqueta,
            child: Semantics(
              button: true,
              selected: activo,
              label: etiqueta,
              child: GestureDetector(
                onTap: onTap,
                child: AnimatedContainer(
                  duration: Movimiento.corto,
                  height: 48,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: activo ? (color ?? acento) : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(i, color: activo ? Colors.white : t.textoBarra),
                ),
              ),
            ),
          ),
        );

    Widget estilo(String marca, String etiqueta, Widget contenido) {
      final on = _formatos.contains(marca);
      return Expanded(
        child: Tooltip(
          message: etiqueta,
          child: Semantics(
            button: true,
            selected: on,
            label: etiqueta,
            child: GestureDetector(
              onTap: () => _formato(marca),
              child: AnimatedContainer(
                duration: Movimiento.corto,
                height: 40,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: on ? t.barra : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                child: IconTheme(
                  data: IconThemeData(color: on ? t.textoBarra : t.texto),
                  child: DefaultTextStyle(
                    style: TextStyle(color: on ? t.textoBarra : t.texto, fontSize: 18),
                    child: contenido,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedSize(
            duration: Movimiento.medio,
            curve: Movimiento.curva,
            child: _dictando
                ? Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: const Color(0xFFFBDCD0), borderRadius: BorderRadius.circular(16)),
                    child: Row(children: [
                      const _PuntoLatiendo(),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _parcial.isEmpty ? 'Escuchando… habla y se escribirá aquí' : _parcial,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Color(0xFF7F2F14), fontSize: 15),
                        ),
                      ),
                      TextButton(
                        onPressed: _pararDictado,
                        child: const Text('Listo', style: TextStyle(color: Color(0xFF7F2F14), fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  )
                : const SizedBox(width: double.infinity),
          ),
          AnimatedSize(
            duration: Movimiento.medio,
            curve: Movimiento.curva,
            child: _verFormato
                ? Container(
                    height: 52,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: t.superficie,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: t.borde),
                    ),
                    child: Row(children: [
                      estilo('**', 'Negrita', const Text('B', style: TextStyle(fontWeight: FontWeight.w900))),
                      estilo('_', 'Cursiva', const Text('I', style: TextStyle(fontStyle: FontStyle.italic, fontFamily: 'serif'))),
                      estilo('++', 'Subrayado', const Text('U', style: TextStyle(decoration: TextDecoration.underline))),
                      estilo('#', 'Título', const Text('H', style: TextStyle(fontWeight: FontWeight.w900))),
                      estilo('==', 'Resaltador', const Icon(Icons.border_color_outlined, size: 20)),
                      estilo('-', 'Viñeta', const Icon(Icons.format_list_bulleted_rounded, size: 22)),
                    ]),
                  )
                : const SizedBox(width: double.infinity),
          ),
          Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(color: t.barra, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              herramienta(Icons.text_fields_rounded, 'Formato de texto', () {
                setState(() {
                  _verFormato = !_verFormato;
                  final a = _activo;
                  if (a != null && a.tipo == TipoBloque.texto) _formatos = _ctrl(a).formatosActivos();
                });
              }, activo: _verFormato),
              herramienta(Icons.checklist_rounded, 'Agregar casillas', () {
                final b = Bloque.casillas();
                _insertar(b);
                WidgetsBinding.instance.addPostFrameCallback((_) => _focoItem(b.items.first).requestFocus());
              }),
              herramienta(_dictando ? Icons.mic_rounded : Icons.mic_none_rounded, 'Dictar aquí', _alternarDictado,
                  activo: _dictando, color: coral),
              herramienta(Icons.graphic_eq_rounded, 'Grabar audio', _grabar),
              herramienta(Icons.brush_outlined, 'Dibujar', () => _dibujar()),
              herramienta(Icons.document_scanner_outlined, 'Foto: Sinapsis la lee', _foto),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _PuntoLatiendo extends StatefulWidget {
  const _PuntoLatiendo();

  @override
  State<_PuntoLatiendo> createState() => _PuntoLatiendoState();
}

class _PuntoLatiendoState extends State<_PuntoLatiendo> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
        child: Container(
          width: 12,
          height: 12,
          decoration: const BoxDecoration(color: Color(0xFFE0613A), shape: BoxShape.circle),
        ),
      );
}

/// La pista de Sinapsis bajo el título, que cambia con una animación suave.
class _ChipSinapsis extends StatelessWidget {
  const _ChipSinapsis({required this.sugerencia, required this.yaEnEspacio, required this.onUsar});

  final Sugerencia? sugerencia;
  final bool yaEnEspacio;
  final VoidCallback onUsar;

  @override
  Widget build(BuildContext context) {
    final t = Tinta.de(context);
    final s = sugerencia;
    Widget? contenido;
    if (s != null && !yaEnEspacio) {
      final e = almacen.espacio(s.espacioId);
      final pal = paletaDe(e);
      contenido = Material(
        key: ValueKey('${s.espacioId}-${s.temaPropuesto}'),
        color: e == null ? t.superficie : pal.tinta,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: e == null ? null : onUsar,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
            child: Row(children: [
              const SimboloSinapsis(tamano: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  e == null
                      ? 'Sinapsis: parece un tema nuevo, "${s.temaPropuesto}". Te preguntaré al salir.'
                      : 'Sinapsis: esto parece de ${e.nombre}',
                  style: TextStyle(fontSize: 13, color: e == null ? t.textoSuave : pal.texto),
                ),
              ),
              if (e != null) Text('Usar', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: pal.texto)),
            ]),
          ),
        ),
      );
    }
    return AnimatedSize(
      duration: Movimiento.medio,
      curve: Movimiento.curva,
      child: AnimatedSwitcher(
        duration: Movimiento.medio,
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.95, end: 1.0).animate(a), child: c),
        ),
        child: contenido ?? const SizedBox(width: double.infinity, key: ValueKey('vacio')),
      ),
    );
  }
}
