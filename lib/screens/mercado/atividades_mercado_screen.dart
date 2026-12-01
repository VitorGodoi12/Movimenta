import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:stokio/services/atividade_mercado.dart';
import 'package:stokio/utils/formatadores.dart';

class AtividadesMercadoScreen extends StatelessWidget {
  const AtividadesMercadoScreen({
    super.key,
    required this.mercadoId,
    required this.cargo,
  });
  final String mercadoId;
  final String cargo;

  @override
  Widget build(BuildContext context) {
    final atividade = AtividadeMercado(mercadoId);
    final cargos = ['funcionario', if (cargo == 'dono') 'gerente'];
    return DefaultTabController(
      length: cargos.length,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Atividades da equipe'),
          bottom: cargos.length == 1
              ? null
              : const TabBar(
                  tabs: [
                    Tab(text: 'Funcionários'),
                    Tab(text: 'Gerentes'),
                  ],
                ),
        ),
        body: TabBarView(
          children: [
            for (final papel in cargos)
              _ListaAtividades(stream: atividade.consulta(papel).snapshots()),
          ],
        ),
      ),
    );
  }
}

class _ListaAtividades extends StatelessWidget {
  const _ListaAtividades({required this.stream});
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: stream,
    builder: (context, estado) {
      if (estado.hasError) {
        return const Center(
          child: Text('Atividades indisponíveis. Confira a conexão.'),
        );
      }
      final documentos = estado.data?.docs;
      if (documentos == null)
        return const Center(child: CircularProgressIndicator());
      if (documentos.isEmpty)
        return const Center(child: Text('Nenhuma atividade registrada.'));
      return ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: documentos.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final d = documentos[i].data();
          final data = (d['data'] as Timestamp?)?.toDate().toLocal();
          return ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: Text(
              '${d['nome']} · ${AtividadeMercado.titulo(d['tipo'] as String)}',
            ),
            subtitle: Text(
              '${d['detalhe']}${data == null ? '' : '\n${formatarData(data)} às '
                        '${TimeOfDay.fromDateTime(data).format(context)}'}',
            ),
          );
        },
      );
    },
  );
}
