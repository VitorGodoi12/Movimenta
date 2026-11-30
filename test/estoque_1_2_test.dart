import 'package:stokio/models/distribuicao_produto.dart';
import 'package:stokio/models/posicao_produto.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stokio/models/fornecedor.dart';
import 'package:stokio/models/movimentacao.dart';
import 'package:stokio/models/produto.dart';
import 'package:stokio/services/armazenamento.dart';
import 'package:stokio/services/backup_service.dart';
import 'package:stokio/services/estoque_service.dart';
import 'package:stokio/services/importacao_estoque.dart';

void main() {
  late EstoqueService servico;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Armazenamento.iniciar();
    servico = EstoqueService();
    addTearDown(servico.dispose);
  });

  test('Transferir posição preserva a validade, o restante e o total', () {
    final d1 = DateTime(2027, 3, 15);
    final d2 = DateTime(2027, 4, 15);
    final origem = PosicaoProduto(
      loja: true,
      quantidade: 4,
      local: 'Prateleira',
      validade: d2,
    );
    final produto = Produto(
      id: 'transferir',
      nome: 'Suco',
      categoria: 'Bebidas',
      quantidade: 10,
      minimo: 0,
      preco: 0,
      posicoes: [
        PosicaoProduto(
          loja: true,
          quantidade: 6,
          local: 'Geladeira',
          validade: d1,
        ),
        origem,
      ],
    );
    servico.adicionar(produto);
    expect(
      servico.transferir(produto.id, 5, paraLoja: false, origem: origem),
      isNull,
    );
    final m = servico.transferir(
      produto.id,
      3,
      paraLoja: false,
      origem: origem,
      localDestino: 'Depósito',
    );
    expect(m?.tipo, TipoMovimento.transferencia);
    expect((produto.saldoLoja, produto.saldoEstoque), (7, 3));
    final movido = produto.posicoes!.singleWhere((p) => p.local == 'Depósito');
    expect((movido.quantidade, movido.validade, movido.loja), (3, d2, false));
    expect(servico.desfazer(m!), isTrue);
    expect(produto.saldoLoja, 10);
  });

  test('Coca-Cola mantém posições e validades após reabrir e registra só um ajuste', () async {
    final d1 = DateTime(2027, 3, 15);
    final d2 = DateTime(2027, 4, 15);
    final distribuicao = DistribuicaoProduto([
      const PosicaoProduto(loja: true, quantidade: 20),
    ]);
    const livre = (loja: true, local: null);
    const geladeira = (loja: true, local: 'Geladeira');
    expect(distribuicao.mover(livre, 'Geladeira', 10), isTrue);
    expect(distribuicao.mover(livre, 'Prateleira', 5), isTrue);
    expect(distribuicao.disponivel(livre), 5);
    expect(distribuicao.datar(geladeira, d1, 6), isTrue);
    expect(distribuicao.disponivel(geladeira, semValidade: true), 4);
    expect(distribuicao.datar(geladeira, d2, 4), isTrue);
    final produto = Produto(
      id: 'coca',
      nome: 'Coca-Cola',
      categoria: 'Refrigerantes',
      quantidade: 20,
      minimo: 1,
      preco: 8.50,
      posicoes: distribuicao.posicoes,
    );
    servico.adicionar(produto);
    expect(distribuicao.ajustarAutomaticamente(true, 18), isTrue);
    servico.salvarDistribuicao(
      produto,
      distribuicao.posicoes,
      saldoEstoqueAnterior: 0,
      saldoLojaAnterior: 20,
    );
    servico.salvarDistribuicao(
      produto,
      distribuicao.posicoes,
      saldoEstoqueAnterior: 0,
      saldoLojaAnterior: 18,
    );
    await servico.salvar();
    final reaberto = EstoqueService();
    addTearDown(reaberto.dispose);
    await reaberto.carregar();
    final salvo = reaberto.produtos.single;
    final posicoes = DistribuicaoProduto(salvo.posicoes!);
    expect((salvo.saldoLoja, salvo.saldoEstoque), (18, 0));
    expect(posicoes.disponivel(geladeira), 10);
    expect(posicoes.disponivel((loja: true, local: 'Prateleira')), 5);
    expect(posicoes.disponivel(livre), 3);
    expect(salvo.lotes, {d1: 6, d2: 4, null: 8});
    expect(
      reaberto.historico
          .where((m) => m.tipo == TipoMovimento.ajuste)
          .single
          .delta,
      -2,
    );
    expect(posicoes.mover(geladeira, 'Prateleira', 3), isTrue);
    expect(
      posicoes.posicoes
          .singleWhere((p) => p.local == 'Prateleira' && p.validade == d1)
          .quantidade,
      3,
    );
  });

  test('Transfere nos dois sentidos sem alterar o total ou as validades', () {
    final data = DateTime(2030, 1, 1);
    final produto = Produto(
      id: 'suco',
      nome: 'Suco',
      categoria: 'Bebidas',
      quantidade: 12,
      minimo: 2,
      preco: 5,
      validade: data,
      saldoLoja: 2,
    );
    servico.adicionar(produto);
    expect(servico.transferir('suco', 11, paraLoja: true), isNull);
    final transferencia = servico.transferir('suco', 4, paraLoja: true)!;
    expect((produto.saldoEstoque, produto.saldoLoja), (6, 6));
    final registro = Movimentacao.fromJson(transferencia.toJson());
    expect(registro.tipo, TipoMovimento.transferencia);
    expect(registro.delta, 0);
    expect(registro.deltaLoja, 4);
    expect(registro.motivo, 'Estoque → Loja');
    expect(servico.transferir('suco', 0, paraLoja: false), isNull);
    expect(servico.transferir('suco', 3, paraLoja: false)!.deltaLoja, -3);
    expect((produto.saldoEstoque, produto.saldoLoja), (9, 3));
    expect(produto.lotes, {data: 12});
  });

  test(
    'Converte caixas, preserva lotes e baixa o que vence primeiro',
    () async {
      final antes = DateTime(2030, 2, 2);
      final depois = DateTime(2030, 3, 3);
      final produto = Produto(
        id: 'p',
        nome: 'Suco',
        categoria: 'Bebidas',
        quantidade: 3,
        minimo: 0,
        preco: 4,
        validade: antes,
      );
      servico.adicionar(produto);
      final item = interpretarListaEstoque('{ Bebidas }\n2 cx Suco')
          .itens
          .single;
      expect(servico.fatorImportacao(item), 0);
      await servico.importarContagem([item.comFator(12)]);
      expect(servico.fatorImportacao(item), 12);
      expect(produto.quantidade, 24);
      expect(produto.lotes[antes], 3);

      servico.movimentar(produto, TipoMovimento.entrada, 5, validade: depois);
      final venda = servico.registrarVenda([
        ItemVenda(produto, 4),
      ], pagamento: 'Pix');
      expect(Movimentacao.fromJson(venda.single.toJson()).pagamento, 'Pix');
      expect(produto.lotes[antes], isNull);
      expect(produto.lotes[depois], 4);
      expect(produto.quantidade, 25);
      servico.desfazerVarias(venda);
      expect(produto.lotes[antes], 3);
      expect(produto.lotes[depois], 5);
      final reaberto = Produto.fromJson(produto.toJson());
      expect(reaberto.quantidade, 29);
      expect(reaberto.lotes, produto.lotes);
    },
  );

  test('Sugere reposição antecipada pelo ritmo de vendas e prazo', () {
    servico.adicionarFornecedor(
      Fornecedor(id: 'f', nome: 'Entrega', prazoDias: 8),
    );
    final produto = Produto(
      id: 'p',
      nome: 'Suco',
      categoria: 'Bebidas',
      quantidade: 40,
      minimo: 1,
      preco: 4,
      fornecedorId: 'f',
    );
    servico.adicionar(produto);
    servico.registrarVenda([ItemVenda(produto, 30)]);
    expect(produto.quantidade, 10);
    expect(servico.listaCompras.single.sugerido, 5);
  });

  test('Valida um backup antigo sem aplicar no estoque atual', () {
    final backup = jsonEncode({
      'app': 'movimenta',
      'perfil': {'cliente': null},
      'estoque': {'produtos': [], 'historico': [], 'fornecedores': []},
    });
    expect(BackupService.testar(backup).produtos, 0);
    expect(
      () => BackupService.testar('{"app":"stokio"}'),
      throwsA(isA<TypeError>()),
    );
  });
}
