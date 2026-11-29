import 'dart:typed_data';

typedef PrecoLido = ({double valor, String trecho});

class FotoCadastro {
  const FotoCadastro({required this.imagem, required this.texto});

  final Uint8List imagem;
  final String texto;

  List<PrecoLido> get precos {
    final resultado = <PrecoLido>[];
    final numeros = RegExp(
      r'(?:(R\s*\$\s*)\b(\d{1,3}(?:\.\d{3})+|\d+)\s*[,\.]\s*(\d{2})\b|\b(\d{1,3}(?:\.\d{3})+|\d+)\s*,\s*(\d{2})\b)',
      caseSensitive: false,
    );
    final linhas = texto.replaceAllMapped(
      RegExp(r'(R[ \t]*\$)[ \t]*\r?\n[ \t]*(?=\d)', caseSensitive: false),
      (m) => '${m[1]} ',
    );
    final rotulado = RegExp(
      r'^\s*(?:pre[çc]o(?:\s+de\s+venda)?|venda|valor|R\s*\$)\s*[:=]?\s*(?:R\s*\$\s*)?(\d{1,7})(?:\s*[.,]\s*(\d{2}))?\s*$',
      caseSensitive: false,
    );
    for (final linha in linhas.split('\n')) {
      final etiqueta = rotulado.firstMatch(linha);
      if (etiqueta != null) {
        final valor = double.parse('${etiqueta[1]}.${etiqueta[2] ?? '00'}');
        resultado.add((valor: valor, trecho: linha.trim()));
        continue;
      }
      for (final m in numeros.allMatches(linha)) {
        final antes = linha.substring(0, m.start).toLowerCase();
        final depois = linha.substring(m.end).trimLeft().toLowerCase();
        if (RegExp(r'[/.,\d]$').hasMatch(antes) ||
            depois.startsWith('/') ||
            (m[1] == null &&
                RegExp(r'^(kg|mg|ml|g|l|cm|mm|%)\b').hasMatch(depois)) ||
            RegExp(r'\d+\s*[x×]\s*$').hasMatch(antes) ||
            (m[1] == null &&
                RegExp(r'parcel|prestaç').hasMatch(linha.toLowerCase()))) {
          continue;
        }
        final inteiro = (m[2] ?? m[4]!).replaceAll('.', '');
        final centavos = m[3] ?? m[5]!;
        final valor = double.tryParse(inteiro + '.' + centavos);
        if (valor != null && valor.isFinite && valor <= 9999999) {
          final candidato = (valor: valor, trecho: linha.trim());
          if (!resultado.contains(candidato)) resultado.add(candidato);
        }
      }
    }
    return resultado;
  }
}
