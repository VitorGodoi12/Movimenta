import 'package:flutter/material.dart';
import 'package:stokio/models/foto_cadastro.dart';

class FichaFotos extends StatelessWidget {
  const FichaFotos({
    super.key,
    required this.fotoPreco,
    required this.ocupado,
    required this.capturarPreco,
    required this.catalogo,
    required this.bipar,
  });

  final FotoCadastro? fotoPreco;
  final bool ocupado;
  final VoidCallback capturarPreco;
  final VoidCallback catalogo;
  final VoidCallback bipar;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        onPressed: ocupado ? null : catalogo,
        icon: const Icon(Icons.inventory_2_outlined),
        label: const Text('Usar catálogo de produtos'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: ocupado ? null : bipar,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Bipar código de barras'),
      ),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        enabled: !ocupado,
        onTap: ocupado ? null : capturarPreco,
        leading: fotoPreco == null
            ? const Icon(Icons.camera_alt_outlined)
            : ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  fotoPreco!.imagem,
                  cacheWidth: 156,
                  width: 52,
                  height: 52,
                  fit: BoxFit.cover,
                ),
              ),
        title: const Text('Fotografar preço'),
        subtitle: Text(
          fotoPreco == null
              ? 'Enquadre um preço com os centavos visíveis.'
              : 'Toque para refazer',
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
      if (ocupado)
        const LinearProgressIndicator(semanticsLabel: 'Analisando foto'),
    ],
  );
}
