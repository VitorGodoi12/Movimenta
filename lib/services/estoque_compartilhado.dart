import 'dart:convert';

import 'package:stokio/services/atividade_mercado.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:stokio/models/movimentacao.dart';
import 'package:stokio/models/posicao_produto.dart';
import 'package:stokio/models/produto.dart';

typedef DadosMercado = Map<String, dynamic>;
typedef _Doc = DocumentSnapshot<DadosMercado>;

/// Reusa as fichas e lotes existentes. Custos e histórico ficam em coleções
/// administrativas, pois funcionários têm acesso às fichas da Loja.
class EstoqueCompartilhado {
  EstoqueCompartilhado(this.mercado, this.uid, this.responsavel);

  final DocumentReference<DadosMercado> mercado;
  final String uid;
  final String responsavel;
  static const _servidor = GetOptions(source: Source.server);

  CollectionReference<DadosMercado> get produtos =>
      mercado.collection('produtos');
  DocumentReference<DadosMercado> get revisao =>
      mercado.collection('gestao').doc('estoque');

  Map<String, _Doc> _fichas = {};
  Map<String, List<_Doc>> _lotes = {};
  Object? _versao;
  bool _consultaPreparada = false;
  DadosMercado? _base;
  List<DadosMercado> _legado = [];

  Future<DadosMercado> carregar() async {
    // A revisão cerca a leitura de vários documentos. Se outra operação
    // unificada atravessou a leitura, repetimos com a fotografia mais nova.
    for (var tentativa = 0; tentativa < 3; tentativa++) {
      final antes = await revisao.get(_servidor);
      final fichas = (await produtos.get(_servidor)).docs;
      final extras = await mercado.collection('fichasGestao').get(_servidor);
      final fornecedores = await mercado
          .collection('fornecedores')
          .get(_servidor);
      final locais = await mercado.collection('localizacoes').get(_servidor);
      final movimentos = await mercado
          .collection('movimentos')
          .orderBy('dados.data', descending: true)
          .limit(1000)
          .get(_servidor);
      final corredores = await mercado.collection('corredores').get(_servidor);
      final nomeCorredor = {
        for (final c in corredores.docs) c.id: c.data()['nome'] as String?,
      };
      final porProduto = {for (final f in extras.docs) f.id: f.data()};
      final lotes = <String, List<_Doc>>{};
      final lista = <DadosMercado>[];
      final legado = <DadosMercado>[];
      for (var inicio = 0; inicio < fichas.length; inicio += 12) {
        await Future.wait(
          fichas.skip(inicio).take(12).map((ficha) async {
            final lotesProduto =
                (await ficha.reference.collection('lotes').get(_servidor)).docs;
            lotes[ficha.id] = lotesProduto;
            final f = ficha.data();
            final extras = porProduto[ficha.id];
            final posicoes = [
              for (final doc in lotesProduto)
                PosicaoProduto(
                  loja: doc.data()['destino'] == 'loja',
                  quantidade: (doc.data()['quantidade'] as num).toInt(),
                  validade: (doc.data()['validade'] as Timestamp?)?.toDate(),
                  local:
                      doc.data()['local'] as String? ??
                      nomeCorredor[doc.data()['corredorId']],
                ),
            ];
            final total = (f['quantidade'] as num?)?.toInt() ?? 0;
            final codigo = f['codigoBarras'] as String?;
            final produto = Produto(
              id: ficha.id,
              nome: f['nome'] as String,
              categoria: f['categoria'] as String? ?? 'Outros',
              unidade: f['unidade'] as String? ?? 'un',
              preco: (f['preco'] as num?)?.toDouble() ?? 0,
              custo: (extras?['custo'] as num?)?.toDouble() ?? 0,
              minimo: (extras?['minimo'] as num?)?.toInt() ?? 0,
              unidadesPorCaixa:
                  (extras?['unidadesPorCaixa'] as num?)?.toInt() ?? 0,
              unidadesPorFardo:
                  (extras?['unidadesPorFardo'] as num?)?.toInt() ?? 0,
              fornecedorId: extras?['fornecedorId'] as String?,
              local:
                  extras?['local'] as String? ?? nomeCorredor[f['corredorId']],
              validadeSemContagem: DateTime.tryParse(
                extras?['validadeSemContagem'] as String? ?? '',
              ),
              quantidade: total,
              codigoBarras: codigo?.isEmpty == true ? null : codigo,
              naLoja: f['naLoja'] == true,
              posicoes: posicoes.isEmpty && total > 0 ? null : posicoes,
            );
            lista.add(produto.toJson());
            final ajustes = await ficha.reference
                .collection('ajustes')
                .get(_servidor);
            for (final ajuste in ajustes.docs) {
              final d = ajuste.data();
              final delta = (d['delta'] as num).toInt();
              legado.add(
                Movimentacao(
                  id: 'ajuste_${ficha.id}_${ajuste.id}',
                  produtoId: ficha.id,
                  produtoNome: produto.nome,
                  tipo: TipoMovimento.ajuste,
                  delta: delta,
                  deltaLoja: d['destino'] == 'loja' ? delta : 0,
                  data: (d['data'] as Timestamp).toDate(),
                  responsavel: d['responsavel'] as String?,
                ).toJson(),
              );
            }
          }),
        );
      }
      final depois = await revisao.get(_servidor);
      if (antes.data()?['versao'] != depois.data()?['versao']) continue;
      final historico =
          [
            ...movimentos.docs.map((d) => d.data()['dados'] as DadosMercado),
            ...legado,
          ]..sort(
            (a, b) =>
                DateTime.parse(b['data'] as String)
                    .compareTo(DateTime.parse(a['data'] as String)),
          );
      final tags = depois.data()?['localizacoes'] as DadosMercado?;
      final dados = <String, dynamic>{
        'produtos': lista,
        'historico': historico.take(1000).toList(),
        'fornecedores': fornecedores.docs.map((d) => d.data()).toList(),
        'localizacoes': {
          for (final destino in ['estoque', 'loja'])
            destino: {
              ...(tags?[destino] as List? ?? const []).whereType<String>(),
              ...locais.docs
                  .where((d) => d.data()['destino'] == destino)
                  .map((d) => d.data()['nome'] as String),
              ...nomeCorredor.values.whereType<String>(),
            }.toList(),
        },
      };
      _base = dados;
      _fichas = {for (final f in fichas) f.id: f};
      _lotes = lotes;
      _legado = legado;
      _versao = depois.data()?['versao'];
      if (!_consultaPreparada) await _prepararConsulta(lista);
      return dados;
    }
    throw StateError(
      'O mercado mudou durante a leitura. Atualize para tentar novamente.',
    );
  }

