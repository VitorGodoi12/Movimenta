import 'package:stokio/utils/formatadores.dart';
import 'package:stokio/utils/codigo_produto.dart';
import 'package:flutter/material.dart';
import 'package:stokio/models/produto.dart';
import 'package:stokio/screens/estoque/importar_estoque_screen.dart';
import 'package:stokio/screens/estoque/produto_detalhe_screen.dart';
import 'package:stokio/screens/estoque/produto_form_screen.dart';
import 'package:stokio/screens/scanner/fluxo_scanner.dart';
import 'package:stokio/services/estoque_service.dart';
import 'package:stokio/services/categorias_mercado.dart';
import 'package:stokio/services/perfil_service.dart';
import 'package:stokio/widgets/estado_vazio.dart';
import 'package:stokio/widgets/produto_tile.dart';
import 'package:stokio/theme/app_theme.dart';
import 'package:stokio/widgets/cartao_painel.dart';

enum FiltroEstoque { todos, acabando, zerados, vencendo, vencidos, emFalta }

enum _Ordem { nome, menorEstoque, validade }

class EstoqueScreen extends StatefulWidget {
  const EstoqueScreen({
    super.key,
    this.filtroInicial = FiltroEstoque.todos,
    this.loja,
  });

  final bool? loja;
  final FiltroEstoque filtroInicial;

  @override
  State<EstoqueScreen> createState() => _EstoqueScreenState();
}

class _EstoqueScreenState extends State<EstoqueScreen> {
  String _busca = '';
  late FiltroEstoque _filtro = widget.filtroInicial;
  String? _categoria;
  String? _local;
  final _recolhidas = <String>{};

  String _nomeCategoria(Produto produto) =>
      categoriaExibida(produto.nome, produto.categoria);
  _Ordem _ordem = _Ordem.nome;

  String _rotuloFiltro(FiltroEstoque f) => switch (f) {
    FiltroEstoque.todos => 'Todos',
    FiltroEstoque.acabando => 'Acabando',
    FiltroEstoque.zerados => 'Zerados',
    FiltroEstoque.vencendo => 'Vencendo',
    FiltroEstoque.vencidos => 'Vencidos',
    FiltroEstoque.emFalta => 'Em falta',
  };

  String _rotuloOrdem(_Ordem o) => switch (o) {
    _Ordem.nome => 'Nome (A a Z)',
    _Ordem.menorEstoque => 'Menor estoque',
    _Ordem.validade => 'Validade mais próxima',
  };

  bool _venceLogo(Produto p) {
    final data = p.validadeEm(widget.loja);
    if (data == null || p.quantidade <= 0) return false;
    final dias = -diasDesde(data);
    return dias >= 0 && dias <= perfil.diasAvisoValidade;
  }

  bool _vencido(Produto p) {
    final data = p.validadeEm(widget.loja);
    return p.quantidade > 0 && data != null && diasDesde(data) > 0;
  }

  List<Produto> _filtrar(List<Produto> todos) {
    final b = _busca.trim().toLowerCase();
    final categoria = todos.any((p) => _nomeCategoria(p) == _categoria)
        ? _categoria
        : null;
    final lista = todos.where((p) {
      final okBusca =
          b.isEmpty ||
          p.nome.toLowerCase().contains(b) ||
          p.categoria.toLowerCase().contains(b) ||
          (p.codigoBarras ?? '').contains(b) ||
          (eGtin(b) &&
              chaveCodigoProduto(p.codigoBarras ?? '') ==
                  chaveCodigoProduto(b)) ||
          p
              .localizacoesEm(widget.loja)
              .any((local) => local.toLowerCase().contains(b));
      final okFiltro = switch (_filtro) {
        FiltroEstoque.todos => true,
        FiltroEstoque.acabando => p.situacao == SituacaoEstoque.baixo,
        FiltroEstoque.zerados => p.situacao == SituacaoEstoque.zerado,
        FiltroEstoque.vencendo => _venceLogo(p),
        FiltroEstoque.vencidos => _vencido(p),
        FiltroEstoque.emFalta => p.situacao != SituacaoEstoque.normal,
      };
      return okBusca &&
          okFiltro &&
          (_local == null || p.localizacoesEm(widget.loja).contains(_local)) &&
          (categoria == null || _nomeCategoria(p) == categoria);
    }).toList();

    switch (_ordem) {
      case _Ordem.nome:
        lista.sort(
          (a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()),
        );
      case _Ordem.menorEstoque:
        lista.sort((a, b) => a.quantidade.compareTo(b.quantidade));
      case _Ordem.validade:
        lista.sort((a, b) {
          if (a.validade == null && b.validade == null) return 0;
          if (a.validade == null) return 1;
          if (b.validade == null) return -1;
          return a.validade!.compareTo(b.validade!);
        });
    }
    return lista;
  }

