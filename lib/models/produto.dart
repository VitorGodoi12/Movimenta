import 'package:stokio/models/posicao_produto.dart';
import 'package:stokio/utils/formatadores.dart';

enum SituacaoEstoque { normal, baixo, zerado }

enum SituacaoValidade { semData, ok, vencendo, vencido }

class Produto {
  Produto({
    required this.id,
    required String nome,
    required this.categoria,
    required int quantidade,
    required this.minimo,
    required this.preco,
    this.custo = 0,
    this.unidade = 'un',
    this.codigoBarras,
    DateTime? validade,
    this.validadeSemContagem,
    Map<DateTime?, int>? lotes,
    List<PosicaoProduto>? posicoes,
    this.unidadesPorCaixa = 0,
    this.unidadesPorFardo = 0,
    this.naLoja = false,
    int? saldoLoja,
    this.local,
    this.fornecedorId,
  }) : _nome = nome.trim().toUpperCase(),
       _lotes = lotes == null
           ? {if (quantidade > 0) validade: quantidade}
           : Map.of(lotes),
       _validadeInicial = validade {
    _saldoLoja = (saldoLoja ?? (naLoja ? this.quantidade : 0)).clamp(
      0,
      this.quantidade,
    );
    if (posicoes != null) definirPosicoes(posicoes, preferirLoja: naLoja);
  }

  final String id;
  String _nome;
  String get nome => _nome;
  set nome(String novo) => _nome = novo.trim().toUpperCase();
  String categoria;
  final Map<DateTime?, int> _lotes;
  DateTime? _validadeInicial;
  final DateTime? validadeSemContagem;
  int unidadesPorCaixa;
  int unidadesPorFardo;

  late int _saldoLoja;
  int get saldoLoja => _saldoLoja.clamp(0, quantidade);
  int get saldoEstoque => quantidade - saldoLoja;

  List<PosicaoProduto>? _posicoes;
  List<PosicaoProduto>? get posicoes =>
      _posicoes == null ? null : List.unmodifiable(_posicoes!);

  /// Um registro antigo com lotes nos dois destinos não indica onde vencerão.
  List<PosicaoProduto>? posicoesEditaveis() {
    if (_posicoes != null) return List.of(_posicoes!);
    if (saldoEstoque > 0 &&
        saldoLoja > 0 &&
        _lotes.keys.any((d) => d != null)) {
      return null;
    }
    if (saldoEstoque > 0 && saldoLoja > 0) {
      return [
        PosicaoProduto(loja: false, quantidade: saldoEstoque),
        PosicaoProduto(loja: true, quantidade: saldoLoja),
      ];
    }
    return [
      for (final lote in _lotes.entries)
        PosicaoProduto(
          loja: saldoLoja > 0,
          quantidade: lote.value,
          validade: lote.key,
        ),
    ];
  }

  void definirPosicoes(
    Iterable<PosicaoProduto> novas, {
    bool preferirLoja = false,
  }) {
    final posicoes = consolidarPosicoes(novas);
    _posicoes = posicoes;
    _lotes.clear();
    _saldoLoja = 0;
    for (final p in posicoes) {
      _lotes.update(
        p.validade,
        (q) => q + p.quantidade,
        ifAbsent: () => p.quantidade,
      );
      if (p.loja) _saldoLoja += p.quantidade;
    }
    naLoja = _saldoLoja > 0 || preferirLoja;
  }

  void distribuirSaldo(int loja, {bool preferirLoja = false}) {
    loja = loja.clamp(0, quantidade);
    if (_posicoes case final posicoes? when loja != saldoLoja) {
      final paraLoja = loja > saldoLoja;
      var restante = (loja - saldoLoja).abs();
      final novas = <PosicaoProduto>[];
      for (final p in posicoes) {
        final movido = p.loja == paraLoja ? 0 : restante.clamp(0, p.quantidade);
        restante -= movido;
        if (p.quantidade > movido)
          novas.add(p.comQuantidade(p.quantidade - movido));
        if (movido > 0) {
          novas.add(
            PosicaoProduto(
              loja: paraLoja,
              quantidade: movido,
              validade: p.validade,
            ),
          );
        }
      }
      definirPosicoes(novas, preferirLoja: preferirLoja);
      return;
    }
    _saldoLoja = loja;
    naLoja = _saldoLoja > 0 || preferirLoja;
  }

  Map<DateTime?, int> get lotes => Map.unmodifiable(_lotes);

  int get quantidade =>
      _lotes.values.fold(0, (total, unidades) => total + unidades);

  set quantidade(int total) => alterarSaldo(total - quantidade);

