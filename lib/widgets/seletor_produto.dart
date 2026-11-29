import 'package:flutter/material.dart';
import 'package:stokio/models/produto.dart';
import 'package:stokio/utils/codigo_produto.dart';
import 'package:stokio/utils/formatadores.dart';
import 'package:stokio/widgets/estado_vazio.dart';

Future<Produto?> selecionarProduto(
  BuildContext context,
  Iterable<Produto> produtos, {
  String titulo = 'Escolher produto',
  bool mostrarPreco = false,
}) {
  final ordenados = produtos.toList()
    ..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
  return showModalBottomSheet<Produto>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _Seletor(ordenados, titulo, mostrarPreco),
  );
}

class _Seletor extends StatefulWidget {
  const _Seletor(this.produtos, this.titulo, this.mostrarPreco);

  final List<Produto> produtos;
  final String titulo;
  final bool mostrarPreco;

  @override
  State<_Seletor> createState() => _SeletorState();
}

class _SeletorState extends State<_Seletor> {
  String _busca = '';

  @override
  Widget build(BuildContext context) {
    final buscaCodigo = chaveCodigoProduto(_busca);
    final encontrados = widget.produtos.where((p) {
      final codigo = p.codigoBarras?.toLowerCase() ?? '';
      return '${p.nome} ${p.categoria}'.toLowerCase().contains(_busca) ||
          codigo.contains(_busca) ||
          chaveCodigoProduto(codigo) == buscaCodigo;
    }).toList();
    return FractionallySizedBox(
      heightFactor: 0.86,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.titulo,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      onChanged: (valor) =>
                          setState(() => _busca = valor.trim().toLowerCase()),
                      decoration: const InputDecoration(
                        labelText: 'Nome, categoria ou código',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: encontrados.isEmpty
                    ? EstadoVazio(
                        icone: Icons.search_off,
                        titulo: 'Nenhum produto encontrado',
                        texto: widget.produtos.isEmpty
                            ? 'Não há produtos disponíveis para esta operação.'
                            : 'Confira o nome ou o código digitado.',
                      )
                    : ListView.builder(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: encontrados.length,
                        itemBuilder: (context, i) {
                          final p = encontrados[i];
                          return ListTile(
                            title: Text(p.nome),
                            subtitle: Text(
                              'Estoque: ${p.saldoEstoque} · Loja: ${p.saldoLoja} ${p.unidade}',
                            ),
                            trailing: widget.mostrarPreco
                                ? Text(formatarPreco(p.preco))
                                : const Icon(Icons.chevron_right),
                            onTap: () => Navigator.pop(context, p),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
