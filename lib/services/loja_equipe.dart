import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:stokio/services/atividade_mercado.dart';
import 'package:stokio/services/mercado_firebase.dart';
import 'package:stokio/utils/codigo_produto.dart';
import 'package:stokio/utils/formatadores.dart';

class LojaEquipe {
  LojaEquipe(String mercadoId) : atividade = AtividadeMercado(mercadoId);
  final AtividadeMercado atividade;

  Future<void> adicionar({
    required String nome,
    required String categoria,
    required String codigo,
    required double preco,
    required int quantidade,
    DateTime? validade,
  }) async {
    final membro = await atividade.membroAtual();
    final uid = MercadoFirebase.auth.currentUser!.uid;
    final produtos = atividade.mercado.collection('produtos');
    final evento = atividade.registros.doc();
    DocMercado produto = codigo.isEmpty
        ? produtos.doc()
        : produtos.doc('cod_${chaveCodigoProduto(codigo)}');
    if (codigo.isNotEmpty) {
      final encontrados = await produtos
          .where('codigoBarras', isEqualTo: codigo)
          .where('naLoja', isEqualTo: true)
          .limit(1)
          .get();
      produto = encontrados.docs.firstOrNull?.reference ?? produto;
    }
    await atividade.mercado.firestore.runTransaction((tx) async {
      final antes = (await tx.get(produto)).data();
      final nomeFicha = antes?['nome'] as String? ?? nome;
      final apresentacao = antes == null
          ? nomeFicha
          : '$nomeFicha (produto existente)';
      final agora = FieldValue.serverTimestamp();
      final alteracao = {
        'quantidade': (antes?['quantidade'] as int? ?? 0) + quantidade,
        'preco': preco,
        'naLoja': true,
        'atualizadoEm': agora,
        'atividadeId': evento.id,
      };
      if (antes == null) {
        tx.set(produto, {
          ...alteracao,
          'nome': nomeFicha,
          'categoria': categoria,
          'unidade': 'un',
          'codigoBarras': codigo,
          'corredorId': '',
          'adicionadoPor': uid,
        });
      } else {
        tx.update(produto, alteracao);
      }
      tx.set(produto.collection('lotes').doc(evento.id), {
        'quantidade': quantidade,
        'destino': 'loja',
        'validade': validade == null ? null : Timestamp.fromDate(validade),
        'local': null,
        'corredorId': '',
        'adicionadoPor': uid,
        'atualizadoEm': agora,
        'atividadeId': evento.id,
      });
      tx.set(
        evento,
        atividade.dados(
          membro,
          'produtoLoja',
          '$apresentacao · +$quantidade na Loja · ${formatarPreco(preco)}'
              '${validade == null ? '' : ' · vence ${formatarData(validade)}'}',
          produto.id,
        ),
      );
    });
  }

  Future<void> editarPreco(DocMercado produto, double preco) async {
    final membro = await atividade.membroAtual();
    final evento = atividade.registros.doc();
    await produto.firestore.runTransaction((tx) async {
      final ficha = (await tx.get(produto)).data()!;
      final antes = (ficha['preco'] as num).toDouble();
      if (antes == preco) return;
      tx.update(produto, {
        'preco': preco,
        'atividadeId': evento.id,
        'atualizadoEm': FieldValue.serverTimestamp(),
      });
      tx.set(
        evento,
        atividade.dados(
          membro,
          'precoLoja',
          '${ficha['nome']} · ${formatarPreco(antes)} → ${formatarPreco(preco)}',
          produto.id,
        ),
      );
    });
  }

  Future<void> editarValidade(
    DocMercado produto,
    DocMercado lote,
    DateTime? data,
  ) async {
    final membro = await atividade.membroAtual();
    final evento = atividade.registros.doc();
    await produto.firestore.runTransaction((tx) async {
      final ficha = (await tx.get(produto)).data()!;
      final loteAtual = (await tx.get(lote)).data()!;
      final antes = (loteAtual['validade'] as Timestamp?)?.toDate();
      if (antes == data) return;
      final agora = FieldValue.serverTimestamp();
      tx.update(lote, {
        'validade': data == null ? null : Timestamp.fromDate(data),
        'atividadeId': evento.id,
        'atualizadoEm': agora,
      });
      tx.update(produto, {'atividadeId': evento.id, 'atualizadoEm': agora});
      tx.set(
        evento,
        atividade.dados(
          membro,
          'validadeLoja',
          '${ficha['nome']} · ${antes == null ? 'sem data' : formatarData(antes)} → '
              '${data == null ? 'sem data' : formatarData(data)}',
          produto.id,
          loteId: lote.id,
        ),
      );
    });
  }
}
