import 'package:stokio/services/atividade_mercado.dart';

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:stokio/services/mercado_firebase.dart';
import 'package:stokio/utils/codigo_produto.dart';

class MercadoSpark {
  static FirebaseFirestore get _db => MercadoFirebase.banco;
  static FieldValue get _agora => FieldValue.serverTimestamp();

  static Future<dynamic> executar(
    String operacao,
    Map<String, dynamic> dados,
  ) async {
    final conta = MercadoFirebase.auth.currentUser;
    if (conta == null || !conta.emailVerified) {
      throw StateError('Confirme seu e-mail para continuar.');
    }
    final uid = conta.uid;
    final membro = MercadoFirebase.usuario(uid);
    final pessoa = {
      'nome': dados['nome'],
      'telefone': (dados['telefone'] as String? ?? '').replaceAll(
        RegExp(r'\D'),
        '',
      ),
      'email': conta.email,
    };
    switch (operacao) {
      case 'criarMercado':
        final mercado = MercadoFirebase.mercado(uid);
        final rng = Random.secure();
        final codigo =
            'MKT-' +
            List.generate(
              16,
              (_) => rng.nextInt(16).toRadixString(16),
            ).join().toUpperCase();
        return _db.runTransaction((tx) async {
          final existente = await tx.get(membro);
          if (existente.exists) {
            if (existente.data()?['mercadoId'] != uid)
              throw StateError('Já há um vínculo.');
            return {'codigo': (await tx.get(mercado)).data()?['codigoConvite']};
          }
          final convite = _db.collection('convites').doc(codigo);
          if ((await tx.get(convite)).exists)
            throw StateError('Tente gerar outro código.');
          tx.set(mercado, {
            'nome': dados['mercado'],
            'endereco': dados['endereco'],
            'emailContato': dados['emailContato'] ?? conta.email,
            'codigoConvite': codigo,
            'criadoPor': uid,
            'criadoEm': _agora,
          });
          tx.set(convite, {'mercadoId': uid, 'nome': dados['mercado']});
          tx.set(membro, {
            ...pessoa,
            'mercadoId': uid,
            'cargo': 'dono',
            'status': 'ativo',
          });
          return {'codigo': codigo};
        });
      case 'buscarMercado':
      case 'solicitarAcesso':
        final codigo = (dados['codigo'] as String? ?? '').trim().toUpperCase();
        if (!RegExp(r'^MKT-[A-F0-9]{16}$').hasMatch(codigo)) return null;
        final convite = _db.collection('convites').doc(codigo);
        if (operacao == 'buscarMercado') {
          final info = (await convite.get(
            const GetOptions(source: Source.server),
          )).data();
          return info == null ? null : {'nome': info['nome']};
        }
        return _db.runTransaction((tx) async {
          final info = (await tx.get(convite)).data();
          final atual = (await tx.get(membro)).data();
          if (info == null || info['nome'] != dados['nomeConfirmado'])
            throw StateError('Convite indisponível.');
          if (atual?['mercadoId'] == info['mercadoId'] &&
              atual?['status'] == 'pendente')
            return;
          tx.set(membro, {
            ...pessoa,
            'mercadoId': info['mercadoId'],
            'codigoConvite': codigo,
            'cargo': 'funcionario',
            'status': 'pendente',
          });
        });
      case 'alterarEquipe':
        final alvo = MercadoFirebase.usuario(dados['uid'] as String);
        return _db.runTransaction((tx) async {
          final atual = (await tx.get(alvo)).data();
          final autor = (await tx.get(membro)).data()!;
          final cargo = dados['cargo'];
          if (atual == null) throw StateError('Vínculo indisponível.');
          final mudanca = switch (dados['acao']) {
            'aprovar' when atual['status'] == 'pendente' => {
              'status': 'ativo',
              'cargo': cargo,
            },
            'recusar' when atual['status'] == 'pendente' => {
              'status': 'recusado',
              'cargo': 'funcionario',
            },
            'cargo' when atual['status'] == 'ativo' => {'cargo': cargo},
            'remover' when atual['status'] == 'ativo' => {
              'status': 'removido',
              'cargo': 'funcionario',
            },
            _ => throw StateError('Ação indisponível.'),
          };
          tx.update(alvo, mudanca);
          if (autor['cargo'] == 'gerente') {
            final atividade = AtividadeMercado(atual['mercadoId'] as String);
            final rotulo = switch (dados['acao']) {
              'aprovar' => 'Aprovou',
              'recusar' => 'Recusou',
              'cargo' => 'Alterou o cargo de',
              _ => 'Removeu',
            };
            tx.set(
              atividade.registros.doc(),
              atividade.dados(
                autor,
                'equipe',
                '$rotulo ${atual['nome']}'
                    '${cargo == null ? '' : ' · $cargo'}',
                alvo.id,
              ),
            );
          }
        });
      case 'confirmarEntrada':
        return _entrada(uid, dados);
      case 'corrigirSaldo':
        return _ajuste(uid, dados);
      default:
        throw UnsupportedError('Operação indisponível no plano gratuito.');
    }
  }

