import 'package:flutter/material.dart';
import 'package:stokio/theme/app_theme.dart';

class NavegacaoMovimenta extends StatelessWidget {
  const NavegacaoMovimenta({
    super.key,
    required this.indice,
    required this.selecionar,
    required this.ler,
  });

  final int indice;
  final ValueChanged<int> selecionar;
  final VoidCallback ler;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: NavigationBar(
        backgroundColor: cores.surface,
        indicatorColor: cores.primaryContainer,
        height: 72,
        selectedIndex: indice,
        onDestinationSelected: (aba) => aba == 2 ? ler() : selecionar(aba),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Estoque',
          ),
          NavigationDestination(
            icon: _AtalhoLeitor(),
            selectedIcon: _AtalhoLeitor(),
            label: 'Leitor',
          ),
          NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront),
            label: 'Loja',
          ),
          NavigationDestination(
            icon: Icon(Icons.more_horiz),
            selectedIcon: Icon(Icons.more_horiz),
            label: 'Mais',
          ),
        ],
      ),
    );
  }
}

class _AtalhoLeitor extends StatelessWidget {
  const _AtalhoLeitor();

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).brightness == Brightness.dark
        ? AppCores.roxoAcaoEscuro
        : AppCores.roxoAcao;
    return Container(
      width: 48,
      height: 41,
      decoration: BoxDecoration(
        color: cor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: cor.withValues(alpha: 0.32),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: const Icon(Icons.qr_code_scanner, color: Colors.white, size: 21),
    );
  }
}
