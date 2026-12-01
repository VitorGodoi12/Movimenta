import 'package:stokio/screens/estoque/produto_form_screen.dart';
import 'package:stokio/models/movimentacao.dart';
import 'package:stokio/models/cliente.dart';
import 'package:stokio/widgets/cartao_painel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stokio/app.dart';
import 'package:stokio/screens/estoque/estoque_screen.dart';
import 'package:stokio/services/estoque_service.dart';
import 'package:stokio/services/armazenamento.dart';
import 'package:stokio/services/perfil_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Cria o perfil local e abre o estoque', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Armazenamento.iniciar();
    await perfil.carregar();
    await tester.pumpWidget(const StokioApp());
    await tester.pumpAndSettle();

    expect(find.text('Entrar'), findsOneWidget);
    await tester.tap(find.text('Criar conta'));
    await tester.pumpAndSettle();
    final campos = find.byType(TextFormField);
    await tester.enterText(campos.at(0), 'Vitor');
    await tester.enterText(campos.at(1), 'teste@example.com');
    await tester.enterText(campos.at(2), '1134567890');
    await tester.enterText(campos.at(3), 'Loja Teste');
    final comecar = find.text('Criar perfil');
    await tester.ensureVisible(comecar);
    await tester.tap(comecar);
    await tester.pumpAndSettle();

    expect(find.text('Criar perfil'), findsNothing);
    Size painel(String titulo) => tester.getSize(
      find.ancestor(of: find.text(titulo), matching: find.byType(CartaoPainel)),
    );
    expect(painel('Produtos'), painel('Valor em estoque'));
    expect(painel('Produtos'), painel('Abaixo do mínimo'));
    expect(painel('Produtos'), painel('Movimentos de hoje'));
    await tester.tap(find.byTooltip('Abrir menu do perfil'));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    expect(find.text('Operações'), findsOneWidget);
    await tester.tap(find.text('Editar perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Meu perfil'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Apelido no app (opcional)'),
      'Vitinho',
    );
    await tester.tap(find.text('Azul'));
    final salvar = find.text('Salvar perfil');
    await tester.ensureVisible(salvar);
    await tester.tap(salvar);
    await tester.pumpAndSettle();
    expect(find.text('Olá, Vitinho'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Estoque'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(NavigationDestination, 'Estoque'), findsWidgets);
    expect(
      find.widgetWithText(NavigationDestination, 'Leitor'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(NavigationDestination, 'Loja'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Loja'), findsOneWidget);
    await tester.tap(find.text('Cadastrar'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Fotografar preço'), findsOneWidget);
    expect(find.text('Adicionar validade'), findsOneWidget);
    expect(find.text('Fotografar produto'), findsNothing);
    expect(
      tester
          .state<FormFieldState<int>>(
            find.byKey(const ValueKey('produto-destino')),
          )
          .value,
      1,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    expect(find.text('Operações'), findsOneWidget);

    final perfilRecarregado = PerfilService();
    addTearDown(perfilRecarregado.dispose);
    await perfilRecarregado.carregar();
    expect(perfilRecarregado.cliente?.estabelecimento, 'Loja Teste');
    expect(perfilRecarregado.cliente?.apelido, 'Vitinho');
    expect(perfilRecarregado.cliente?.corAvatar, 1);
  });

  testWidgets('Confere uma lista e importa pelo menu do estoque', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await Armazenamento.iniciar();
    await tester.pumpWidget(const MaterialApp(home: EstoqueScreen()));
    await tester.tap(find.byTooltip('Importar lista de estoque'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      '1 cx salsicha\n0 X Itaipava 350',
    );
    await tester.tap(find.text('Conferir lista'));
    await tester.pumpAndSettle();

    expect(estoque.produtos, isEmpty);
    expect(find.text('Bebidas'), findsOneWidget);
    expect(find.text('Salgados e congelados'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '12');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Importar 2 produtos'));
    await tester.pumpAndSettle();
    expect(estoque.produtos, hasLength(2));
    expect(
      estoque.produtos.firstWhere((p) => p.nome == 'SALSICHA').quantidade,
      12,
    );
    expect(find.text('Cervejas'), findsWidgets);
    expect(find.text('Salgados e congelados'), findsWidgets);
  });

  testWidgets('Primeira entrada aparece com um perfil restaurado', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await Armazenamento.iniciar();
    await perfil.definirCliente(
      const Cliente(nome: 'Vitor', estabelecimento: 'Mercado recuperado'),
    );
    await tester.pumpWidget(const StokioApp());
    await tester.pumpAndSettle();
    expect(find.text('Mercado recuperado'), findsOneWidget);
    expect(find.text('Criar conta'), findsOneWidget);
    expect(find.text('Olá, Vitor'), findsNothing);
    expect(find.text('Restaurar backup copiado'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    final continuar = find.text('Entrar');
    await tester.ensureVisible(continuar);
    await tester.tap(continuar);
    await tester.pumpAndSettle();
    expect(find.text('Olá, Vitor'), findsOneWidget);
    expect(perfil.cliente?.estabelecimento, 'Mercado recuperado');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const StokioApp());
    await tester.pumpAndSettle();
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.text('Olá, Vitor'), findsNothing);
  });

  testWidgets('Cadastra e corrige Coca-Cola pelo formulário em tema escuro', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await Armazenamento.iniciar();
    estoque.aplicarJson({'produtos': [], 'historico': [], 'fornecedores': []});
    Future<void> abrir(ProdutoFormScreen tela) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: tela,
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tocar(Finder alvo) async {
      await tester.ensureVisible(alvo);
      await tester.pumpAndSettle();
      await tester.tap(alvo);
      await tester.pumpAndSettle();
    }

    Future<void> digitar(String rotulo, String valor) async {
      final chave = switch (rotulo) {
        'Nome do produto' => 'produto-nome',
        'Categoria' => 'produto-categoria',
        'Quantidade na loja' => 'produto-quantidade-loja',
        'Preço de venda' => 'produto-preco-venda',
        _ => null,
      };
      final campo = chave == null
          ? find.widgetWithText(TextFormField, rotulo)
          : find.byKey(ValueKey(chave));
      await tester.ensureVisible(campo);
      await tester.enterText(campo, valor);
      await tester.pumpAndSettle();
    }

    Future<void> mover(String local, String quantidade) async {
      await tocar(find.text('Mover para localização'));
      await digitar('Localização de destino', local);
      await digitar('Quantidade', quantidade);
      await tocar(find.text('Aplicar'));
    }

    Future<void> datar(String data, {String? quantidade}) async {
      await tocar(find.text('Adicionar validade'));
      await tocar(find.text('Sem localização').last);
      await tocar(find.text('Geladeira').last);
      await digitar('Data de validade', data);
      if (quantidade != null) await digitar('Quantidade', quantidade);
      await tocar(find.text('Aplicar'));
    }

    await abrir(const ProdutoFormScreen(lojaInicial: true));
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Salvar produto'), findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await digitar('Nome do produto', 'Coca-Cola');
    await digitar('Categoria', 'Refrigerantes');
    await digitar('Quantidade na loja', '20');
    await digitar('Quantidade mínima', '1');
    await mover('Geladeira', '10');
    await mover('Prateleira', '5');
    expect(find.text('15 de 20 unidades distribuídas'), findsOneWidget);
    expect(find.text('Sem localização definida: 5'), findsOneWidget);
    await datar('150327', quantidade: '6');
    await datar('15042027');
    await digitar('Preço de compra', '450');
    await digitar('Preço de venda', '850');
    await tocar(find.text('Salvar produto'));
    final produto = estoque.produtos.single;
    expect(produto.saldoLoja, 20);
    expect(produto.preco, 8.5);

    await abrir(ProdutoFormScreen(produto: produto));
    await digitar('Quantidade atual · Loja', '18');
    expect(find.text('Loja: 20 → 18 unidades (ajuste de −2)'), findsOneWidget);
    await tocar(find.text('Salvar alterações'));
    expect(find.textContaining('Loja · Sem localização'), findsOneWidget);
    await tocar(find.text('Confirmar ajuste'));
    await abrir(ProdutoFormScreen(produto: produto));
    expect(produto.saldoLoja, 18);
    expect(find.text('Sem localização definida: 3'), findsOneWidget);
    expect(
      produto.posicoes!
          .where((p) => p.local == 'Geladeira')
          .map((p) => p.quantidade),
      [6, 4],
    );
    expect(
      estoque.historico
          .where((p) => p.tipo == TipoMovimento.ajuste)
          .single
          .delta,
      -2,
    );
  });
}