  DadosMercado? _consulta(DadosMercado ficha) {
    final p = Produto.fromJson(ficha);
    if (p.saldoEstoque == 0) return null;
    final posicoes = p.posicoesEditaveis();
    return {
      'nome': p.nome,
      'validades': {
        for (final lote in posicoes ?? const <PosicaoProduto>[])
          if (!lote.loja && lote.validade != null)
            lote.validade!.toIso8601String(),
      }.toList()..sort(),
    };
  }

  Future<void> _prepararConsulta(List<DadosMercado> fichas) async {
    final refs = mercado.collection('consultaEstoque');
    final atuais = await refs.get(_servidor);
    final publicados = {for (final doc in atuais.docs) doc.id: doc.data()};
    final alteracoes = {
      for (final ficha in fichas)
        if (_consulta(ficha) != null) ficha['id'] as String: _consulta(ficha)!,
    };
    final ids = {
      ...alteracoes.keys,
      ...publicados.keys,
    }.where((id) => jsonEncode(alteracoes[id]) != jsonEncode(publicados[id]));
    for (final id in ids) {
      await mercado.firestore.runTransaction((tx) async {
        final atual = await tx.get(revisao);
        final ficha = await tx.get(produtos.doc(id));
        if (atual.data()?['versao'] != _versao ||
            ficha.data()?['atualizadoEm'] !=
                _fichas[id]?.data()?['atualizadoEm'])
          return;
        final novo = alteracoes[id];
        if (novo == null) {
          tx.delete(refs.doc(id));
        } else {
          tx.set(refs.doc(id), novo);
        }
      });
    }
    _consultaPreparada = true;
  }

