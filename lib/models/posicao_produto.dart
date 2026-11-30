typedef EnderecoProduto = ({bool loja, String? local});

class PosicaoProduto {
  const PosicaoProduto({
    required this.loja,
    required this.quantidade,
    this.local,
    this.validade,
  });

  final bool loja;
  final int quantidade;
  final String? local;
  final DateTime? validade;

  EnderecoProduto get endereco => (loja: loja, local: local);

  PosicaoProduto comQuantidade(int quantidade) => PosicaoProduto(
    loja: loja,
    quantidade: quantidade,
    local: local,
    validade: validade,
  );

  Map<String, dynamic> toJson() => {
    'loja': loja,
    'quantidade': quantidade,
    'local': local,
    'validade': validade?.toIso8601String(),
  };

  factory PosicaoProduto.fromJson(Map<String, dynamic> dados) => PosicaoProduto(
    loja: dados['loja'] == true,
    quantidade: (dados['quantidade'] as num).toInt(),
    local: dados['local'] as String?,
    validade: DateTime.tryParse(dados['validade'] as String? ?? ''),
  );
}

int compararValidades(DateTime? a, DateTime? b) {
  if (a == null) return b == null ? 0 : 1;
  return b == null ? -1 : a.compareTo(b);
}

List<PosicaoProduto> consolidarPosicoes(Iterable<PosicaoProduto> posicoes) {
  final totais = <(bool, String?, DateTime?), int>{};
  for (final p in posicoes) {
    if (p.quantidade > 0) {
      final chave = (p.loja, p.local, p.validade);
      totais.update(
        chave,
        (q) => q + p.quantidade,
        ifAbsent: () => p.quantidade,
      );
    }
  }
  return [
    for (final MapEntry(key: (loja, local, data), value: quantidade)
        in totais.entries)
      PosicaoProduto(
        loja: loja,
        quantidade: quantidade,
        local: local,
        validade: data,
      ),
  ]..sort((a, b) {
    final data = compararValidades(a.validade, b.validade);
    if (data != 0) return data;
    if (a.loja != b.loja) return a.loja ? 1 : -1;
    return (a.local ?? '').compareTo(b.local ?? '');
  });
}