  Future<void> _escolherCategoria(Iterable<String> categorias) async {
    final selecionada = await showSearch<String?>(
      context: context,
      delegate: _BuscaCategoria(categorias),
    );
    if (selecionada == null || !mounted) return;
    setState(() => _categoria = selecionada.isEmpty ? null : selecionada);
  }

  Future<void> _importar() async {
    final total = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => const ImportarEstoqueScreen()),
    );
    if (total != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$total produtos importados.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([estoque, perfil]),
      builder: (context, _) {
        final produtos = estoque.produtos
            .where(
              (p) => switch (widget.loja) {
                true => p.saldoLoja > 0 || p.quantidade == 0 && p.naLoja,
                false => p.saldoEstoque > 0 || p.quantidade == 0 && !p.naLoja,
                null => true,
              },
            )
            .toList();
        final locais =
            produtos
                .expand((p) => p.localizacoesEm(widget.loja))
                .toSet()
                .toList()
              ..sort();
        final lista = _filtrar(produtos);
        final grupos = <String, List<Produto>>{};
        for (final produto in lista) {
          final categoria = _nomeCategoria(produto);
          (grupos[categoria.isEmpty ? 'Outros' : categoria] ??= []).add(
            produto,
          );
        }
        final categorias = grupos.keys.toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        final todasCategorias = produtos.map(_nomeCategoria).toSet().toList()
          ..sort();
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.loja == true ? 'Loja' : 'Estoque'),
            actions: [
              if (widget.loja != true)
                IconButton(
                  tooltip: 'Importar lista de estoque',
                  onPressed: _importar,
                  icon: const Icon(Icons.playlist_add),
                ),
              PopupMenuButton<_Ordem>(
                tooltip: 'Ordenar',
                icon: const Icon(Icons.sort),
                initialValue: _ordem,
                onSelected: (o) => setState(() => _ordem = o),
                itemBuilder: (_) => [
                  for (final o in _Ordem.values)
                    PopupMenuItem(value: o, child: Text(_rotuloOrdem(o))),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        lista.length.toString() + ' produtos na lista',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: context.cores.onSurfaceVariant),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProdutoFormScreen(
                            lojaInicial: widget.loja == true,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('Cadastrar'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: TextField(
                  onChanged: (v) => setState(() => _busca = v),
                  decoration: InputDecoration(
                    hintText: 'Buscar produto, código ou local',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      tooltip: 'Escanear código de barras',
                      icon: const Icon(Icons.qr_code_scanner),
                      onPressed: () => escanearEAbrir(
                        context,
                        lojaInicial: widget.loja == true,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(16) + 30,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    for (final f in {
                      FiltroEstoque.todos,
                      FiltroEstoque.vencendo,
                      FiltroEstoque.vencidos,
                      FiltroEstoque.emFalta,
                      if (_filtro == FiltroEstoque.acabando ||
                          _filtro == FiltroEstoque.zerados)
                        _filtro,
                    })
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          selectedColor: context.cores.primary,
                          labelStyle: TextStyle(
                            color: _filtro == f
                                ? context.cores.onPrimary
                                : context.cores.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                          label: Text(switch (f) {
                            FiltroEstoque.todos => 'Todos ${produtos.length}',
                            FiltroEstoque.vencendo =>
                              'Vencendo ${produtos.where(_venceLogo).length}',
                            FiltroEstoque.emFalta =>
                              'Em falta ${produtos.where((p) => p.situacao != SituacaoEstoque.normal).length}',
                            _ => _rotuloFiltro(f),
                          }),
                          selected: _filtro == f,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _filtro = f),
                        ),
                      ),
                  ],
                ),
              ),
              if (todasCategorias.isNotEmpty || locais.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      if (todasCategorias.isNotEmpty)
                        ActionChip(
                          avatar: const Icon(Icons.category_outlined, size: 18),
                          label: Text(_categoria ?? 'Categorias'),
                          onPressed: () => _escolherCategoria(todasCategorias),
                        ),
                      const SizedBox(width: 8),
                      if (locais.isNotEmpty)
                        PopupMenuButton<String>(
                          tooltip: 'Filtrar por localização',
                          onSelected: (v) => setState(() => _local = v),
                          itemBuilder: (_) => [
                            for (final l in locais)
                              PopupMenuItem(value: l, child: Text(l)),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(_local ?? 'Localizações'),
                          ),
                        ),
                      if (_local != null ||
                          _categoria != null ||
                          _filtro != FiltroEstoque.todos)
                        IconButton(
                          tooltip: 'Limpar filtros',
                          icon: const Icon(Icons.filter_alt_off_outlined),
                          onPressed: () => setState(() {
                            _local = null;
                            _categoria = null;
                            _filtro = FiltroEstoque.todos;
                          }),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: produtos.length == 0
                    ? EstadoVazio(
                        icone: Icons.inventory_2_outlined,
                        titulo: 'Nenhum produto ainda',
                        texto: widget.loja == true
                            ? 'Cadastre um produto na loja ou altere a área de um produto existente.'
                            : 'Cadastre um produto ou importe uma lista de estoque.',
                      )
                    : lista.isEmpty
                    ? EstadoVazio(
                        icone: Icons.search_off,
                        titulo: 'Nenhum produto encontrado',
                        texto: 'Mude a busca ou o filtro.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 104),
                        itemCount: categorias.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          final categoria = categorias[i];
                          final aberto =
                              !_recolhidas.contains(categoria) ||
                              _busca.isNotEmpty;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  categoria,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: context.cores.onSurfaceVariant,
                                  ),
                                ),
                                trailing: Icon(
                                  aberto
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                ),
                                onTap: () => setState(() {
                                  if (!_recolhidas.remove(categoria))
                                    _recolhidas.add(categoria);
                                }),
                              ),
                              if (aberto)
                                CartaoPainel(
                                  padding: EdgeInsets.zero,
                                  child: Column(
                                    children: [
                                      for (final (indice, produto)
                                          in grupos[categoria]!.indexed) ...[
                                        if (indice > 0)
                                          const Divider(
                                            height: 1,
                                            indent: 12,
                                            endIndent: 12,
                                          ),
                                        ProdutoTile(
                                          produto: produto,
                                          compacto: true,
                                          loja: widget.loja,
                                          saldoVisivel: widget.loja == true
                                              ? produto.saldoLoja
                                              : widget.loja == false
                                              ? produto.saldoEstoque
                                              : null,
                                          onTap: () => Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  ProdutoDetalheScreen(
                                                    produto: produto,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BuscaCategoria extends SearchDelegate<String?> {
  _BuscaCategoria(this.categorias)
    : super(searchFieldLabel: 'Buscar categoria');

  final Iterable<String> categorias;

  @override
  List<Widget> buildActions(BuildContext context) => [
    IconButton(
      tooltip: 'Limpar busca',
      icon: const Icon(Icons.clear),
      onPressed: () => query = '',
    ),
  ];

  @override
  Widget buildLeading(BuildContext context) =>
      BackButton(onPressed: () => close(context, null));

  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);

  @override
  Widget buildSuggestions(BuildContext context) {
    final busca = query.trim().toLowerCase();
    return ListView(
      children: [
        if (busca.isEmpty)
          ListTile(
            title: const Text('Todas as categorias'),
            onTap: () => close(context, ''),
          ),
        for (final categoria in categorias)
          if (categoria.toLowerCase().contains(busca))
            ListTile(
              title: Text(categoria),
              onTap: () => close(context, categoria),
            ),
      ],
    );
  }
}