  bool get estoqueEmEmbalagem => const {
    'cx',
    'caixa',
    'caixas',
    'fardo',
    'fardos',
  }.contains(unidade.trim().toLowerCase());

  int fatorEmbalagem(String tipo) {
    if (estoqueEmEmbalagem) return tipo == unidade ? 1 : 0;
    return switch (tipo) {
      'cx' => unidadesPorCaixa,
      'fardo' => unidadesPorFardo,
      _ => tipo == unidade ? 1 : 0,
    };
  }

  Map<DateTime?, int> alterarSaldo(
    int delta, {
    DateTime? vencimento,
    bool? loja,
    String? local,
  }) {
    if (_posicoes case final posicoes?) {
      final mudancas = <DateTime?, int>{};
      if (delta > 0) {
        final data = vencimento == null
            ? null
            : DateTime(vencimento.year, vencimento.month, vencimento.day);
        definirPosicoes([
          ...posicoes,
          PosicaoProduto(
            loja: loja ?? naLoja,
            local: local,
            quantidade: delta,
            validade: data,
          ),
        ]);
        return {data: delta};
      }
      var falta = -delta;
      final novas = <PosicaoProduto>[];
      for (final p in posicoes) {
        final corresponde =
            (loja == null || loja == p.loja) &&
            (local == null || local == p.local);
        final retirar = corresponde ? falta.clamp(0, p.quantidade) : 0;
        if (retirar > 0) {
          falta -= retirar;
          mudancas.update(
            p.validade,
            (q) => q - retirar,
            ifAbsent: () => -retirar,
          );
        }
        if (p.quantidade > retirar)
          novas.add(p.comQuantidade(p.quantidade - retirar));
      }
      if (falta != 0) return {};
      definirPosicoes(novas, preferirLoja: naLoja && novas.isEmpty);
      return mudancas;
    }
    if (delta == 0) return {};
    if (delta > 0) {
      final data = vencimento == null
          ? null
          : DateTime(vencimento.year, vencimento.month, vencimento.day);
      aplicarLotes({data: delta});
      if (naLoja && saldoEstoque == delta) _saldoLoja += delta;
      return {data: delta};
    }

    final datas = _lotes.keys.toList()
      ..sort((a, b) {
        if (a == null) return b == null ? 0 : 1;
        return b == null ? -1 : a.compareTo(b);
      });
    var restante = -delta;
    final alteracoes = <DateTime?, int>{};
    for (final data in datas) {
      if (restante == 0) break;
      final saldo = _lotes[data]!;
      final retirar = restante < saldo ? restante : saldo;
      alteracoes[data] = -retirar;
      restante -= retirar;
    }
    aplicarLotes(alteracoes);
    return alteracoes;
  }

  void aplicarLotes(Map<DateTime?, int> alteracoes) {
    final anterior = quantidade;
    for (final MapEntry(key: data, value: delta) in alteracoes.entries) {
      final saldo = (_lotes[data] ?? 0) + delta;
      if (saldo > 0) {
        _lotes[data] = saldo;
      } else {
        _lotes.remove(data);
      }
    }
    if (quantidade < anterior) {
      _saldoLoja = (_saldoLoja - (anterior - quantidade)).clamp(0, quantidade);
    }
  }

  void definirLotes(Map<DateTime?, int> lotes) {
    _posicoes = null;
    _lotes
      ..clear()
      ..addAll(lotes);
    _validadeInicial = null;
  }

  void copiarLotes(Produto produto) {
    _posicoes = produto._posicoes == null ? null : List.of(produto._posicoes!);
    _validadeInicial = produto._validadeInicial;
    naLoja = produto.naLoja;
    _lotes
      ..clear()
      ..addAll(produto._lotes);
    _saldoLoja = produto.saldoLoja;
  }

  int minimo;

  /// Preço de venda.
  double preco;

  /// Preço de custo (0 = não informado).
  double custo;
  String unidade;
  String? codigoBarras;
  DateTime? get validade {
    final datas = _lotes.keys.whereType<DateTime>().toList()..sort();
    return datas.firstOrNull ??
        validadeSemContagem ??
        (quantidade == 0 ? _validadeInicial : null);
  }

  DateTime? validadeEm(bool? loja) {
    final posicoes = _posicoes;
    if (posicoes == null || loja == null) return validade;
    return posicoes
        .where((p) => p.loja == loja)
        .map((p) => p.validade)
        .whereType<DateTime>()
        .firstOrNull;
  }

