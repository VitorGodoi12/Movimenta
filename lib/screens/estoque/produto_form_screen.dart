import 'package:stokio/widgets/resumo_destaque.dart';
import 'package:stokio/services/mercado_firebase.dart';
import 'package:stokio/screens/estoque/produto_detalhe_screen.dart';
import 'package:stokio/widgets/seletor_produto.dart';
import 'package:stokio/utils/ditado_produto.dart';
import 'package:stokio/widgets/conferir_foto.dart';

import 'dart:convert';

import 'package:stokio/models/distribuicao_produto.dart';
import 'package:stokio/widgets/distribuir_produto.dart';
import 'package:stokio/utils/entrada_rapida.dart';
import 'package:stokio/models/entrada_mercado.dart';
import 'package:stokio/models/foto_cadastro.dart';
import 'package:stokio/screens/estoque/catalogo_produtos_screen.dart';
import 'package:stokio/utils/formatadores.dart';
import 'package:stokio/widgets/cartao_painel.dart';
import 'package:stokio/utils/codigo_produto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stokio/models/produto.dart';
import 'package:stokio/screens/scanner/scanner_screen.dart';
import 'package:stokio/services/estoque_service.dart';
import 'package:stokio/services/catalogo_local.dart';
import 'package:stokio/services/open_food_facts_web.dart'
    if (dart.library.io) 'package:stokio/services/open_food_facts.dart';
import 'package:stokio/services/categorias_mercado.dart';
import 'package:stokio/theme/app_theme.dart';
import 'package:stokio/widgets/buscar_catalogo.dart';

typedef ProdutoDoMercado = ({
  String nome,
  String categoria,
  double preco,
  String unidade,
});

/// Cadastro e edição de produto.
/// Na edição a quantidade não aparece: ela muda por entradas, saídas e ajustes.
class ProdutoFormScreen extends StatefulWidget {
  const ProdutoFormScreen({
    super.key,
    this.produto,
    this.confirmarMercado,
    this.buscarProdutoMercado,
    this.locaisMercado = const {},
    this.codigoInicial,
    this.vincularProduto,
    this.lojaInicial = false,
  });

  final bool lojaInicial;
  final Map<bool, List<String>> locaisMercado;
  final Produto? produto;
  final Future<ProdutoDoMercado?> Function(String)? buscarProdutoMercado;
  final Future<bool> Function(EntradaMercado)? confirmarMercado;

  /// Código lido pelo scanner para preencher o formulário.
  final String? codigoInicial;
  final Future<Produto?> Function(BuildContext)? vincularProduto;

  @override
  State<ProdutoFormScreen> createState() => _ProdutoFormScreenState();
}

class _ProdutoFormScreenState extends State<ProdutoFormScreen> {
  final _chave = GlobalKey<FormState>();
  ProdutoCatalogo? _sugestaoCatalogo;
  String? _marcaCatalogo;
  String? _mensagemConsulta;
  bool _buscandoCatalogo = false;
  String _fonteCatalogo = 'Catálogo local';
  int _consultaCatalogo = 0;
  bool _lendoFoto = false;
  bool _salvandoFicha = false;
  bool _publicarCatalogo = false;
  String? _codigoConsultado;
  String? _nomeAutomatico;
  String? _categoriaAutomatica;
  String? _precoAutomatico;
  String? _custoAutomatico;
  String? _minimoAutomatico;
  String? _unidadeAutomatica;

  @override
  void initState() {
    super.initState();
    _sincronizarDistribuicao();
    _lotesOriginais = _estadoLotes(widget.produto);
    _lojaAnterior = widget.produto?.saldoLoja ?? 0;
    _estoqueAnterior = widget.produto?.saldoEstoque ?? 0;
    _rascunhoInicial = _estadoRascunho();
    for (final campo in _controles) {
      campo.addListener(_revisarRascunho);
    }
    if (widget.produto == null && _codigo.text.isNotEmpty) {
      _consultarCatalogo(_codigo.text, online: true);
    }
  }

  bool get _podeBuscarOnline =>
      OpenFoodFacts.disponivel &&
      !_editando &&
      eGtin(_codigo.text.trim()) &&
      (widget.confirmarMercado != null ||
          estoque.porCodigo(_codigo.text) == null);

  void _preencherAutomaticamente(ProdutoCatalogo produto) {
    if (_nome.text.trim().isEmpty) {
      _nomeAutomatico = CatalogoLocal.formatarNome(produto.nome);
      _nome.text = _nomeAutomatico!;
    }
    if (_categoria.text.trim().isEmpty) {
      _categoriaAutomatica = produto.categoria;
      _categoria.text = _categoriaAutomatica!;
    }
  }

