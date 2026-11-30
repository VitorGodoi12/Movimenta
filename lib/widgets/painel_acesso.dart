import 'package:flutter/material.dart';
import 'package:stokio/widgets/marca_stokio.dart';
import 'package:stokio/widgets/resumo_destaque.dart';

class PainelAcesso extends StatelessWidget {
  const PainelAcesso({
    super.key,
    required this.titulo,
    required this.descricao,
    required this.child,
  });

  final String titulo;
  final String descricao;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: MarcaStokio(altura: 32),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    titulo,
                    style: tema.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ResumoDestaque(
                    rotulo: 'Movimenta',
                    valor: 'Acesso ao mercado',
                    detalhe: descricao,
                  ),
                  const SizedBox(height: 16),
                  child,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
