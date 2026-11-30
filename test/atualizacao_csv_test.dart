import 'package:flutter_test/flutter_test.dart';
import 'package:stokio/services/atualizacao_service.dart';
import 'package:stokio/services/importacao_estoque.dart';

Map<String, dynamic> release(
  String versao, {
  String? url,
  bool previa = false,
}) => {
  'tag_name': 'v$versao',
  'prerelease': previa,
  'assets': [
    {
      'state': 'uploaded',
      'name': 'Movimenta-$versao-Android.apk',
      'browser_download_url':
          url ??
          'https://github.com/VitorGodoi12/Movimenta/releases/download/v$versao/Movimenta-$versao-Android.apk',
    },
  ],
};

void main() {
  test('Compara versões numericamente e aceita somente o APK oficial', () {
    expect(
      AtualizacaoService.interpretar(release('2.2.0'), atual: '2.2.0'),
      isNull,
    );
    expect(
      AtualizacaoService.interpretar(release('2.1.9'), atual: '2.2.0'),
      isNull,
    );
    expect(
      AtualizacaoService.interpretar(release('2.10.0'), atual: '2.9.9')?.versao,
      '2.10.0',
    );
    expect(
      AtualizacaoService.interpretar(
        release('3.0.0', previa: true),
        atual: '2.2.0',
      ),
      isNull,
    );
    expect(
      () => AtualizacaoService.interpretar(
        release('3.0.0', url: 'https://example.com/arquivo.apk'),
      ),
      throwsStateError,
    );
  });

  test('Lê CSV do Movimenta com aspas, BOM e saldo por área', () {
    final csv =
        '\uFEFFCódigo;Produto;Categoria;Quantidade;Saldo no Estoque;Saldo na Loja;Preço de venda;Custo;Local;Mínimo\r\n'
        '012345678905;"Suco; ""Laranja""";Bebidas;20;12;8;8,50;3,99;Geladeira;2\r\n';
    expect(pareceCsvEstoque(csv), isTrue);
    final item = interpretarCsvEstoque(csv).itens.single;
    expect(item.nome, 'Suco; "Laranja"');
    expect(item.codigoBarras, '012345678905');
    expect(item.quantidade, 12);
    expect(item.preco, 8.5);
    expect(item.custo, 3.99);
    expect(item.local, 'Geladeira');
    expect(item.minimo, 2);
  });

  test('CSV separa saldo vazio de linha inválida', () {
    final lista = interpretarCsvEstoque(
      'Nome,Quantidade\nArroz,\nFeijão,-2\nLeite,0',
    );
    expect(lista.itens.single.quantidade, 0);
    expect(lista.semQuantidade.single.nome, 'Arroz');
    expect(lista.pendencias, hasLength(2));
  });
}