  static Future<void> _entrada(String uid, Map<String, dynamic> dados) async {
    final mercado = MercadoFirebase.mercado(dados['mercadoId'] as String);
    final entradaId = dados['entradaId'] as String;
    final entrada = mercado.collection('entradas').doc(entradaId);
    final codigo = dados['codigoBarras'] as String? ?? '';
    final chave = chaveCodigoProduto(codigo);
    final produto = mercado
        .collection('produtos')
        .doc(chave.isEmpty ? 'manual_$entradaId' : 'cod_$chave');
    final lotes = (dados['lotes'] as List).cast<Map>();
    if (lotes.isEmpty || lotes.length > 50)
      throw StateError('Confira os lotes.');
    await _db.runTransaction((tx) async {
      if ((await tx.get(entrada)).exists) return;
      final atual = (await tx.get(produto)).data();
      final soma = lotes.fold<int>(
        0,
        (q, lote) => q + (lote['quantidade'] as int),
      );
      tx.set(produto, {
        'nome': (dados['nome'] as String).toUpperCase(),
        'categoria': dados['categoria'],
        'unidade': dados['unidade'],
        'preco': dados['preco'],
        'codigoBarras': codigo,
        'corredorId': dados['corredorId'] ?? '',
        'quantidade': (atual?['quantidade'] as int? ?? 0) + soma,
        'naLoja':
            atual?['naLoja'] == true ||
            lotes.any((l) => l['destino'] == 'loja'),
        'adicionadoPor': atual?['adicionadoPor'] ?? uid,
        'atualizadoEm': _agora,
      });
      final locais = <(String, String)>{};
      for (final lote in lotes) {
        if (lote['local'] case final String local when local.isNotEmpty) {
          locais.add((lote['destino'] as String, local));
        }
      }
      for (final (destino, local) in locais) {
        final chave = '${destino}_${Uri.encodeComponent(local)}';
        tx.set(mercado.collection('localizacoes').doc(chave), {
          'nome': local,
          'destino': destino,
        });
      }
      for (final (i, lote) in lotes.indexed) {
        final data = DateTime.tryParse(lote['validade'] as String? ?? '');
        tx.set(produto.collection('lotes').doc('${entradaId}_$i'), {
          'quantidade': lote['quantidade'],
          'destino': lote['destino'],
          'validade': data == null ? null : Timestamp.fromDate(data),
          'local': lote['local'],
          'corredorId': dados['corredorId'] ?? '',
          'adicionadoPor': uid,
          'atualizadoEm': _agora,
        });
      }
      tx.set(entrada, {
        'produtoId': produto.id,
        'uid': uid,
        'criadoEm': _agora,
      });
    });
  }

  static Future<void> _ajuste(String uid, Map<String, dynamic> dados) async {
    final mercado = MercadoFirebase.mercado(dados['mercadoId'] as String);
    final produto = mercado
        .collection('produtos')
        .doc(dados['produtoId'] as String);
    final ajuste = produto
        .collection('ajustes')
        .doc(dados['ajusteId'] as String);
    final destino = dados['destino'];
    final lotes = produto.collection('lotes');
    final ficha = (await produto.get(const GetOptions(source: Source.server)))
        .data()!;
    final consulta = await lotes
        .where('destino', isEqualTo: destino)
        .get(const GetOptions(source: Source.server));
    final antes = consulta.docs.fold<int>(
      0,
      (q, p) => q + (p.data()['quantidade'] as int),
    );
    final novo = dados['novo'] as int;
    final delta = novo - antes;
    await _db.runTransaction((tx) async {
      if ((await tx.get(ajuste)).exists) return;
      final atual = (await tx.get(produto)).data()!;
      final responsavel = (await tx.get(MercadoFirebase.usuario(uid)))
          .data()?['nome'];
      if (antes != dados['anterior'] ||
          atual['atualizadoEm'] != ficha['atualizadoEm']) {
        throw StateError(
          'O saldo mudou. Confira o valor atualizado e tente novamente.',
        );
      }
      if (delta == 0) return;
      if (delta < 0) {
        for (final p in consulta.docs) {
          final atualLote = (await tx.get(p.reference)).data();
          if (atualLote == null ||
              atualLote['atualizadoEm'] != p.data()['atualizadoEm']) {
            throw StateError(
              'O lote mudou. Revise o saldo antes de confirmar.',
            );
          }
        }
      }
      if (delta > 0) {
        tx.set(lotes.doc(), {
          'destino': destino,
          'quantidade': delta,
          'local': null,
          'validade': null,
          'adicionadoPor': uid,
          'atualizadoEm': _agora,
        });
      } else {
        final escolhido = dados['loteId'];
        var falta = -delta;
        for (final p in consulta.docs) {
          final l = p.data();
          if (escolhido == null
              ? l['local'] != null || l['validade'] != null
              : p.id != escolhido)
            continue;
          final q = l['quantidade'] as int;
          final retirar = min(q, falta);
          if (retirar == q) {
            tx.delete(p.reference);
          } else {
            tx.update(p.reference, {
              'quantidade': q - retirar,
              'atualizadoEm': _agora,
            });
          }
          falta -= retirar;
          if (falta == 0) break;
        }
        if (falta != 0)
          throw StateError('A posição selecionada tem saldo insuficiente.');
      }
      tx.update(produto, {
        'quantidade': (atual['quantidade'] as int) + delta,
        if (destino == 'loja') 'naLoja': novo > 0,
        'atualizadoEm': _agora,
      });
      tx.set(ajuste, {
        'uid': uid,
        'responsavel': responsavel,
        'destino': destino,
        'anterior': antes,
        'novo': novo,
        'delta': delta,
        'loteId': dados['loteId'],
        'data': _agora,
      });
    });
  }
}
