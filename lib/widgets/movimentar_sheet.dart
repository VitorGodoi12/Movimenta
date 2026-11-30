import 'package:stokio/widgets/resumo_destaque.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stokio/models/movimentacao.dart';
import 'package:stokio/models/produto.dart';
import 'package:stokio/screens/scanner/scanner_screen.dart';
import 'package:stokio/services/estoque_service.dart';
import 'package:stokio/theme/app_theme.dart';
import 'package:stokio/widgets/campo_data.dart';
import 'package:stokio/widgets/seletor_produto.dart';

/// Folha para registrar entrada, saída ou ajuste de contagem.
/// Se [produto] for informado, ele já vem escolhido.
Future<void> mostrarMovimentarSheet(
  BuildContext context, {
  Produto? produto,
  TipoMovimento tipo = TipoMovimento.entrada,
  String? motivo,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.cores.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _MovimentarSheet(
      produto: produto,
      tipoInicial: tipo,
      motivoInicial: motivo,
    ),
  );
}

class _MovimentarSheet extends StatefulWidget {
  const _MovimentarSheet({
    this.produto,
    required this.tipoInicial,
    this.motivoInicial,
  });

  final Produto? produto;
  final TipoMovimento tipoInicial;
  final String? motivoInicial;

  @override
  State<_MovimentarSheet> createState() => _MovimentarSheetState();
}

class _MovimentarSheetState extends State<_MovimentarSheet> {
  late TipoMovimento _tipo = widget.tipoInicial;
  late Produto? _produto = widget.produto;
  late String? _motivo =
      widget.motivoInicial ?? _motivoPadrao(widget.tipoInicial);
  DateTime? _validade;
  bool? _naLoja;
  String? _local;
  final _form = GlobalKey<FormState>();
  String _embalagem = 'un';
  final _quantidade = TextEditingController();
  String? _erro;

  String? _motivoPadrao(TipoMovimento t) => switch (t) {
    TipoMovimento.entrada => Motivos.compra,
    TipoMovimento.saida => Motivos.venda,
    _ => null,
  };

  List<String> get _motivos => switch (_tipo) {
    TipoMovimento.entrada => Motivos.entrada,
    TipoMovimento.saida => Motivos.saida,
    _ => const <String>[],
  };

  @override
  void dispose() {
    _quantidade.dispose();
    super.dispose();
  }

  Future<void> _buscarProduto() async {
    final produto = await selecionarProduto(context, estoque.produtos);
    if (!mounted || produto == null) return;
    _selecionar(produto);
  }

  void _selecionar(Produto produto) {
    setState(() {
      _produto = produto;
      _embalagem = 'un';
      _local = null;
      _erro = null;
    });
  }

  Future<void> _escanear() async {
    final codigo = await lerCodigo(context);
    if (codigo == null || !mounted) return;
    final p = estoque.porCodigo(codigo);
    if (p != null) {
      _selecionar(p);
    } else {
      setState(() => _erro = 'O código $codigo não está cadastrado.');
    }
  }

