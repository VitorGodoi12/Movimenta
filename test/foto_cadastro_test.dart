import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stokio/models/foto_cadastro.dart';

FotoCadastro foto(String texto) =>
    FotoCadastro(imagem: Uint8List(0), texto: texto);

void main() {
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
      foto('R \$ 1.234, 56\nR\$ 8.99\nPESO 1.50 L').precos.map((p) => p.valor),
      [1234.56, 8.99],
    );
  });
}