  Future<void> _consultarCatalogo(String codigo, {bool online = false}) async {
    if (_editando) return;
    codigo = codigo.trim();
    final consulta = ++_consultaCatalogo;
    final gtin = eGtin(codigo);
    final buscarOnline =
        online &&
        OpenFoodFacts.disponivel &&
        gtin &&
        (widget.confirmarMercado != null || estoque.porCodigo(codigo) == null);
    setState(() {
      if (_codigoConsultado != codigo) {
        if (_nome.text == _nomeAutomatico) _nome.clear();
        if (_categoria.text == _categoriaAutomatica) _categoria.clear();
        if (_preco.text == _precoAutomatico) _preco.clear();
        if (_unidade.text == _unidadeAutomatica) _unidade.text = 'un';
        if (_custo.text == _custoAutomatico) _custo.clear();
        if (_minimo.text == _minimoAutomatico) _minimo.clear();
        _precoAutomatico = null;
        _custoAutomatico = null;
        _minimoAutomatico = null;
        _unidadeAutomatica = null;
        _nomeAutomatico = null;
        _categoriaAutomatica = null;
        _codigoConsultado = codigo;
      }
      _sugestaoCatalogo = null;
      _mensagemConsulta = null;
      _marcaCatalogo = null;
      _fonteCatalogo = 'Catálogo local';
      _buscandoCatalogo =
          buscarOnline ||
          (codigo.isNotEmpty && widget.buscarProdutoMercado != null);
    });

    final existente = widget.confirmarMercado == null
        ? estoque.porCodigo(codigo)
        : null;
    if (existente != null) {
      setState(() {
        _preencherAutomaticamente((
          nome: existente.nome,
          categoria: existente.categoria,
        ));
        if (_preco.text.trim().isEmpty) {
          _precoAutomatico = _dinheiro(existente.preco);
          _preco.text = _precoAutomatico!;
        }
        if (_custo.text.trim().isEmpty) {
          _custoAutomatico = _dinheiro(existente.custo);
          _custo.text = _custoAutomatico!;
        }
        if (_minimo.text.trim().isEmpty) {
          _minimoAutomatico = existente.minimo.toString();
          _minimo.text = _minimoAutomatico!;
        }
        _unidadeAutomatica = existente.unidade;
        _unidade.text = existente.unidade;
        _buscandoCatalogo = false;
        _mensagemConsulta =
            'Produto existente. A confirmação vai incluir uma nova entrada.';
      });
      return;
    }
    final buscarMercado = widget.buscarProdutoMercado;
    if (buscarMercado != null && codigo.isNotEmpty) {
      ProdutoDoMercado? proprio;
      try {
        proprio = await buscarMercado(codigo);
      } on Exception catch (erro) {
        debugPrint('Consulta ao estoque do mercado falhou: $erro');
      }
      if (!mounted || consulta != _consultaCatalogo) return;
      final produto = proprio;
      if (produto != null) {
        setState(() {
          _preencherAutomaticamente((
            nome: produto.nome,
            categoria: produto.categoria,
          ));
          if (_preco.text.trim().isEmpty) {
            _precoAutomatico = _dinheiro(produto.preco);
            _preco.text = _precoAutomatico!;
          }
          if (_unidade.text == 'un') {
            _unidadeAutomatica = produto.unidade;
            _unidade.text = produto.unidade;
          }
          _buscandoCatalogo = false;
          _mensagemConsulta = 'Produto encontrado no seu mercado.';
        });
        return;
      }
      setState(() => _buscandoCatalogo = buscarOnline);
    }
    if (!gtin) return;
    ProdutoCatalogo? local;
    try {
      local = await CatalogoLocal.buscar(
        codigo,
        mercadoCompartilhado: widget.confirmarMercado != null,
      );
    } on Exception catch (erro) {
      debugPrint('Catálogo local indisponível: $erro');
    }
    if (!mounted || consulta != _consultaCatalogo) return;

    if (local != null) {
      setState(() {
        _sugestaoCatalogo = local;
        _buscandoCatalogo = false;
        _preencherAutomaticamente(local!);
      });
      return;
    }
    if (!buscarOnline) return;

    try {
      final sugestao = await OpenFoodFacts.buscar(codigo);
      if (!mounted || consulta != _consultaCatalogo) return;
      setState(() {
        _buscandoCatalogo = false;
        if (sugestao == null) {
          _mensagemConsulta =
              'Produto não encontrado. Complete o cadastro manualmente.';
          return;
        }
        final produto = (nome: sugestao.nome, categoria: sugestao.categoria);
        _sugestaoCatalogo = produto;
        _marcaCatalogo = sugestao.marca;
        _fonteCatalogo = sugestao.fonte;
        _preencherAutomaticamente(produto);
      });
    } on Exception {
      if (!mounted || consulta != _consultaCatalogo) return;
      setState(() {
        _buscandoCatalogo = false;
        _mensagemConsulta =
            'Consulta indisponível. Complete o cadastro ou tente novamente.';
      });
    }
  }

  static String _dinheiro(double v) =>
      v.toStringAsFixed(2).replaceAll('.', ',');

  late final _nome = TextEditingController(text: widget.produto?.nome ?? '');
  late final _categoria = TextEditingController(
    text: widget.produto?.categoria ?? '',
  );
  late final _codigo = TextEditingController(
    text: widget.codigoInicial ?? widget.produto?.codigoBarras ?? '',
  );
  late final _quantidade = TextEditingController(
    text: widget.produto?.saldoEstoque.toString(),
  );
  late final _quantidadeLoja = TextEditingController(
    text: widget.produto?.saldoLoja.toString(),
  );
  late final _minimo = TextEditingController(
    text: widget.produto == null ? '' : '${widget.produto!.minimo}',
  );
  late final _unidade = TextEditingController(
    text: widget.produto?.unidade ?? 'un',
  );
  late final _local = TextEditingController(text: widget.produto?.local ?? '');
  late final _preco = TextEditingController(
    text: widget.produto == null ? '' : _dinheiro(widget.produto!.preco),
  );
  late final _custo = TextEditingController(
    text: (widget.produto?.custo ?? 0) > 0
        ? _dinheiro(widget.produto!.custo)
        : '',
  );
  late final _caixa = TextEditingController(
    text: _fator(widget.produto?.unidadesPorCaixa),
  );
  late final _fardo = TextEditingController(
    text: _fator(widget.produto?.unidadesPorFardo),
  );

  String _fator(int? v) => v == null || v == 0 ? '' : v.toString();

  String? _validarFator(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final tamanho = int.tryParse(v.trim());
    return tamanho == null || tamanho < 1 || tamanho > 99999
        ? 'Use um número entre 1 e 99999.'
        : null;
  }

  late Set<bool> _areas = {
    if (widget.produto == null
        ? !widget.lojaInicial
        : widget.produto!.saldoEstoque > 0 || !widget.produto!.naLoja)
      false,
    if (widget.produto == null
        ? widget.lojaInicial
        : widget.produto!.saldoLoja > 0 ||
              widget.produto!.naLoja && widget.produto!.quantidade == 0)
      true,
  };
  late final _posicoesOriginais = widget.produto?.posicoesEditaveis();
  late final _distribuicao = DistribuicaoProduto(
    _posicoesOriginais ?? const [],
  );
  bool get _legadoAmbiguo => _editando && _posicoesOriginais == null;
  late final int _lojaAnterior;
  late final int _estoqueAnterior;
  late final String _lotesOriginais;
  String _estadoLotes(Produto? produto) => jsonEncode([
    produto?.posicoes,
    produto?.lotes.entries
        .map((e) => [e.key?.toIso8601String(), e.value])
        .toList(),
  ]);

