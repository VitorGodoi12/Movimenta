import 'dart:typed_data';

enum FinalidadeFoto { produto, validade, preco }

typedef ValidadeLida = ({DateTime data, String rotulo});
typedef PrecoLido = ({double valor, String trecho});

class FotoCadastro {
  const FotoCadastro({
    required this.imagem,
    required this.texto,
    required this.codigos,
  });

  final Uint8List imagem;
  final String texto;
  final List<String> codigos;

  List<ValidadeLida> get validades {
    final rotulos = RegExp(
      r'\b(val(?:idade)?|venc(?:imento)?|exp(?:ira(?:ção|cao)?)?|fab(?:rica(?:ção|cao)?)?|mfg|lote|lot)\b',
      caseSensitive: false,
    );
    final datas = RegExp(
      r'\b(\d{1,2})\s*[/.-]\s*(\d{1,2})\s*[/.-]\s*(\d{4}|\d{2})\b'
      r'|\b(\d{1,2})\s*[/.-]\s*(\d{4}|\d{2})\b'
      r'|\b(\d{1,2})[ \t]+(\d{1,2})[ \t]+(\d{4}|\d{2})\b',
    );
    final marcacoes = rotulos.allMatches(texto).toList();
    final resultado = <DateTime, (ValidadeLida, int)>{};
    var proximo = 0;
    Match? marcador;
    var vencimentoExplicito = false;
    for (final trecho in datas.allMatches(texto)) {
      while (proximo < marcacoes.length &&
          marcacoes[proximo].end <= trecho.start) {
        marcador = marcacoes[proximo++];
      }
      final anterior = marcador;
      final ligado =
          anterior != null &&
          RegExp(r'^[\s:;.=–-]*$')
              .hasMatch(texto.substring(anterior.end, trecho.start));
      final tipo = ligado ? anterior[0]!.toUpperCase() : '';
      if (tipo.startsWith('FAB') ||
          tipo.startsWith('MFG') ||
          tipo.startsWith('LOT')) {
        continue;
      }
      final prioridade = ligado ? 1 : 0;
      vencimentoExplicito |= ligado;
      final anoTexto = trecho[3] ?? trecho[5] ?? trecho[8]!;
      // Uma data curta como 05/12 só significa mês/ano se houver rótulo.
      if (prioridade == 0 &&
          (trecho[6] != null || (trecho[4] != null && anoTexto.length == 2)))
        continue;
      final ano = int.parse(anoTexto) + (anoTexto.length == 2 ? 2000 : 0);
      final mes = int.parse(trecho[2] ?? trecho[4] ?? trecho[7]!);
      if (ano < 1900 || ano > 2199 || mes < 1 || mes > 12) continue;
      final diaTexto = trecho[1] ?? trecho[6];
      final dia = diaTexto == null ? null : int.parse(diaTexto);
      final data = dia == null
          ? DateTime(ano, mes + 1, 0)
          : DateTime(ano, mes, dia);
      if (data.month != mes || (dia != null && data.day != dia)) continue;
      final rotulo = ligado ? '$tipo ${trecho[0]}' : trecho[0]!;
      if ((resultado[data]?.$2 ?? -1) < prioridade) {
        resultado[data] = ((data: data, rotulo: rotulo), prioridade);
      }
    }
    final candidatos = resultado.values
        .where((item) => !vencimentoExplicito || item.$2 == 1)
        .map((item) => item.$1)
        .toList();
    return candidatos..sort((a, b) => b.data.compareTo(a.data));
  }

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

  String get consulta {
    final linhas = texto
        .split('\n')
        .map((s) => s.trim())
        .where(
          (s) => s.length >= 3 && RegExp(r'\p{L}', unicode: true).hasMatch(s),
        );
    return linhas.take(3).join(' ');
  }

  int? get unidadesPorVolume {
    final correspondencia = RegExp(
      r'\b(\d{1,3})\s*(?:un(?:id(?:ades?)?)?|garrafas?|latas?)\b',
      caseSensitive: false,
    ).firstMatch(texto);
    return int.tryParse(correspondencia?[1] ?? '');
  }
}