  void _confirmar() {
    if (_form.currentState?.validate() == false) return;
    final p = _produto;
    final digitada = int.tryParse(_quantidade.text.trim());
    final fator = _tipo == TipoMovimento.entrada && _embalagem != 'un'
        ? (_produto?.fatorEmbalagem(_embalagem) ?? 0)
        : 1;
    final qtd = digitada == null || fator <= 0 ? null : digitada * fator;
    final ajuste = _tipo == TipoMovimento.ajuste;

    if (p == null) {
      setState(() => _erro = 'Escolha um produto.');
      return;
    }
    if (qtd == null || (!ajuste && qtd <= 0)) {
      setState(
        () => _erro = ajuste
            ? 'Digite a quantidade contada.'
            : 'Digite uma quantidade maior que zero.',
      );
      return;
    }
    final saldoArea = switch (_naLoja) {
      true => p.saldoLoja,
      false => p.saldoEstoque,
      null => p.quantidade,
    };
    final saldo = _local == null
        ? saldoArea
        : (p.posicoes ?? [])
              .where(
                (posicao) => posicao.loja == _naLoja && posicao.local == _local,
              )
              .fold(0, (total, posicao) => total + posicao.quantidade);
    if (_tipo == TipoMovimento.saida && qtd > saldo) {
      setState(() => _erro = 'Só há $saldo ${p.unidade} no local selecionado.');
      return;
    }

    final mov = estoque.movimentar(
      p,
      _tipo,
      qtd,
      motivo: _motivo,
      validade: _tipo == TipoMovimento.entrada ? _validade : null,
      naLoja: ajuste ? null : _naLoja,
      local: ajuste ? null : _local,
    );

    final texto = mov == null
        ? 'A contagem já estava correta.'
        : switch (_tipo) {
            TipoMovimento.entrada =>
              'Entrada registrada: +$qtd ${p.unidade} de ${p.nome}.',
            TipoMovimento.saida =>
              'Saída registrada: -${-mov.delta} ${p.unidade} de ${p.nome}.',
            _ =>
              'Contagem ajustada: ${p.nome} agora tem ${p.quantidade} ${p.unidade}.',
          };

    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(texto),
          action: mov == null
              ? null
              : SnackBarAction(
                  label: 'Desfazer',
                  textColor: AppCores.roxo,
                  onPressed: () => estoque.desfazer(mov),
                ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final teclado = MediaQuery.of(context).viewInsets.bottom;
    final ajuste = _tipo == TipoMovimento.ajuste;

    final titulo = switch (_tipo) {
      TipoMovimento.entrada => 'Registrar entrada',
      TipoMovimento.saida => 'Registrar saída',
      _ => 'Ajustar contagem',
    };

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + teclado),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titulo,
              style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (_produto case final p?) ...[
              const SizedBox(height: 12),
              ResumoDestaque(
                rotulo: p.nome,
                valor: 'Loja ${p.saldoLoja} · Estoque ${p.saldoEstoque}',
                detalhe: '${p.quantidade} ${p.unidade} no total',
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<TipoMovimento>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: TipoMovimento.entrada,
                    label: Text('Entrada'),
                  ),
                  ButtonSegment(
                    value: TipoMovimento.saida,
                    label: Text('Saída'),
                  ),
                  ButtonSegment(
                    value: TipoMovimento.ajuste,
                    label: Text('Ajuste'),
                  ),
                ],
                selected: {_tipo},
                onSelectionChanged: (s) => setState(() {
                  _tipo = s.first;
                  _embalagem = 'un';
                  _motivo = _motivoPadrao(_tipo);
                  _erro = null;
                }),
              ),
            ),
            const SizedBox(height: 16),
            if (widget.produto != null)
              Text(
                widget.produto!.nome,
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _buscarProduto,
                      icon: const Icon(Icons.search),
                      label: Text(_produto?.nome ?? 'Buscar produto'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Escanear código de barras',
                    style: IconButton.styleFrom(
                      backgroundColor: AppCores.roxo,
                      foregroundColor: AppCores.preto,
                      minimumSize: const Size(52, 52),
                    ),
                    icon: const Icon(Icons.qr_code_scanner),
                    onPressed: _escanear,
                  ),
                ],
              ),
            if (_produto != null) ...[
              const SizedBox(height: 6),
              Text(
                'Estoque: ${_produto!.saldoEstoque} · Loja: ${_produto!.saldoLoja} ${_produto!.unidade}',
                style: t.bodySmall?.copyWith(
                  color: context.cores.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (_tipo == TipoMovimento.entrada &&
                _produto != null &&
                !_produto!.estoqueEmEmbalagem &&
                (_produto!.unidadesPorCaixa > 0 ||
                    _produto!.unidadesPorFardo > 0))
              DropdownButtonFormField<String>(
                key: ValueKey(_produto!.id),
                initialValue: _embalagem,
                decoration: const InputDecoration(
                  labelText: 'Embalagem da entrada',
                ),
                items: [
                  const DropdownMenuItem(value: 'un', child: Text('Unidade')),
                  if (_produto!.unidadesPorCaixa > 0)
                    DropdownMenuItem(
                      value: 'cx',
                      child: Text(
                        'Caixa · ${_produto!.unidadesPorCaixa} unidades',
                      ),
                    ),
                  if (_produto!.unidadesPorFardo > 0)
                    DropdownMenuItem(
                      value: 'fardo',
                      child: Text(
                        'Fardo · ${_produto!.unidadesPorFardo} unidades',
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _embalagem = v ?? 'un'),
              ),
            TextField(
              controller: _quantidade,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: ajuste ? 'Contagem real' : 'Quantidade',
                helperText: ajuste
                    ? 'Quantas unidades existem agora. O sistema corrige a diferença.'
                    : null,
                helperMaxLines: 2,
                suffixText: _embalagem == 'un' ? _produto?.unidade : _embalagem,
              ),
              onChanged: (_) => setState(() => _erro = null),
            ),
            if (_motivos.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Motivo',
                style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final m in _motivos)
                    ChoiceChip(
                      label: Text(m),
                      selected: _motivo == m,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _motivo = m),
                    ),
                ],
              ),
            ],
            if (!ajuste) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<bool?>(
                initialValue: _naLoja,
                decoration: const InputDecoration(
                  labelText: 'Área da movimentação',
                ),
                items: const [
                  DropdownMenuItem(value: null, child: Text('Automático')),
                  DropdownMenuItem(value: false, child: Text('Estoque')),
                  DropdownMenuItem(value: true, child: Text('Loja')),
                ],
                onChanged: (valor) => setState(() {
                  _naLoja = valor;
                  _local = null;
                }),
              ),
            ],
            if (!ajuste && _naLoja != null && _produto?.posicoes != null) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey((_produto!.id, _naLoja)),
                initialValue: _local ?? '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Localização'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Automática')),
                  for (final nome in _produto!.localizacoesEm(_naLoja))
                    if (_produto!.posicoes!.any(
                      (p) => p.loja == _naLoja && p.local == nome,
                    ))
                      DropdownMenuItem(value: nome, child: Text(nome)),
                ],
                onChanged: (v) => setState(() => _local = v == '' ? null : v),
              ),
            ],
            if (_tipo == TipoMovimento.entrada) ...[
              const SizedBox(height: 16),
              Form(
                key: _form,
                child: CampoData(
                  rotulo: 'Validade desta entrada (opcional)',
                  valor: _validade,
                  aoMudar: (d) => setState(() => _validade = d),
                ),
              ),
            ],
            if (_erro != null) ...[
              const SizedBox(height: 10),
              Text(
                _erro!,
                style: t.bodySmall?.copyWith(
                  color: AppCores.zerado,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: _confirmar, child: const Text('Confirmar')),
          ],
        ),
      ),
    );
  }
}
