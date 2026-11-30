import 'package:stokio/utils/entrada_rapida.dart';

import 'dart:typed_data';

typedef DataLida = ({DateTime data, String trecho});

typedef PrecoLido = ({double valor, String trecho});

class FotoCadastro {
  const FotoCadastro({required this.imagem, required this.texto});

  final Uint8List imagem;
  final String texto;

  List<DataLida> get validades {
    final datas = RegExp(
      r'\b\d{2}\s*[/.-]\s*\d{2}\s*[/.-]\s*(?:\d{4}|\d{2})\b',
    );
    final rotulos = RegExp(
      r'\b(?:VAL(?:IDADE)?|VENC(?:IMENTO)?|FAB(?:RICACAO|RICAÇÃO)?)\b',
      caseSensitive: false,
    );
    final encontrados = <DataLida>[];
    final preferidos = <DataLida>[];
    var inicio = 0;
    for (final m in datas.allMatches(texto)) {
      final rotulo = rotulos
          .allMatches(texto.substring(inicio, m.start))
          .lastOrNull;
      inicio = m.end;
      final nome = rotulo?[0]?.toUpperCase();
      if (nome?.startsWith('FAB') == true) continue;
      final data = lerDataBrasileira(
        m[0]!.replaceAll(RegExp(r'\s'), '').replaceAll(RegExp(r'[.-]'), '/'),
      );
      if (data == null) continue;
      final candidato = (
        data: data,
        trecho: nome == null ? m[0]! : '$nome ${m[0]}',
      );
      if (nome == null) {
        encontrados.add(candidato);
      } else {
        preferidos.add(candidato);
      }
    }
    return preferidos.isEmpty ? encontrados : preferidos;
  }

  List<PrecoLido> get precos {
    final resultado = <PrecoLido>[];
    final numeros = RegExp(
      r'(?:(R\s*\$\s*)\b(\d{1,3}(?:\.\d{3})+|\d+)\s*[,\.]\s*(\d{2})\b|\b(\d{1,3}(?:\.\d{3})+|\d+)\s*[,\.]\s*(\d{2})\b)',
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
      final semMoeda = RegExp(r'^\s*\d{1,7}[.,]\d{2}\s*$').hasMatch(linha);
      if (semMoeda) {
        final valor = lerReais(linha);
        if (valor != null) resultado.add((valor: valor, trecho: linha.trim()));
        continue;
      }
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
            RegExp(r'^[./-]\s*\d').hasMatch(depois) ||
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