  late final String _rascunhoInicial;
  bool _confirmandoSaida = false;

  List<TextEditingController> get _controles => [
    _nome,
    _categoria,
    _codigo,
    _quantidade,
    _quantidadeLoja,
    _minimo,
    _unidade,
    _caixa,
    _fardo,
    _local,
    _preco,
    _custo,
  ];

  String _estadoRascunho() => jsonEncode([
    for (final controle in _controles) controle.text,
    _areas.toList(),
    _distribuicao.posicoes,
    _fornecedorId,
    _publicarCatalogo,
  ]);

  void _revisarRascunho() {
    if (mounted) setState(() {});
  }

  Future<void> _revisarSaida() async {
    if (_confirmandoSaida) return;
    _confirmandoSaida = true;
    final descartar = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: const Text('Descartar alterações?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo, false),
            child: const Text('Continuar editando'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogo, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    _confirmandoSaida = false;
    if (descartar == true && mounted) Navigator.pop(context);
  }

  final _saldoRascunho = <bool, int>{};

  Map<bool, int> get _saldos => {
    for (final area in _areas)
      area: int.tryParse((area ? _quantidadeLoja : _quantidade).text) ?? 0,
  };

  void _sincronizarDistribuicao() {
    if (_legadoAmbiguo) return;
    for (final area in [false, true]) {
      final saldo = _saldos[area] ?? 0;
      if (_saldoRascunho[area] == saldo) continue;
      _saldoRascunho[area] = saldo;
      _distribuicao.ajustarAutomaticamente(area, saldo);
    }
  }

  String _resumoAjuste(bool loja, int novo) {
    final anterior = loja ? _lojaAnterior : _estoqueAnterior;
    final diferenca = novo - anterior;
    return '${loja ? 'Loja' : 'Estoque'}: $anterior → $novo unidades (ajuste de ${diferenca > 0 ? '+' : '−'}${diferenca.abs()})';
  }

  late String? _fornecedorId = widget.produto?.fornecedorId;

  bool get _editando => widget.produto != null;

  @override
  void dispose() {
    for (final c in [
      _nome,
      _categoria,
      _codigo,
      _quantidade,
      _quantidadeLoja,
      _minimo,
      _unidade,
      _caixa,
      _fardo,
      _local,
      _preco,
      _custo,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _obrigatorio(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Preencha este campo.' : null;

  String? _inteiro(String? v) {
    if (v == null || v.trim().isEmpty) return 'Preencha este campo.';
    return int.tryParse(v.trim()) == null ? 'Use só números.' : null;
  }

  double? _lerValor(String? v) => lerReais(v ?? '');

  String? _valor(String? v) {
    if (v == null || v.trim().isEmpty) return 'Preencha este campo.';
    return _lerValor(v) == null ? 'Use um valor como 12,50.' : null;
  }

  String? _valorOpcional(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    return _lerValor(v) == null ? 'Use um valor como 8,90.' : null;
  }

  String? _validarCodigo(String? v) {
    final c = (v ?? '').trim();
    if (c.isEmpty) return null;
    if (codigoDeProduto(c) == null) {
      return 'Use o código da embalagem, sem link.';
    }
    if (!_editando) return null;
    return estoque.codigoEmUso(c, exceto: widget.produto?.id)
        ? 'Este código já está em outro produto.'
        : null;
  }

  Future<void> _escanear() async {
    final c = await lerCodigo(context);
    if (c == null || !mounted) return;
    if (!await _confirmarTrocaCodigo(c) || !mounted) return;
    setState(() {
      _codigo.text = c;
      _sugestaoCatalogo = null;
    });
    await _consultarCatalogo(c, online: true);
  }

  Future<bool> _confirmarTrocaCodigo(String novo) async {
    final atual = _codigo.text.trim();
    if (atual.isEmpty || atual == novo) return true;
    return await _escolher('Substituir o código atual?', [
          true,
        ], (_) => 'Usar ' + novo) ==
        true;
  }

  Future<T?> _escolher<T>(
    String titulo,
    List<T> opcoes,
    String Function(T) rotulo, {
    FotoCadastro? foto,
  }) {
    return showDialog<T>(
      context: context,
      builder: (dialogo) => SimpleDialog(
        title: Text(titulo),
        children: [
          if (foto != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Image.memory(
                foto.imagem,
                height: 148,
                cacheWidth: 720,
                fit: BoxFit.contain,
                semanticLabel: 'Foto para conferir a leitura',
              ),
            ),
          for (final opcao in opcoes)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogo, opcao),
              child: Text(rotulo(opcao)),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogo),
            child: const Text('Manter como está'),
          ),
        ],
      ),
    );
  }

  Future<void> _abrirCadastrado() async {
    final codigo = codigoDeProduto(_codigo.text);
    final existente = codigo == null ? null : estoque.porCodigo(codigo);
    final produto =
        existente ??
        await selecionarProduto(
          context,
          estoque.produtos,
          titulo: 'Produtos cadastrados',
        );
    if (!mounted || produto == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => ProdutoDetalheScreen(produto: produto)),
    );
  }

  Future<void> _abrirCatalogo([String busca = '']) async {
    final produto = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CatalogoProdutosScreen(
          buscaInicial: busca,
          incluirConfirmados: widget.confirmarMercado == null,
        ),
      ),
    );
    if (!mounted || produto == null) return;
    final novo = produto as ({String codigo, String nome, String categoria});
    final jaPreenchido =
        _nome.text.trim().isNotEmpty || _codigo.text.trim().isNotEmpty;
    if (jaPreenchido &&
        await _escolher('Substituir os dados de identificação?', [
              true,
            ], (_) => 'Usar este produto') !=
            true)
      return;
    if (!mounted) return;
    if (!_editando) {
      setState(() {
        _codigo.text = novo.codigo;
        _nome.clear();
        _categoria.clear();
      });
      await _consultarCatalogo(novo.codigo, online: true);
      return;
    }
    ++_consultaCatalogo;
    setState(() {
      _codigo.text = novo.codigo;
      _nome.text = novo.nome;
      _categoria.text = novo.categoria;
      _buscandoCatalogo = false;
      _sugestaoCatalogo = null;
      _mensagemConsulta = 'Código encontrado no catálogo';
    });
  }

