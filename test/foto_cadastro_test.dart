import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stokio/models/foto_cadastro.dart';

FotoCadastro foto(String texto) =>
    FotoCadastro(imagem: Uint8List(0), texto: texto, codigos: []);

void main() {
  test('Prioriza VAL e exclui fabricação e datas sem rótulo', () {
    final resultado = foto('FAB 09.11.26 VAL 04/2028\n31/02/2028\n28/03/28');
    expect(resultado.validades.single, (
      data: DateTime(2028, 4, 30),
      rotulo: 'VAL 04/2028',
    ));
  });

  test('Vincula abreviações à data mesmo em outra linha', () {
    expect(
      foto('FAB. 09/11/26\nVAL.:\n08 12 26').validades.single.data,
      DateTime(2026, 12, 8),
    );
    expect(foto('FAB 12/2026').validades, isEmpty);
    expect(foto('VAL.: 04/28').validades.single.data, DateTime(2028, 4, 30));
    expect(foto('28/03/28').validades.single.data, DateTime(2028, 3, 28));
    expect(foto('VAL 31/02/2028').validades, isEmpty);
  });

  test('Lê preço inteiro rotulado e moeda separada pela linha do OCR', () {
    expect(
      foto('PREÇO: 15\nVALOR 8.90\nR \$\n10,49').precos.map((p) => p.valor),
      [15, 8.90, 10.49],
    );
  });

  test('Distingue preços de medidas e parcelas', () {
    final resultado = foto(
      'NORMAL R\$ 12,99\nATACADO 10,49\nVOLUME 1,50 L\n3 x R\$ 5,90',
    );
    expect(resultado.precos.map((p) => p.valor), [12.99, 10.49]);
  });

  test('Aceita espaços de OCR e ponto decimal com símbolo de moeda', () {
    expect(
      foto('VAL 29 / 02 / 2028').validades.single.data,
      DateTime(2028, 2, 29),
    );
    expect(
      foto('R \$ 1.234, 56\nR\$ 8.99\nPESO 1.50 L').precos.map((p) => p.valor),
      [1234.56, 8.99],
    );
  });

  test('Lê unidades da embalagem sem interpretar a medida', () {
    expect(foto('6 GARRAFAS DE 2 L').unidadesPorVolume, 6);
    expect(foto('VOLUME 2 L').unidadesPorVolume, isNull);
  });
}
