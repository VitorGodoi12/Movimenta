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
    await tester.tap(find.text('Cadastrar'));
    await tester.pumpAndSettle();
    final campos = find.byType(TextFormField);
    await tester.enterText(campos.at(0), 'Vitor');
    await tester.enterText(campos.at(1), 'Loja Teste');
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
    expect(find.text('Configurações e backup'), findsOneWidget);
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
    await tester.tap(find.widgetWithText(NavigationDestination, 'Operações'));
    await tester.pumpAndSettle();
    expect(find.text('Ler código'), findsOneWidget);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Loja'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Loja'), findsOneWidget);
    await tester.tap(find.text('Cadastrar'));
    await tester.pumpAndSettle();
    expect(find.text('Fotografar preço'), findsOneWidget);
    expect(find.text('Fotografar validade'), findsNothing);
    expect(find.text('Fotografar produto'), findsNothing);
    expect(
      tester
          .widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>))
          .selected,
      {true},
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mais'));
    await tester.pumpAndSettle();
    expect(find.text('Configurações e backup'), findsOneWidget);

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
    expect(find.text('Cadastrar'), findsOneWidget);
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
}