  Future<void> _calcularVolumes() async {
    final resultado = await showDialog<(int, int)>(
      context: context,
      builder: (_) => const _ConversaoVolumes(),
    );
    if (!mounted || resultado == null) return;
    final (volumes, fator) = resultado;
    final loja = _areas.length == 1
        ? _areas.single
        : await _escolher('Destino destas unidades', [
            false,
            true,
          ], (valor) => valor ? 'Loja' : 'Estoque');
    if (!mounted || loja == null) return;
    final alvo = loja ? _quantidadeLoja : _quantidade;
    if (alvo.text.trim().isNotEmpty &&
        await _escolher('Substituir a quantidade deste destino?', [
              true,
            ], (_) => 'Usar total de unidades') !=
            true)
      return;
    if (!mounted) return;
    setState(() {
      alvo.text = (volumes * fator).toString();
      _sincronizarDistribuicao();
      _unidade.text = 'un';
    });
  }

  DateTime? _validadeSugerida;
  bool _ouvindo = false;

  Future<void> _ditar() async {
    if (_ouvindo) return;
    setState(() => _ouvindo = true);
    String? transcricao;
    try {
      transcricao = await const MethodChannel('movimenta/voz')
          .invokeMethod<String>('ditar');
    } on PlatformException catch (erro) {
      if (mounted)
        _aviso(
          erro.message ??
              'Reconhecimento de voz indisponível. Digite os dados.',
        );
    } on MissingPluginException {
      if (mounted) _aviso('Reconhecimento de voz indisponível neste aparelho.');
    } finally {
      if (mounted) setState(() => _ouvindo = false);
    }
    if (!mounted || transcricao == null || transcricao.trim().isEmpty) return;
    final (preco: preco, quantidade: quantidade, validade: validade) =
        interpretarDitado(transcricao);
    if (preco == null && quantidade == null && validade == null) {
      _aviso(
        'Não consegui identificar os campos. Diga preço, quantidade ou validade.',
      );
      return;
    }
    final campos = [
      if (preco != null) 'Preço de venda: ${formatarPreco(preco)}',
      if (quantidade != null) 'Quantidade: $quantidade',
      if (validade != null)
        'Validade: ${formatarData(validade)}. Escolha o lote em Adicionar validade.',
    ];
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogo) => AlertDialog(
        title: const Text('Conferir ditado'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Transcrição'),
            const SizedBox(height: 6),
            SelectableText(transcricao!),
            const SizedBox(height: 16),
            Text(campos.join('\n')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogo, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogo, true),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmar != true) return;
    final area = quantidade == null
        ? null
        : _areas.length == 1
        ? _areas.single
        : await _escolher('Destino das unidades', [
            false,
            true,
          ], (v) => v ? 'Loja' : 'Estoque');
    if (!mounted || (quantidade != null && area == null)) return;
    setState(() {
      if (preco != null) _preco.text = _dinheiro(preco);
      if (quantidade != null)
        (area == true ? _quantidadeLoja : _quantidade).text = '$quantidade';
      if (validade != null) _validadeSugerida = validade;
      _sincronizarDistribuicao();
    });
    if (validade != null)
      _aviso(
        'Abra Adicionar validade para escolher a posição e confirmar a data.',
      );
  }

  Future<void> _fotografarPreco() async {
    if (_lendoFoto) return;
    setState(() => _lendoFoto = true);
    try {
      final preco = await conferirFoto<PrecoLido>(
        context,
        tipo: 'preço',
        interpretar: (foto) => foto.precos,
        rotulo: (p) => '${formatarPreco(p.valor)} · ${p.trecho}',
      );
      if (mounted && preco != null)
        setState(() => _preco.text = _dinheiro(preco.valor));
    } finally {
      if (mounted) setState(() => _lendoFoto = false);
    }
  }

  void _aplicarSugestao(ProdutoCatalogo sugestao) {
    setState(() {
      _nome.text = CatalogoLocal.formatarNome(sugestao.nome);
      _categoria.text = sugestao.categoria;
      _sugestaoCatalogo = null;
    });
  }