  Set<String> localizacoesEm(bool? loja) => {
    if (local case final nome? when nome.trim().isNotEmpty) nome,
    for (final p in _posicoes ?? const <PosicaoProduto>[])
      if ((loja == null || p.loja == loja) && p.local != null) p.local!,
  };

  set validade(DateTime? data) {
    if (_lotes.length > 1 || data == validade) return;
    final saldo = quantidade;
    _validadeInicial = data;
    if (_posicoes case final posicoes?) {
      definirPosicoes([
        for (final p in posicoes)
          PosicaoProduto(
            loja: p.loja,
            local: p.local,
            quantidade: p.quantidade,
            validade: data,
          ),
      ], preferirLoja: naLoja);
      return;
    }
    _lotes.clear();
    if (saldo > 0) _lotes[data] = saldo;
  }

  /// Onde fica guardado: "Prateleira 2", "Freezer"...
  String? local;
  bool naLoja;
  String? fornecedorId;

  SituacaoEstoque get situacao {
    if (quantidade <= 0) return SituacaoEstoque.zerado;
    if (quantidade <= minimo) return SituacaoEstoque.baixo;
    return SituacaoEstoque.normal;
  }

  /// Dias até vencer (negativo se já venceu). Nulo se não tem validade.
  int? get diasParaVencer => validade == null ? null : -diasDesde(validade!);

  SituacaoValidade situacaoValidade(int diasAviso) {
    final d = diasParaVencer;
    if (d == null) return SituacaoValidade.semData;
    if (d < 0) return SituacaoValidade.vencido;
    if (d <= diasAviso) return SituacaoValidade.vencendo;
    return SituacaoValidade.ok;
  }

  double get valorEmEstoque => quantidade * preco;

  /// Margem sobre o preço de venda (0 a 1). Nulo sem custo informado.
  double? get margem =>
      (custo > 0 && preco > 0) ? (preco - custo) / preco : null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'nome': nome,
    'categoria': categoria,
    'quantidade': quantidade,
    'minimo': minimo,
    'preco': preco,
    'custo': custo,
    'unidade': unidade,
    'unidadesPorCaixa': unidadesPorCaixa,
    'unidadesPorFardo': unidadesPorFardo,
    'lotes': [
      for (final MapEntry(key: data, value: saldo) in _lotes.entries)
        {'validade': data?.toIso8601String(), 'saldo': saldo},
    ],
    if (_posicoes != null) 'posicoes': [for (final p in _posicoes!) p.toJson()],
    'codigoBarras': codigoBarras,
    'validade': validade?.toIso8601String(),
    if (validadeSemContagem != null)
      'validadeSemContagem': validadeSemContagem!.toIso8601String(),
    'naLoja': naLoja,
    'saldoLoja': saldoLoja,
    'local': local,
    'fornecedorId': fornecedorId,
  };

  factory Produto.fromJson(Map<String, dynamic> j) => Produto(
    id: j['id'] as String,
    nome: j['nome'] as String,
    categoria: j['categoria'] as String,
    quantidade: (j['quantidade'] as num).toInt(),
    minimo: (j['minimo'] as num).toInt(),
    preco: (j['preco'] as num).toDouble(),
    custo: (j['custo'] as num?)?.toDouble() ?? 0,
    unidade: (j['unidade'] as String?) ?? 'un',
    codigoBarras: j['codigoBarras'] as String?,
    unidadesPorCaixa: (j['unidadesPorCaixa'] as num?)?.toInt() ?? 0,
    unidadesPorFardo: (j['unidadesPorFardo'] as num?)?.toInt() ?? 0,
    lotes: j['lotes'] == null
        ? {
            if ((j['quantidade'] as num).toInt() > 0)
              null: (j['quantidade'] as num).toInt(),
          }
        : {
            for (final lote in j['lotes'] as List)
              (lote['validade'] == null
                      ? null
                      : DateTime.parse(lote['validade'] as String)):
                  (lote['saldo'] as num).toInt(),
          },
    validadeSemContagem: DateTime.tryParse(
      (j['validadeSemContagem'] ?? (j['lotes'] == null ? j['validade'] : null))
              as String? ??
          '',
    ),
    posicoes: (j['posicoes'] as List?)
        ?.map((p) => PosicaoProduto.fromJson(p as Map<String, dynamic>))
        .toList(),
    validade: j['validade'] == null
        ? null
        : DateTime.parse(j['validade'] as String),
    naLoja: j['naLoja'] == true,
    saldoLoja: (j['saldoLoja'] as num?)?.toInt(),
    local: j['local'] as String?,
    fornecedorId: j['fornecedorId'] as String?,
  );
}
