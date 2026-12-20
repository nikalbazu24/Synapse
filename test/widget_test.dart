import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/modelos.dart';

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
}
