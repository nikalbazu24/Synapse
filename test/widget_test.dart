import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:synapse/modelos.dart';
import 'package:synapse/widgets/texto_formato.dart';

void main() {
  test('una nota se exporta como Markdown con su lista', () {
    final n = Nota(
      id: '1',
      tipo: TipoNota.lista,
      titulo: 'Compras',
      items: [ItemLista(texto: 'Pan', hecho: true), ItemLista(texto: 'Leche')],
    );
    final md = n.aMarkdown('Familia');
    expect(md, contains('# Compras'));
    expect(md, contains('- [x] Pan'));
    expect(md, contains('- [ ] Leche'));
    expect(md, contains('espacio: "Familia"'));
  });

  test('una nota se guarda y se recupera igual', () {
    final n = Nota(id: '2', tipo: TipoNota.voz, cuerpo: 'Hola', espacioId: 'pie', fijada: true);
    final copia = Nota.fromJson(n.toJson());
    expect(copia.cuerpo, 'Hola');
    expect(copia.tipo, TipoNota.voz);
    expect(copia.espacioId, 'pie');
    expect(copia.fijada, isTrue);
  });

  test('las notas de la versión 0.1 se convierten a bloques', () {
    final vieja = {
      'id': 'x',
      'tipo': 'texto',
      'cuerpo': 'Hola mundo',
      'items': [
        {'t': 'Pan', 'h': true},
      ],
    };
    final n = Nota.fromJson(vieja);
    expect(n.bloques.length, 2);
    expect(n.bloques.first.tipo, TipoBloque.texto);
    expect(n.cuerpo, 'Hola mundo');
    expect(n.items.single.texto, 'Pan');
  });

  test('el formato se quita para mostrar el texto limpio', () {
    expect(sinFormato('**hola** _que_ ++tal++ ==bien=='), 'hola que tal bien');
    expect(sinFormato('# Título'), 'Título');
  });

  test('los botones de formato envuelven lo seleccionado', () {
    final c = ControladorFormato(text: 'hola mundo', colorMarca: Colors.grey, colorResaltado: Colors.yellow);
    c.selection = const TextSelection(baseOffset: 5, extentOffset: 10);
    c.envolver('**');
    expect(c.text, 'hola **mundo**');
    expect(c.formatosActivos(), contains('**'));
    c.envolver('**');
    expect(c.text, 'hola mundo');
    c.alternarPrefijo('# ');
    expect(c.text, '# hola mundo');
  });
}
