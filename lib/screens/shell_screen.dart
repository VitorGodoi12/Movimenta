import 'package:stokio/widgets/navegacao_movimenta.dart';
import 'package:stokio/screens/estoque/importar_estoque_screen.dart';
import 'package:stokio/screens/scanner/fluxo_scanner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stokio/screens/alertas/alertas_screen.dart';
import 'package:stokio/screens/configuracoes/configuracoes_screen.dart';
import 'package:stokio/screens/estoque/estoque_screen.dart';
import 'package:stokio/screens/fornecedores/fornecedores_screen.dart';
import 'package:stokio/screens/historico/historico_screen.dart';
import 'package:stokio/screens/home/home_screen.dart';
import 'package:stokio/screens/inventario/inventario_screen.dart';
import 'package:stokio/screens/perfil/perfil_screen.dart';
import 'package:stokio/screens/operacoes_screen.dart';
import 'package:stokio/services/exportacao_service.dart';
import 'package:stokio/theme/app_theme.dart';
import 'package:stokio/widgets/cartao_painel.dart';
import 'package:stokio/widgets/avatar_perfil.dart';
import 'package:stokio/services/perfil_service.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key, this.gestao});
  final WidgetBuilder? gestao;

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _indice = 0;
  final _menu = GlobalKey<ScaffoldState>();

  void _ir(int indice) {
    if (_indice == indice) return;
    HapticFeedback.selectionClick();
    setState(() => _indice = indice);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _indice == 0,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) _ir(0);
      },
      child: Scaffold(
        key: _menu,
        drawerEnableOpenDragGesture: _indice == 0,
        drawer: Drawer(
          child: SafeArea(
            child: _MaisScreen(
              fecharMenu: () => _menu.currentState?.closeDrawer(),
              gestao: widget.gestao,
            ),
          ),
        ),
        body: IndexedStack(
          index: _indice,
          children: [
            HomeScreen(
              abrirAba: _ir,
              abrirMenu: () => _menu.currentState?.openDrawer(),
            ),
            const EstoqueScreen(loja: false),
            const SizedBox.shrink(),
            const EstoqueScreen(loja: true),
            _MaisScreen(gestao: widget.gestao),
          ],
        ),
        bottomNavigationBar: NavegacaoMovimenta(
          indice: _indice,
          selecionar: _ir,
          ler: () => escanearEAbrir(context, lojaInicial: _indice == 3),
        ),
      ),
    );
  }
}

class _MaisScreen extends StatelessWidget {
  const _MaisScreen({this.fecharMenu, this.gestao});
  final WidgetBuilder? gestao;
  final VoidCallback? fecharMenu;

  Future<void> _exportar(BuildContext context) async {
    final estoqueCsv = await showDialog<bool>(
      context: context,
      builder: (dialogo) => SimpleDialog(
        title: const Text('Exportar CSV'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogo, true),
            child: const Text('Estoque'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogo, false),
            child: const Text('Histórico'),
          ),
        ],
      ),
    );
    if (estoqueCsv == null) return;
    await ExportacaoService.compartilhar(
      estoqueCsv ? 'estoque-movimenta.csv' : 'historico-movimenta.csv',
      estoqueCsv
          ? ExportacaoService.csvEstoque()
          : ExportacaoService.csvHistorico(),
    );
  }

  @override
  Widget build(BuildContext context) {
    void abrir(Widget tela) {
      fecharMenu?.call();
      Navigator.push<void>(context, MaterialPageRoute(builder: (_) => tela));
    }

    final grupos = <(String, List<(IconData, String, VoidCallback)>)>[
      (
        'Acompanhamento',
        [
          (
            Icons.swap_horiz_rounded,
            'Operações',
            () => abrir(const OperacoesScreen()),
          ),
          (
            Icons.history_rounded,
            'Histórico e resumo',
            () => abrir(const HistoricoScreen()),
          ),
          (
            Icons.notifications_outlined,
            'Alertas de estoque e validade',
            () => abrir(const AlertasScreen()),
          ),
          (
            Icons.fact_check_outlined,
            'Inventário guiado',
            () => abrir(const InventarioScreen()),
          ),
        ],
      ),
      (
        'Organização',
        [
          (
            Icons.local_shipping_outlined,
            'Fornecedores',
            () => abrir(const FornecedoresScreen()),
          ),
          (
            Icons.file_open_outlined,
            'Importar estoque pronto',
            () => abrir(const ImportarEstoqueScreen()),
          ),
          (
            Icons.table_chart_outlined,
            'Exportar CSV',
            () {
              fecharMenu?.call();
              _exportar(context);
            },
          ),
        ],
      ),
      if (gestao != null)
        (
          'Mercado',
          [
            (
              Icons.store_outlined,
              'Equipe e mercado',
              () => abrir(Builder(builder: gestao!)),
            ),
          ],
        ),
      (
        'Preferências',
        [
          (
            Icons.settings_outlined,
            'Configurações e backup',
            () => abrir(ConfiguracoesScreen(gestao: gestao != null)),
          ),
        ],
      ),
    ];
    final lista = ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
      children: [
        if (fecharMenu != null)
          ListenableBuilder(
            listenable: perfil,
            builder: (context, _) {
              final cliente = perfil.cliente;
              return CartaoPainel(
                padding: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.all(12),
                  leading: AvatarPerfil(cliente: cliente),
                  title: Text(
                    cliente?.nomeExibicao ?? 'Meu perfil',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text('Editar perfil'),
                  trailing: const Icon(Icons.edit_outlined, size: 20),
                  onTap: () => abrir(const PerfilScreen()),
                ),
              );
            },
          ),
        for (final (titulo, destinos) in grupos) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
            child: Text(titulo, style: Theme.of(context).textTheme.titleSmall),
          ),
          CartaoPainel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, (icone, rotulo, acao)) in destinos.indexed) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 54, endIndent: 14),
                  ListTile(
                    leading: Icon(icone, color: context.cores.primary),
                    title: Text(rotulo),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                    onTap: acao,
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
    if (fecharMenu != null) return lista;
    return Scaffold(
      appBar: AppBar(title: const Text('Mais')),
      body: lista,
    );
  }
}
