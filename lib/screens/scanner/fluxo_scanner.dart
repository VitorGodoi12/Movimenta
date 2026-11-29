import 'package:flutter/material.dart';
import 'package:stokio/widgets/seletor_produto.dart';
import 'package:stokio/screens/estoque/produto_detalhe_screen.dart';
import 'package:stokio/screens/estoque/produto_form_screen.dart';
import 'package:stokio/screens/scanner/scanner_screen.dart';
import 'package:stokio/services/estoque_service.dart';

Future<void> escanearEAbrir(
  BuildContext context, {
  bool lojaInicial = false,
}) async {
  final codigo = await lerCodigo(context);
  if (codigo == null || !context.mounted) return;

  final produto = estoque.porCodigo(codigo);
  if (produto != null) {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProdutoDetalheScreen(produto: produto)),
    );
    return;
  }

  final semCodigo = estoque.produtos
      .where((p) => p.codigoBarras?.isNotEmpty != true)
      .toList();
  await Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => ProdutoFormScreen(
        codigoInicial: codigo,
        lojaInicial: lojaInicial,
        vincularProduto: semCodigo.isEmpty
            ? null
            : (context) => selecionarProduto(
                context,
                semCodigo,
                titulo: 'Escolher produto sem código',
              ),
      ),
    ),
  );
}
