import 'package:stokio/models/posicao_produto.dart';

class DistribuicaoProduto {
  DistribuicaoProduto(Iterable<PosicaoProduto> origem)
    : _posicoes = consolidarPosicoes(origem);

  List<PosicaoProduto> _posicoes;
  List<PosicaoProduto> get posicoes => List.unmodifiable(_posicoes);

  int total(bool loja, {bool comLocal = false}) => _posicoes
      .where((p) => p.loja == loja && (!comLocal || p.local != null))
      .fold(0, (q, p) => q + p.quantidade);

  int disponivel(EnderecoProduto endereco, {bool semValidade = false}) =>
      _posicoes
          .where(
            (p) =>
                p.endereco == endereco && (!semValidade || p.validade == null),
          )
          .fold(0, (q, p) => q + p.quantidade);

  bool ajustarAutomaticamente(bool loja, int saldo) {
    final diferenca = saldo - total(loja);
    if (diferenca == 0) return true;
    if (diferenca > 0) {
      _posicoes = consolidarPosicoes([
        ..._posicoes,
        PosicaoProduto(loja: loja, quantidade: diferenca),
      ]);
      return true;
    }
    return retirar((loja: loja, local: null), -diferenca, semValidade: true);
  }

  bool retirar(
    EnderecoProduto endereco,
    int quantidade, {
    bool semValidade = false,
  }) => _redistribuir(
    endereco,
    quantidade,
    destino: null,
    semValidade: semValidade,
  );

  bool mover(EnderecoProduto endereco, String? local, int quantidade) =>
      _redistribuir(
        endereco,
        quantidade,
        destino: (loja: endereco.loja, local: local),
      );

  bool datar(EnderecoProduto endereco, DateTime data, int quantidade) =>
      _redistribuir(
        endereco,
        quantidade,
        destino: endereco,
        semValidade: true,
        validade: data,
      );

  bool _redistribuir(
    EnderecoProduto endereco,
    int quantidade, {
    required EnderecoProduto? destino,
    bool semValidade = false,
    DateTime? validade,
  }) {
    if (quantidade <= 0 ||
        quantidade > disponivel(endereco, semValidade: semValidade))
      return false;
    var restante = quantidade;
    final novas = <PosicaoProduto>[];
    for (final p in _posicoes) {
      final q = p.endereco == endereco && (!semValidade || p.validade == null)
          ? restante.clamp(0, p.quantidade)
          : 0;
      restante -= q;
      if (p.quantidade > q) novas.add(p.comQuantidade(p.quantidade - q));
      if (q > 0 && destino != null) {
        novas.add(
          PosicaoProduto(
            loja: destino.loja,
            local: destino.local,
            quantidade: q,
            validade: validade ?? p.validade,
          ),
        );
      }
    }
    _posicoes = consolidarPosicoes(novas);
    return true;
  }

  void corrigirValidade(PosicaoProduto posicao, DateTime? data) {
    _posicoes = consolidarPosicoes([
      for (final p in _posicoes)
        if (identical(p, posicao))
          PosicaoProduto(
            loja: p.loja,
            local: p.local,
            quantidade: p.quantidade,
            validade: data,
          )
        else
          p,
    ]);
  }

  void retirarDaPosicao(PosicaoProduto posicao, int quantidade) {
    if (quantidade <= 0 || quantidade > posicao.quantidade) return;
    _posicoes = consolidarPosicoes([
      for (final p in _posicoes)
        if (identical(p, posicao))
          p.comQuantidade(p.quantidade - quantidade)
        else
          p,
    ]);
  }
}
