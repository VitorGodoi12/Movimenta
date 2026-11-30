import 'package:flutter/material.dart';

class ResumoDestaque extends StatelessWidget {
  const ResumoDestaque({
    super.key,
    required this.rotulo,
    required this.valor,
    this.detalhe,
    this.onTap,
  });

  final String rotulo;
  final String valor;
  final String? detalhe;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    return Material(
      color: cores.primaryContainer,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: -34,
              top: -40,
              child: ExcludeSemantics(
                child: Icon(
                  Icons.blur_circular,
                  size: 142,
                  color: cores.primary.withValues(alpha: .17),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    rotulo,
                    style: tema.textTheme.labelLarge?.copyWith(
                      color: cores.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    valor,
                    style: tema.textTheme.headlineMedium?.copyWith(
                      color: cores.onPrimaryContainer,
                      fontWeight: FontWeight.w800,
                      height: 1.12,
                    ),
                  ),
                  if (detalhe case final texto?) ...[
                    const SizedBox(height: 6),
                    Text(
                      texto,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: cores.onPrimaryContainer,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