  void _aviso(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _salvar() async {
    if (_salvandoFicha) return;
    if (!_chave.currentState!.validate()) return;

    final preco = _lerValor(_preco.text)!;
    final custo = _lerValor(_custo.text) ?? 0.0;
    final minimo = int.parse(_minimo.text.trim());
    final codigo = codigoDeProduto(_codigo.text);
    final local = _local.text.trim().isEmpty ? null : _local.text.trim();

    final naLoja = _areas.contains(true);
    final noEstoque = _areas.contains(false);
    final saldoLoja = naLoja ? int.parse(_quantidadeLoja.text.trim()) : 0;
    final saldoEstoque = noEstoque ? int.parse(_quantidade.text.trim()) : 0;
    final total = saldoLoja + saldoEstoque;
    final atual = widget.produto;
    if (atual != null &&
        (atual.saldoLoja != _lojaAnterior ||
            atual.saldoEstoque != _estoqueAnterior ||
            _estadoLotes(atual) != _lotesOriginais)) {
      _aviso('O saldo mudou. Reabra o cadastro para revisar o saldo atual.');
      return;
    }
    if (_legadoAmbiguo &&
        (saldoLoja != _lojaAnterior || saldoEstoque != _estoqueAnterior)) {
      _aviso(
        'Os lotes antigos deste produto não indicam em qual área estão. Use Registrar movimentação para ajustar o saldo.',
      );
      return;
    }
    _sincronizarDistribuicao();
    if (!_legadoAmbiguo &&
        (_distribuicao.total(false) != saldoEstoque ||
            _distribuicao.total(true) != saldoLoja)) {
      _aviso('Confira a quantidade retirada de cada posição antes de salvar.');
      return;
    }
    if (_editando &&
        (saldoLoja != _lojaAnterior || saldoEstoque != _estoqueAnterior)) {
      final ajustes = [
        if (saldoLoja != _lojaAnterior) _resumoAjuste(true, saldoLoja),
        if (saldoEstoque != _estoqueAnterior)
          _resumoAjuste(false, saldoEstoque),
      ];
      final retiradas = [
        for (final anterior in _posicoesOriginais ?? [])
          if ((anterior.loja
                  ? saldoLoja < _lojaAnterior
                  : saldoEstoque < _estoqueAnterior) &&
              anterior.quantidade >
                  _distribuicao.posicoes
                      .where(
                        (p) =>
                            p.endereco == anterior.endereco &&
                            p.validade == anterior.validade,
                      )
                      .fold(0, (total, p) => total + p.quantidade))
            '${anterior.loja ? 'Loja' : 'Estoque'} · ${anterior.local ?? 'Sem localização'}${anterior.validade == null ? '' : ' · ${formatarData(anterior.validade!)}'}',
      ];
      setState(() => _salvandoFicha = true);
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialogo) => AlertDialog(
          title: const Text('Confirmar ajuste de saldo'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ResumoDestaque(
                rotulo: 'Ajuste de contagem',
                valor: ajustes.first,
              ),
              for (final ajuste in ajustes.skip(1)) Text(ajuste),
              if (retiradas.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Posições reduzidas'),
                Text(retiradas.join('\n')),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogo, false),
              child: const Text('Revisar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogo, true),
              child: const Text('Confirmar ajuste'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      setState(() => _salvandoFicha = false);
      if (ok != true) return;
      if (atual!.saldoLoja != _lojaAnterior ||
          atual.saldoEstoque != _estoqueAnterior ||
          _estadoLotes(atual) != _lotesOriginais) {
        _aviso('O saldo mudou. Reabra o cadastro antes de confirmar.');
        return;
      }
    }
    final entradas = <LoteMercado>[
      for (final p in _distribuicao.posicoes)
        (
          validade: p.validade,
          quantidade: p.quantidade,
          naLoja: p.loja,
          local: p.local,
        ),
    ];
    if (widget.confirmarMercado case final confirmar?) {
      if (entradas.isEmpty) {
        _aviso('Informe a quantidade da entrada.');
        return;
      }
      setState(() => _salvandoFicha = true);
      try {
        final sincronizado = await confirmar(
          EntradaMercado(
            codigo: codigo,
            nome: _nome.text.trim(),
            categoria: _categoria.text.trim(),
            unidade: _unidade.text.trim(),
            preco: preco,
            lotes: entradas,
            publicarNoCatalogo: _publicarCatalogo,
          ),
        );
        if (mounted) {
          _aviso(
            sincronizado
                ? 'Entrada sincronizada.'
                : 'Salvo no dispositivo, aguardando sincronização.',
          );
          Navigator.pop(context);
        }
      } catch (_) {
        if (mounted)
          _aviso(
            'Não foi possível confirmar. Confira seu acesso, os campos ou a conexão.',
          );
      } finally {
        if (mounted) setState(() => _salvandoFicha = false);
      }
      return;
    }
    final anterior = !_editando && codigo != null
        ? estoque.porCodigo(codigo)
        : null;
    if (anterior != null) {
      if (entradas.isEmpty || anterior.unidade != _unidade.text.trim()) {
        _aviso(
          'Informe uma quantidade e use a unidade do produto já cadastrado.',
        );
        return;
      }
      if (anterior.posicoes == null) {
        final posicoes = anterior.posicoesEditaveis();
        if (posicoes != null) anterior.definirPosicoes(posicoes);
      }
      estoque.registrarEntradas(anterior, entradas);
      Navigator.pop(context);
      return;
    }
    if (_editando) {
      final p = widget.produto!;
      p
        ..nome = _nome.text.trim()
        ..categoria = _categoria.text.trim()
        ..minimo = minimo
        ..unidade = _unidade.text.trim()
        ..unidadesPorCaixa = int.tryParse(_caixa.text.trim()) ?? 0
        ..unidadesPorFardo = int.tryParse(_fardo.text.trim()) ?? 0
        ..preco = preco
        ..custo = custo
        ..codigoBarras = codigo
        ..local = local
        ..fornecedorId = _fornecedorId;
      if (_legadoAmbiguo) {
        estoque.salvarAlteracoes(p);
      } else {
        estoque.salvarDistribuicao(
          p,
          _distribuicao.posicoes,
          saldoLojaAnterior: _lojaAnterior,
          saldoEstoqueAnterior: _estoqueAnterior,
        );
      }
    } else {
      estoque.adicionar(
        Produto(
          id: estoque.compartilhado && codigo != null
              ? 'cod_${chaveCodigoProduto(codigo)}'
              : estoque.novoId(),
          nome: _nome.text.trim(),
          categoria: _categoria.text.trim(),
          quantidade: total,
          minimo: minimo,
          preco: preco,
          custo: custo,
          unidade: _unidade.text.trim(),
          unidadesPorCaixa: int.tryParse(_caixa.text.trim()) ?? 0,
          unidadesPorFardo: int.tryParse(_fardo.text.trim()) ?? 0,
          codigoBarras: codigo,
          posicoes: _distribuicao.posicoes,
          naLoja: naLoja,
          saldoLoja: saldoLoja,
          local: local,
          fornecedorId: _fornecedorId,
        ),
      );
    }
    if (codigo != null) {
      CatalogoLocal.recordar(codigo, (
        nome: _nome.text.trim(),
        categoria: _categoria.text.trim(),
      ));
    }
    Navigator.pop(context);
  }

  Future<void> _escolherCategoria() async {
    final selecionada = await showDialog<String>(
      context: context,
      builder: (dialogo) => SimpleDialog(
        title: const Text('Categorias'),
        children: [
          for (final categoria in {
            ...categoriasMercado,
            if (widget.confirmarMercado == null) ...estoque.categorias,
          })
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogo, categoria),
              child: Text(categoria),
            ),
        ],
      ),
    );
    if (selecionada != null && mounted) {
      setState(() => _categoria.text = selecionada);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final t = tema.textTheme;
    final contorno = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: context.cores.outlineVariant),
    );
    final atalhos = FilledButton.styleFrom(
      backgroundColor: context.cores.surfaceContainerHigh,
      foregroundColor: context.cores.onSurface,
      minimumSize: const Size.fromHeight(48),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
    );
    final apenasNumeros = [FilteringTextInputFormatter.digitsOnly];
    final sugestoes = widget.confirmarMercado == null
        ? estoque.categorias.take(6).toList()
        : const <String>[];
    final decimal = const TextInputType.numberWithOptions(decimal: true);

    Widget secao(IconData icone, String titulo, List<Widget> campos) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CartaoPainel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icone, color: context.cores.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    titulo,
                    style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...campos,
          ],
        ),
      ),
    );
    Widget campo(String rotulo, Widget filho) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            rotulo,
            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          filho,
        ],
      ),
    );
    Widget bloco(IconData icone, String titulo, List<Widget> conteudo) =>
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icone, color: context.cores.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      titulo,
                      style: t.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ...conteudo,
            ],
          ),
        );
    final venda = TextFormField(
      key: const ValueKey('produto-preco-venda'),
      controller: _preco,
      keyboardType: decimal,
      inputFormatters: const [MascaraReais()],
      decoration: InputDecoration(
        labelText: _editando ? 'Preço de venda' : null,
        hintText: _editando ? null : '0,00',
        prefixText: 'R\$ ',
        suffixIcon: IconButton(
          tooltip: 'Fotografar preço',
          icon: const Icon(Icons.camera_alt_outlined),
          onPressed: _lendoFoto ? null : _fotografarPreco,
        ),
      ),
      validator: _valor,
    );
    final nome = TextFormField(
      key: const ValueKey('produto-nome'),
      controller: _nome,
      textCapitalization: TextCapitalization.characters,
      decoration: InputDecoration(
        labelText: _editando ? 'Nome do produto' : null,
        hintText: _editando ? null : 'Ex.: Leite integral 1 L',
      ),
      validator: _obrigatorio,
    );
    final categoria = TextFormField(
      key: const ValueKey('produto-categoria'),
      controller: _categoria,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: _editando ? 'Categoria' : null,
        hintText: _editando ? null : 'Selecionar categoria',
        suffixIcon: _editando
            ? null
            : IconButton(
                tooltip: 'Selecionar categoria',
                icon: const Icon(Icons.keyboard_arrow_down),
                onPressed: _escolherCategoria,
              ),
      ),
      validator: _obrigatorio,
    );
    final tecladoAberto = MediaQuery.viewInsetsOf(context).bottom > 0;
    final podeSalvar = !_lendoFoto && !_salvandoFicha;
    final rotuloSalvar = _editando
        ? 'Salvar alterações'
        : widget.confirmarMercado != null
        ? 'Confirmar entrada'
        : 'Salvar produto';
    final tela = Scaffold(
      appBar: AppBar(
        title: Text(_editando ? 'Editar produto' : 'Novo produto'),
        actions: [
          if (tecladoAberto)
            IconButton(
              tooltip: rotuloSalvar,
              onPressed: podeSalvar ? _salvar : null,
              icon: const Icon(Icons.check),
            ),
        ],
      ),
      bottomNavigationBar: tecladoAberto
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: FilledButton(
                onPressed: podeSalvar ? _salvar : null,
                child: Text(rotuloSalvar),
              ),
            ),
      body: Theme(
        data: _editando
            ? tema
            : tema.copyWith(
                inputDecorationTheme: tema.inputDecorationTheme.copyWith(
                  enabledBorder: contorno,
                  focusedBorder: contorno.copyWith(
                    borderSide: BorderSide(
                      color: context.cores.primary,
                      width: 1.5,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                ),
              ),
        child: Form(
          key: _chave,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: atalhos,
                        onPressed: _escanear,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Ler código'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        style: atalhos,
                        onPressed: () => _abrirCatalogo(_nome.text.trim()),
                        icon: const Icon(Icons.search),
                        label: const Text('Catálogo'),
                      ),
                    ),
                  ],
                ),
                Center(
                  child: TextButton.icon(
                    onPressed: _ouvindo ? null : _ditar,
                    icon: const Icon(Icons.mic_none),
                    label: Text(_ouvindo ? 'Ouvindo…' : 'Preencher por voz'),
                  ),
                ),
                (_editando
                    ? secao
                    : bloco)(Icons.inventory_2_outlined, 'Identificação', [
                  if (!_editando) campo('Nome do produto', nome),
                  if (!_editando) const SizedBox(height: 2),
                  if (!_editando)
                    Text(
                      'Código de barras (opcional)',
                      style: t.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (!_editando) const SizedBox(height: 6),
                  TextFormField(
                    controller: _codigo,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: _editando
                          ? 'Código de barras (opcional)'
                          : null,
                      hintText: _editando ? null : 'Digite o código',
                      suffixIcon: IconButton(
                        tooltip: 'Escanear código de barras',
                        icon: const Icon(Icons.qr_code_scanner),
                        onPressed: _escanear,
                      ),
                    ),
                    validator: _validarCodigo,
                    onChanged: (leitura) {
                      final codigo = codigoDeProduto(leitura);
                      if (codigo != null && codigo != leitura.trim()) {
                        _codigo.value = TextEditingValue(
                          text: codigo,
                          selection: TextSelection.collapsed(
                            offset: codigo.length,
                          ),
                        );
                      }
                      _consultarCatalogo(codigo ?? leitura);
                    },
                  ),
                  if (_buscandoCatalogo)
                    const Padding(
                      padding: EdgeInsets.only(top: 10),
                      child: LinearProgressIndicator(
                        semanticsLabel: 'Consultando catálogo',
                      ),
                    )
                  else if (_podeBuscarOnline && _sugestaoCatalogo == null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () =>
                            _consultarCatalogo(_codigo.text, online: true),
                        icon: const Icon(Icons.search),
                        label: const Text('Buscar no catálogo online'),
                      ),
                    ),
                  if (widget.vincularProduto != null)
                    TextButton(
                      onPressed: () async {
                        final codigo = codigoDeProduto(_codigo.text);
                        if (codigo == null) return;
                        final produto = await widget.vincularProduto!(context);
                        if (!mounted || produto == null) return;
                        Navigator.pushReplacement<void, void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ProdutoFormScreen(
                              produto: produto,
                              codigoInicial: codigo,
                            ),
                          ),
                        );
                      },
                      child: const Text('Vincular a produto sem código'),
                    ),
                  if (_mensagemConsulta != null) Text(_mensagemConsulta!),
                  if (_sugestaoCatalogo case final sugestao?)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Material(
                        color: context.cores.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                        child: ListTile(
                          leading: const Icon(Icons.inventory_2_outlined),
                          title: Text(sugestao.nome),
                          subtitle: Text(
                            [
                              if (_marcaCatalogo != null) _marcaCatalogo!,
                              sugestao.categoria,
                              _fonteCatalogo,
                            ].join(' · '),
                          ),
                          trailing: const Icon(Icons.add),
                          onTap: () => setState(() {
                            _nome.text = CatalogoLocal.formatarNome(
                              sugestao.nome,
                            );
                            _categoria.text = sugestao.categoria;
                            _sugestaoCatalogo = null;
                          }),
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  if (_editando) ...[
                    nome,
                    const SizedBox(height: 14),
                    categoria,
                  ] else
                    campo('Categoria', categoria),
                  if (_editando)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.category_outlined),
                        label: const Text('Escolher categoria'),
                        onPressed: _escolherCategoria,
                      ),
                    ),
                  if (_editando && sugestoes.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final c in sugestoes)
                          ActionChip(
                            label: Text(c),
                            onPressed: () =>
                                setState(() => _categoria.text = c),
                          ),
                      ],
                    ),
                  ],
                  if (_editando && buscaCatalogoDisponivel)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.manage_search_outlined),
                        label: const Text('Buscar produto pelo nome'),
                        onPressed: () async {
                          final nome = _nome.text.trim();
                          if (nome.length < 3) {
                            _aviso(
                              'Digite pelo menos três letras no nome do produto.',
                            );
                            return;
                          }
                          final sugestao = await buscarNoCatalogo(
                            context,
                            nome,
                          );
                          if (sugestao == null || !mounted) return;
                          _aplicarSugestao((
                            nome: sugestao.nome,
                            categoria: sugestao.categoria,
                          ));
                          if (_codigo.text.trim().isEmpty)
                            _codigo.text = sugestao.codigo;
                        },
                      ),
                    ),
                ]),
                if (!_editando)
                  bloco(Icons.widgets_outlined, 'Estoque e preço', [
                    LayoutBuilder(
                      builder: (context, medidas) {
                        final quantidade = Column(
                          children: [
                            for (final area in _areas)
                              campo(
                                _areas.length == 1
                                    ? 'Quantidade'
                                    : (area
                                          ? 'Quantidade na loja'
                                          : 'Quantidade no estoque'),
                                TextFormField(
                                  key: ValueKey(
                                    area
                                        ? 'produto-quantidade-loja'
                                        : 'produto-quantidade-estoque',
                                  ),
                                  controller: area
                                      ? _quantidadeLoja
                                      : _quantidade,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: apenasNumeros,
                                  decoration: const InputDecoration(
                                    hintText: '0',
                                  ),
                                  validator: _inteiro,
                                  onChanged: (_) =>
                                      setState(_sincronizarDistribuicao),
                                ),
                              ),
                          ],
                        );
                        final preco = campo('Preço de venda', venda);
                        return medidas.maxWidth < 320 ||
                                MediaQuery.textScalerOf(context).scale(14) > 18
                            ? Column(children: [quantidade, preco])
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: quantidade),
                                  const SizedBox(width: 12),
                                  Expanded(child: preco),
                                ],
                              );
                      },
                    ),
                    campo(
                      'Destino',
                      DropdownButtonFormField<int>(
                        key: const ValueKey('produto-destino'),
                        initialValue: _areas.length == 2
                            ? 2
                            : (_areas.contains(true) ? 1 : 0),
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(value: 0, child: Text('Estoque')),
                          DropdownMenuItem(value: 1, child: Text('Loja')),
                          DropdownMenuItem(
                            value: 2,
                            child: Text('Estoque e loja'),
                          ),
                        ],
                        onChanged: (valor) {
                          if (valor == null) return;
                          setState(() {
                            _areas = switch (valor) {
                              0 => {false},
                              1 => {true},
                              _ => {false, true},
                            };
                            _sincronizarDistribuicao();
                          });
                        },
                      ),
                    ),
                  ]),
                if (!_editando &&
                    widget.confirmarMercado == null &&
                    estoque.produtos.isNotEmpty)
                  Center(
                    child: TextButton(
                      onPressed: _abrirCadastrado,
                      child: const Text('Abrir produto cadastrado'),
                    ),
                  ),
                secao(Icons.sell_outlined, _editando ? 'Preços' : 'Custo', [
                  if (_editando) ...[venda, const SizedBox(height: 12)],
                  TextFormField(
                    controller: _custo,
                    keyboardType: decimal,
                    inputFormatters: const [MascaraReais()],
                    decoration: const InputDecoration(
                      labelText: 'Preço de compra',
                      prefixText: 'R\$ ',
                    ),
                    validator: _editando ? _valorOpcional : _valor,
                  ),
                ]),
                secao(
                  Icons.swap_horiz_rounded,
                  _editando ? 'Quantidades e destino' : 'Embalagem e reposição',
                  [
                    if (!_editando)
                      TextButton.icon(
                        onPressed: _calcularVolumes,
                        icon: const Icon(Icons.calculate_outlined),
                        label: const Text(
                          'Calcular unidades de caixas ou fardos',
                        ),
                      ),
                    if (_editando)
                      SegmentedButton<bool>(
                        multiSelectionEnabled: true,
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.inventory_2_outlined),
                            label: Text('Estoque'),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.storefront_outlined),
                            label: Text('Loja'),
                          ),
                        ],
                        selected: _areas,
                        onSelectionChanged: (areas) => setState(() {
                          _areas = areas;
                          _sincronizarDistribuicao();
                        }),
                      ),
                    const SizedBox(height: 12),
                    if (_editando)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            'Saldo total: ' +
                                widget.produto!.quantidade.toString(),
                            style: t.titleLarge,
                          ),
                        ),
                      ),
                    for (final (area, controle, rotulo) in [
                      (false, _quantidade, 'Quantidade no estoque'),
                      (true, _quantidadeLoja, 'Quantidade na loja'),
                    ])
                      if (_editando && _areas.contains(area))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextFormField(
                            controller: controle,
                            keyboardType: TextInputType.number,
                            inputFormatters: apenasNumeros,
                            decoration: InputDecoration(
                              labelText: _editando
                                  ? 'Quantidade atual · ${area ? 'Loja' : 'Estoque'}'
                                  : rotulo,
                              helperText:
                                  _editando &&
                                      (_saldos[area] ?? 0) !=
                                          (area
                                              ? _lojaAnterior
                                              : _estoqueAnterior)
                                  ? _resumoAjuste(area, _saldos[area] ?? 0)
                                  : null,
                              helperMaxLines: 3,
                            ),
                            onChanged: (_) =>
                                setState(_sincronizarDistribuicao),
                            validator: _inteiro,
                          ),
                        ),
                    TextFormField(
                      controller: _minimo,
                      keyboardType: TextInputType.number,
                      inputFormatters: apenasNumeros,
                      decoration: const InputDecoration(
                        labelText: 'Quantidade mínima',
                      ),
                      validator: _inteiro,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _unidade.text,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Embalagem',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: 'un',
                                child: Text('Solto'),
                              ),
                              const DropdownMenuItem(
                                value: 'cx',
                                child: Text('Caixa'),
                              ),
                              const DropdownMenuItem(
                                value: 'fardo',
                                child: Text('Fardo'),
                              ),
                              if (!const {
                                'un',
                                'cx',
                                'fardo',
                              }.contains(_unidade.text))
                                DropdownMenuItem(
                                  value: _unidade.text,
                                  child: Text(_unidade.text),
                                ),
                            ],
                            onChanged: (unidade) {
                              if (unidade != null)
                                setState(() => _unidade.text = unidade);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: _local,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              labelText: 'Local (opcional)',
                              hintText: 'Prateleira 2',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _caixa,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Unidades por caixa (opcional)',
                      ),
                      validator: _validarFator,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _fardo,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Unidades por fardo (opcional)',
                      ),
                      validator: _validarFator,
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
                secao(Icons.event_outlined, 'Localizações e validades', [
                  if (_legadoAmbiguo) ...[
                    for (final lote in widget.produto!.lotes.entries)
                      if (lote.key != null)
                        ListTile(
                          title: Text(formatarData(lote.key!)),
                          subtitle: Text(
                            '${lote.value} unidades · área não identificada',
                          ),
                        ),
                  ] else
                    DistribuirProduto(
                      distribuicao: _distribuicao,
                      saldos: _saldos,
                      atualizar: () => setState(() {}),
                      mercadoCompartilhado: widget.confirmarMercado != null,
                      validadeSugerida: _validadeSugerida,
                      locaisMercado: widget.locaisMercado,
                    ),
                ]),
                if (widget.confirmarMercado != null && !MercadoFirebase.spark)
                  CheckboxListTile(
                    title: const Text(
                      'Compartilhar a identificação no catálogo global',
                    ),
                    value: _publicarCatalogo,
                    onChanged: (valor) =>
                        setState(() => _publicarCatalogo = valor ?? false),
                  ),
                if (widget.confirmarMercado == null)
                  secao(Icons.local_shipping_outlined, 'Compras', [
                    DropdownButtonFormField<String?>(
                      value: _fornecedorId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Fornecedor (opcional)',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Nenhum'),
                        ),
                        for (final f in estoque.fornecedores)
                          DropdownMenuItem<String?>(
                            value: f.id,
                            child: Text(
                              f.nome,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _fornecedorId = v),
                    ),
                  ]),
              ],
            ),
          ),
        ),
      ),
    );
    return PopScope(
      canPop: _rascunhoInicial == _estadoRascunho(),
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu && !_salvandoFicha) _revisarSaida();
      },
      child: tela,
    );
  }
}

class _ConversaoVolumes extends StatefulWidget {
  const _ConversaoVolumes();
  @override
  State<_ConversaoVolumes> createState() => _ConversaoVolumesState();
}

class _ConversaoVolumesState extends State<_ConversaoVolumes> {
  int _volumes = 0;
  int _fator = 0;
  int get _total => _volumes * _fator;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Conversão de embalagem'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(
              labelText: 'Quantidade de volumes',
            ),
            onChanged: (texto) =>
                setState(() => _volumes = int.tryParse(texto) ?? 0),
          ),
          const SizedBox(height: 8),
          TextField(
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
            ],
            decoration: const InputDecoration(labelText: 'Unidades por volume'),
            onChanged: (texto) =>
                setState(() => _fator = int.tryParse(texto) ?? 0),
          ),
          const SizedBox(height: 12),
          Text('Total de unidades: $_total'),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _total > 0 && _total <= 999999999
            ? () => Navigator.pop(context, (_volumes, _fator))
            : null,
        child: const Text('Usar unidades'),
      ),
    ],
  );
}
