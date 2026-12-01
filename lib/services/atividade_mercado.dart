import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:stokio/services/armazenamento.dart';
import 'package:stokio/services/mercado_firebase.dart';

typedef DocMercado = DocumentReference<Map<String, dynamic>>;

class AtividadeMercado {
  AtividadeMercado(String mercadoId)
    : mercado = MercadoFirebase.mercado(mercadoId);
  final DocMercado mercado;

  CollectionReference<Map<String, dynamic>> get registros =>
      mercado.collection('atividades');

  Map<String, dynamic> dados(
    Map<String, dynamic> membro,
    String tipo,
    String detalhe,
    String alvo, {
    String? loteId,
  }) => {
    'uid': MercadoFirebase.auth.currentUser!.uid,
    'nome': membro['nome'],
    'cargo': membro['cargo'],
    'tipo': tipo,
    'detalhe': detalhe.length > 450 ? detalhe.substring(0, 450) : detalhe,
    'alvo': alvo,
    if (loteId != null) 'loteId': loteId,
    'data': FieldValue.serverTimestamp(),
  };

  Future<Map<String, dynamic>> membroAtual() async =>
      (await MercadoFirebase.usuario(
        MercadoFirebase.auth.currentUser!.uid,
      ).get()).data()!;

  Query<Map<String, dynamic>> consulta(String cargo) => registros
      .where('cargo', isEqualTo: cargo)
      .orderBy('data', descending: true)
      .limit(40);

  static String titulo(String tipo) => switch (tipo) {
    'produtoLoja' => 'Entrada na loja',
    'precoLoja' => 'Preço na loja',
    'validadeLoja' => 'Validade na loja',
    'estoque' => 'Estoque e loja',
    'equipe' => 'Equipe do mercado',
    'corredor' => 'Corredores',
    _ => 'Atividade do mercado',
  };

  List<StreamSubscription<QuerySnapshot<Map<String, dynamic>>>> avisar(
    String cargo,
    String uid,
  ) => [
    for (final papel in ['funcionario', if (cargo == 'dono') 'gerente'])
      consulta(papel).snapshots(includeMetadataChanges: true).listen((
        snapshot,
      ) async {
        if (snapshot.metadata.isFromCache) return;
        final chave = 'movimenta_atividade_${mercado.id}_${uid}_$papel';
        final vistos = (Armazenamento.ler(chave) ?? '').split(',').toSet();
        final novos = snapshot.docs
            .where(
              (doc) =>
                  !doc.metadata.hasPendingWrites && !vistos.contains(doc.id),
            )
            .toList();
        if (novos.isEmpty) return;
        await Armazenamento.gravar(
          chave,
          {...novos.map((d) => d.id), ...vistos}.take(160).join(','),
        );
        if (MercadoFirebase.auth.currentUser?.uid != uid) return;
        final d = novos.first.data();
        try {
          await const MethodChannel('stokio/alertas')
              .invokeMethod<void>('atividade', {
                'titulo': novos.length == 1
                    ? titulo(d['tipo'] as String)
                    : '${novos.length} atividades no mercado',
                'texto': '${d['nome']}: ${d['detalhe']}',
              });
        } on PlatformException {
          // O registro continua disponível na central de atividades.
        } on MissingPluginException {
          // O aviso do sistema é emitido pelo Android.
        }
      }, onError: (Object _) {}),
  ];
}
