import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stokio/models/foto_cadastro.dart';
import 'package:stokio/utils/ditado_produto.dart';
import 'package:stokio/utils/entrada_rapida.dart';

void main() {
  test('Lê validade curta e longa e rejeita data impossível', () {
    for (final texto in ['150327', '15032027', '15/03/27', '15/03/2027']) {
      expect(lerDataBrasileira(texto), DateTime(2027, 3, 15));
    }
    expect(lerDataBrasileira('31/02/27'), isNull);
  });

  test('Digitação em centavos e colagem formatada mantêm o mesmo preço', () {
    for (final texto in ['850', '8,50', 'R\$ 8,50']) {
      final novo = const MascaraReais().formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(
          text: texto,
          selection: TextSelection.collapsed(offset: texto.length),
        ),
      );
      expect(novo.text, '8,50');
      expect(lerReais(novo.text), 8.5);
    }
  });

  test('Interpreta ditado com três campos e entrada avulsa', () {
    final esperado = (
      preco: 8.5,
      quantidade: 20,
      validade: DateTime(2027, 3, 15),
    );
    expect(
      interpretarDitado(
        'Preço oito reais e cinquenta, quantidade vinte, validade quinze de março de vinte e sete',
      ),
      esperado,
    );
    expect(
      interpretarDitado('Validade 15/03/27, quantidade 20, preço 8.50'),
      esperado,
    );
    expect(interpretarDitado('quantidade cinco unidades').quantidade, 5);
  });

  test('Distingue fabricação de validade no texto reconhecido', () {
    final foto = FotoCadastro(
      imagem: Uint8List(0),
      texto: 'FAB 10/11/26\nVENCIMENTO 15.03.27',
    );
    expect(foto.validades.single.data, DateTime(2027, 3, 15));
  });
}