  Map<String, DadosMercado> _indice(DadosMercado dados, String tipo) => {
    for (final item in (dados[tipo] as List).cast<DadosMercado>())
      item['id'] as String: item,
  };

  Future<void> salvar(DadosMercado dados) async {
    final base = _base!;
    final fichas = _indice(dados, 'produtos');
    final anteriores = _indice(base, 'produtos');
    final alterados = {...fichas.keys, ...anteriores.keys}
        .where(
          (id) =>
              !mapEquals(fichas[id], anteriores[id]) &&
              jsonEncode(fichas[id]) != jsonEncode(anteriores[id]),
        )
        .toList();
    final fornecedores = _indice(dados, 'fornecedores');
    final anterioresFornecedores = _indice(base, 'fornecedores');
    final movimentos = _indice(dados, 'historico');
    final anterioresMovimentos = _indice(base, 'historico');
    final legado = _legado.map((m) => m['id']).toSet();
    final novosMovimentos = movimentos.keys
        .where(
          (id) => !anterioresMovimentos.containsKey(id) && !legado.contains(id),
        )
        .toList();
    final mudaramFornecedores =
        {...fornecedores.keys, ...anterioresFornecedores.keys}
            .where(
              (id) => !mapEquals(fornecedores[id], anterioresFornecedores[id]),
            )
            .toList();
    if (alterados.isEmpty &&
        novosMovimentos.isEmpty &&
        mudaramFornecedores.isEmpty &&
        jsonEncode(dados['localizacoes']) == jsonEncode(base['localizacoes']))
      return;

    final proxima = revisao.parent.doc().id;
    final fichaRefs = <String, DocumentReference<DadosMercado>>{
      for (final id in alterados) id: produtos.doc(id),
    };
    final posicoes = {
      for (final id in alterados)
        if (fichas[id] != null)
          id: Produto.fromJson(fichas[id]!).posicoesEditaveis(),
    };
    if (posicoes.values.any((p) => p == null)) {
      throw StateError(
        'Distribua o saldo e informe a localização de cada lote.',
      );
    }
    var operacoes = 2 + mudaramFornecedores.length + novosMovimentos.length;
    for (final id in alterados) {
      operacoes += 3 + (_lotes[id]?.length ?? 0) + (posicoes[id]?.length ?? 0);
    }
    if (operacoes > 450) {
      throw StateError(
        'Esta alteração tem muitos itens. Divida-a em operações menores.',
      );
    }

    final atividade = AtividadeMercado(mercado.id);
    final evento = atividade.registros.doc();
    final membro = await atividade.membroAtual();
    final descricoes = [
      for (final id in alterados.take(8))
        (fichas[id] ?? anteriores[id])!['nome'] as String,
    ];

    await mercado.firestore.runTransaction((tx) async {
      final atual = await tx.get(revisao);
      if (atual.data()?['versao'] != _versao) throw _conflito();
      for (final id in alterados) {
        final ficha = await tx.get(fichaRefs[id]!);
        if (ficha.exists != (_fichas[id]?.exists ?? false) ||
            ficha.data()?['atualizadoEm'] !=
                _fichas[id]?.data()?['atualizadoEm']) {
          throw _conflito();
        }
        for (final lote in _lotes[id] ?? const <_Doc>[]) {
          final atual = await tx.get(lote.reference);
          if (!atual.exists ||
              atual.data()?['atualizadoEm'] != lote.data()?['atualizadoEm']) {
            throw _conflito();
          }
        }
      }

      final agora = FieldValue.serverTimestamp();
      for (final id in alterados) {
        final ref = fichaRefs[id]!;
        final extras = mercado.collection('fichasGestao').doc(id);
        final f = fichas[id];
        final antiga = _fichas[id]?.data();
        if (f == null) {
          tx.delete(ref);
          tx.delete(extras);
        } else {
          tx.set(ref, {
            for (final c in [
              'nome',
              'categoria',
              'unidade',
              'preco',
              'quantidade',
              'naLoja',
            ])
              c: f[c],
            'codigoBarras': f['codigoBarras'] ?? '',
            'corredorId': antiga?['corredorId'] ?? '',
            'adicionadoPor': antiga?['adicionadoPor'] ?? uid,
            'atualizadoEm': agora,
          });
          tx.set(extras, {
            for (final c in [
              'custo',
              'minimo',
              'unidadesPorCaixa',
              'unidadesPorFardo',
              'fornecedorId',
              'local',
              'validadeSemContagem',
            ])
              c: f[c],
          });
        }
        final consulta = mercado.collection('consultaEstoque').doc(id);
        final resumo = f == null ? null : _consulta(f);
        if (resumo == null) {
          tx.delete(consulta);
        } else {
          tx.set(consulta, resumo);
        }
        final anteriores = [...?_lotes[id]];
        for (final p in posicoes[id] ?? const <PosicaoProduto>[]) {
          final destino = p.loja ? 'loja' : 'estoque';
          final i = anteriores.indexWhere((doc) {
            final d = doc.data()!;
            return d['destino'] == destino &&
                d['local'] == p.local &&
                (d['validade'] as Timestamp?)?.toDate() == p.validade;
          });
          if (i >= 0) {
            final lote = anteriores.removeAt(i);
            if (lote.data()!['quantidade'] != p.quantidade) {
              tx.update(lote.reference, {
                'quantidade': p.quantidade,
                'atualizadoEm': agora,
              });
            }
          } else {
            tx.set(ref.collection('lotes').doc(), {
              'quantidade': p.quantidade,
              'destino': destino,
              'local': p.local,
              'corredorId': antiga?['corredorId'] ?? '',
              'validade': p.validade == null
                  ? null
                  : Timestamp.fromDate(p.validade!),
              'adicionadoPor': uid,
              'atualizadoEm': agora,
            });
          }
        }
        for (final lote in anteriores) {
          tx.delete(lote.reference);
        }
      }
      for (final id in mudaramFornecedores) {
        final ref = mercado.collection('fornecedores').doc(id);
        final fornecedor = fornecedores[id];
        if (fornecedor == null) {
          tx.delete(ref);
        } else {
          tx.set(ref, fornecedor);
        }
      }
      for (final id in novosMovimentos) {
        tx.set(mercado.collection('movimentos').doc(id), {
          'uid': uid,
          'dados': {
            ...movimentos[id]!,
            'responsavel': movimentos[id]!['responsavel'] ?? responsavel,
          },
        });
      }
      if (membro['cargo'] == 'gerente') {
        final acoes = <String>{
          for (final id in novosMovimentos)
            switch (movimentos[id]!['tipo']) {
              'cadastro' => 'Cadastro',
              'entrada' => 'Entrada',
              'saida' => 'Saída',
              'transferencia' => 'Transferência',
              _ => 'Ajuste de saldo',
            },
          if (alterados.isNotEmpty && novosMovimentos.isEmpty)
            'Edição de produto',
          if (mudaramFornecedores.isNotEmpty) 'Fornecedores',
        };
        tx.set(
          evento,
          atividade.dados(
            membro,
            'estoque',
            '${acoes.isEmpty ? 'Localizações' : acoes.join(', ')}'
                '${descricoes.isEmpty ? '' : ' · ${descricoes.join(', ')}'}',
            'estoque',
          ),
        );
      }
      tx.set(revisao, {
        'versao': proxima,
        'localizacoes': dados['localizacoes'],
      });
    });
  }

  StateError _conflito() => StateError(
    'O estoque mudou em outro aparelho. Revise os dados atualizados e tente novamente.',
  );
}
