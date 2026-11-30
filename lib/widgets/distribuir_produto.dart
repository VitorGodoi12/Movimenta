import 'package:stokio/widgets/resumo_destaque.dart';
import 'package:stokio/widgets/conferir_foto.dart';
import 'package:stokio/models/foto_cadastro.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stokio/models/distribuicao_produto.dart';
import 'package:stokio/models/posicao_produto.dart';
import 'package:stokio/services/estoque_service.dart';
import 'package:stokio/utils/formatadores.dart';
import 'package:stokio/widgets/campo_data.dart';

class DistribuirProduto extends StatelessWidget {
  const DistribuirProduto({
    super.key,
    required this.distribuicao,
    required this.saldos,
    required this.atualizar,
    this.mercadoCompartilhado = false,
    this.validadeSugerida,
    this.locaisMercado = const {},
  });

  final DistribuicaoProduto distribuicao;
  final Map<bool, int> saldos;
  final VoidCallback atualizar;
  final bool mercadoCompartilhado;
  final DateTime? validadeSugerida;
  final Map<bool, List<String>> locaisMercado;

  String _area(bool loja) => loja ? 'Loja' : 'Estoque';

  Future<void> _editar(
    BuildContext context, {
    required bool validade,
    bool? area,
    PosicaoProduto? existente,
    bool retirar = false,
    DateTime? sugestao,
  }) async {
    final areas = saldos.keys.toList();
    if (areas.isEmpty) return;
    var loja = existente?.loja ?? area ?? areas.first;
    String? origem = existente?.local;
    var destino = '';
    var data = existente?.validade ?? sugestao;
    var quantidade = existente?.quantidade ?? 0;
    var revisaoQuantidade = 0;
    final form = GlobalKey<FormState>();
    final corrigir = existente != null && validade;
    var quantidadeManual = false;
    int disponivel() =>
        existente?.quantidade ??
        distribuicao.disponivel((
          loja: loja,
          local: origem,
        ), semValidade: validade);
    void sugerir() {
      quantidade = disponivel();
      revisaoQuantidade++;
    }

    sugerir();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogo) => StatefulBuilder(
        builder: (context, setState) {
          final locais = {
            for (final p in distribuicao.posicoes)
              if (p.loja == loja && p.local != null) p.local!,
          }.toList()..sort();
          final conhecidas = {
            if (!mercadoCompartilhado) ...estoque.tagsDe(loja),
            ...locais,
            ...?locaisMercado[loja],
          }.toList()..sort();
          return AlertDialog(
            scrollable: true,
            title: Text(
              retirar
                  ? 'Retirar da posição'
                  : validade
                  ? corrigir
                        ? 'Corrigir validade'
                        : 'Adicionar validade'
                  : 'Mover para localização',
            ),
            content: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (area == null && existente == null && areas.length > 1)
                    DropdownButtonFormField<bool>(
                      initialValue: loja,
                      decoration: const InputDecoration(labelText: 'Destino'),
                      items: [
                        for (final a in areas)
                          DropdownMenuItem(value: a, child: Text(_area(a))),
                      ],
                      onChanged: (v) => setState(() {
                        loja = v!;
                        origem = null;
                        quantidadeManual = false;
                        sugerir();
                      }),
                    ),
                  if (existente == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(loja),
                        initialValue: origem ?? '',
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: validade ? 'Localização' : 'Origem',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Sem localização'),
                          ),
                          for (final local in locais)
                            DropdownMenuItem(value: local, child: Text(local)),
                        ],
                        onChanged: (v) => setState(() {
                          origem = v == '' ? null : v;
                          if (!quantidadeManual) sugerir();
                        }),
                      ),
                    ),
                  if (!validade && !retirar)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Autocomplete<String>(
                        optionsBuilder: (v) => conhecidas.where(
                          (nome) =>
                              nome.toLowerCase().contains(v.text.toLowerCase()),
                        ),
                        onSelected: (v) => destino = v,
                        fieldViewBuilder: (context, controle, foco, _) =>
                            TextFormField(
                              controller: controle,
                              focusNode: foco,
                              textCapitalization: TextCapitalization.sentences,
                              maxLength: 48,
                              decoration: const InputDecoration(
                                labelText: 'Localização de destino',
                                hintText: 'Geladeira',
                              ),
                              onChanged: (v) => destino = v.trim(),
                              validator: (_) => destino == (origem ?? '')
                                  ? 'Escolha uma localização diferente.'
                                  : null,
                            ),
                      ),
                    ),
                  if (validade && !corrigir) ...[
                    ResumoDestaque(
                      rotulo: 'Disponíveis para vincular',
                      valor: '${disponivel()} un.',
                      detalhe:
                          '${_area(loja)} · ${origem ?? 'Sem localização'}',
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (validade)
                    CampoData(
                      rotulo: 'Data de validade',
                      valor: data,
                      aoMudar: (d) => data = d,
                      obrigatorio: true,
                      aoFotografar: () async {
                        final lida = await conferirFoto<DataLida>(
                          context,
                          tipo: 'validade',
                          interpretar: (foto) => foto.validades,
                          rotulo: (v) => v.trecho,
                        );
                        if (lida != null && context.mounted)
                          setState(() => data = lida.data);
                      },
                    ),
                  if (!corrigir)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextFormField(
                        key: ValueKey(revisaoQuantidade),
                        initialValue: quantidade == 0
                            ? ''
                            : quantidade.toString(),
                        decoration: InputDecoration(
                          labelText: 'Quantidade',
                          helperText: 'Disponíveis: ${disponivel()}',
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        onChanged: (v) {
                          quantidade = int.tryParse(v) ?? 0;
                          quantidadeManual = true;
                        },
                        validator: (_) => quantidade <= 0
                            ? 'Informe a quantidade.'
                            : quantidade > disponivel()
                            ? 'Excede em ${quantidade - disponivel()} unidades.'
                            : null,
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogo, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  if (form.currentState!.validate())
                    Navigator.pop(dialogo, true);
                },
                child: const Text('Aplicar'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true || !context.mounted) return;
    final endereco = (loja: loja, local: origem);
    if (corrigir) {
      distribuicao.corrigirValidade(existente, data);
    } else if (retirar) {
      distribuicao.retirarDaPosicao(existente!, quantidade);
    } else if (validade) {
      distribuicao.datar(endereco, data!, quantidade);
    } else {
      final tag = destino.trim();
      distribuicao.mover(endereco, tag.isEmpty ? null : tag, quantidade);
    }
    atualizar();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final MapEntry(key: loja, value: saldo) in saldos.entries) ...[
        Text(_area(loja), style: Theme.of(context).textTheme.titleMedium),
        Builder(
          builder: (context) {
            final distribuidas = distribuicao.total(loja, comLocal: true);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LinearProgressIndicator(
                    value: saldo > 0
                        ? (distribuidas / saldo).clamp(0, 1).toDouble()
                        : 0,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                    semanticsLabel: 'Distribuição de unidades',
                  ),
                  const SizedBox(height: 6),
                  Text('$distribuidas de $saldo unidades distribuídas'),
                ],
              ),
            );
          },
        ),
        Text(
          'Sem localização definida: ${distribuicao.disponivel((loja: loja, local: null))}',
        ),
        if (distribuicao.total(loja) > saldo)
          Text(
            'Retire ${distribuicao.total(loja) - saldo} unidades das posições abaixo.',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        OutlinedButton.icon(
          onPressed: distribuicao.total(loja) == 0
              ? null
              : () => _editar(context, validade: false, area: loja),
          icon: const Icon(Icons.place_outlined),
          label: const Text('Mover para localização'),
        ),
        const SizedBox(height: 8),
      ],
      for (final p in distribuicao.posicoes)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${p.local ?? 'Sem localização'} · ${p.quantidade} un.'),
          subtitle: Text(
            '${_area(p.loja)} · ${p.validade == null ? 'Sem validade' : formatarData(p.validade!)}',
          ),
          trailing: PopupMenuButton<String>(
            tooltip: 'Editar posição',
            onSelected: (acao) {
              switch (acao) {
                case 'corrigir':
                  _editar(context, validade: true, existente: p);
                case 'remover':
                  distribuicao.corrigirValidade(p, null);
                  atualizar();
                case 'retirar':
                  _editar(
                    context,
                    validade: false,
                    existente: p,
                    retirar: true,
                  );
              }
            },
            itemBuilder: (_) => [
              if (p.validade != null)
                const PopupMenuItem(
                  value: 'corrigir',
                  child: Text('Corrigir validade'),
                ),
              if (p.validade != null)
                const PopupMenuItem(
                  value: 'remover',
                  child: Text('Remover validade'),
                ),
              if (distribuicao.total(p.loja) > (saldos[p.loja] ?? 0))
                const PopupMenuItem(
                  value: 'retirar',
                  child: Text('Retirar unidades'),
                ),
              if (p.validade == null &&
                  distribuicao.total(p.loja) <= (saldos[p.loja] ?? 0))
                const PopupMenuItem(
                  value: 'atribuir',
                  child: Text('Use Adicionar validade'),
                  enabled: false,
                ),
            ],
          ),
        ),
      OutlinedButton.icon(
        onPressed: distribuicao.posicoes.any((p) => p.validade == null)
            ? () => _editar(context, validade: true, sugestao: validadeSugerida)
            : null,
        icon: const Icon(Icons.event_outlined),
        label: const Text('Adicionar validade'),
      ),
    ],
  );
}
