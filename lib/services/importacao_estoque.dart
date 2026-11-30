import 'package:stokio/utils/entrada_rapida.dart';
import 'package:stokio/utils/codigo_produto.dart';

class ItemImportado {
  const ItemImportado(
    this.nome,
    this.categoria,
    this.quantidade,
    this.unidade, {
    this.unidadesPorEmbalagem,
    this.codigoBarras,
    this.preco,
    this.custo,
    this.minimo,
    this.local,
  });

  final String nome;
  final String categoria;
  final int quantidade;
  final String unidade;
  final int? unidadesPorEmbalagem;
  final String? codigoBarras;
  final double? preco;
  final double? custo;
  final int? minimo;
  final String? local;

  ItemImportado revisar({
    int? quantidade,
    String? nome,
    String? codigoBarras,
  }) => ItemImportado(
    nome ?? this.nome,
    categoria,
    quantidade ?? this.quantidade,
    unidade,
    unidadesPorEmbalagem: unidadesPorEmbalagem,
    codigoBarras: codigoBarras ?? this.codigoBarras,
    preco: preco,
    custo: custo,
    minimo: minimo,
    local: local,
  );

  bool get emEmbalagem => unidade == 'cx' || unidade == 'fardo';

  ItemImportado comFator(int fator) => ItemImportado(
    nome,
    categoria,
    quantidade,
    unidade,
    unidadesPorEmbalagem: fator,
    codigoBarras: codigoBarras,
    preco: preco,
    custo: custo,
    minimo: minimo,
    local: local,
  );

  String get chave => chaveProdutoImportado(nome, unidade, categoria);
}

class ListaImportada {
  const ListaImportada(
    this.itens,
    this.pendencias,
    this.repetidos, {
    this.semQuantidade = const [],
  });

  final List<ItemImportado> itens;
  final List<String> pendencias;
  final List<String> repetidos;
  final List<ItemImportado> semQuantidade;
}

String _normalizar(String texto) {
  const acentos = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const simples = 'aaaaaeeeeiiiiooooouuuuc';
  return texto
      .toLowerCase()
      .replaceAllMapped(
        RegExp('[$acentos]'),
        (m) => simples[acentos.indexOf(m[0]!)],
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String chaveProdutoImportado(String nome, String unidade, String categoria) {
  final normalizado = _normalizar(nome).replaceAllMapped(
    RegExp(r'\b(269|350)\s*ml\b|\b(269|350)\b'),
    (m) => '${m[1] ?? m[2]}ml',
  );
  final secao = _normalizar(categoria);
  final grupo = _normalizar(
    _secoes[secao] ?? (secao.isEmpty ? 'Outros' : secao),
  );
  return '$normalizado|${_normalizar(unidade)}|$grupo';
}

const _bebidas = 'Bebidas';
const _limpeza = 'Produtos de limpeza';
const _salgados = 'Salgados e congelados';
const _mercearia = 'Mercearia';
const _higiene = 'Higiene';
const _laticinios = 'Laticínios';

const _secoes = {
  'bebidas': _bebidas,
  'refrigerantes': _bebidas,
  'coca': _bebidas,
  'monster': _bebidas,
  'marata & nutri': _bebidas,
  'nutri 200ml': _bebidas,
  'suco vig': _bebidas,
  'aguas': _bebidas,
  'ambev': _bebidas,
  'gatorede': _bebidas,
  'gatorade': _bebidas,
  'convencao': _bebidas,
  'cervejas': _bebidas,
  'agua sanitaria': _limpeza,
  'amaciante': _limpeza,
  'amaciantes': _limpeza,
  'detergentes': _limpeza,
  'limpeza': _limpeza,
  'produtos de limpeza': _limpeza,
  'limpeza em geral': _limpeza,
  'mercearia em geral': _mercearia,
  'papel higienico': _higiene,
  'leites': _laticinios,
  'salgados': _salgados,
  'congelados': _salgados,
};

String? _categoriaDoNome(String nome) {
  if (RegExp(r'\b(salsicha|lasanha|defumad\w*|mortadela|salgad\w*)\b')
      .hasMatch(nome)) {
    return _salgados;
  }
  if (RegExp(r'\b(qualy|margarina|leite|laticinios)\b').hasMatch(nome)) {
    return _laticinios;
  }
  if (RegExp(
    r'\b(itaipava|petra|malzembier|coca|cerveja|zero alcool|aguas?|heineken|refrigerantes?|bebidas?)\b',
  ).hasMatch(nome)) {
    return _bebidas;
  }
  return null;
}

ListaImportada interpretarListaEstoque(String texto) {
  final itens = <String, ItemImportado>{};
  final pendencias = <String>[];
  final repetidos = <String>[];
  final semQuantidade = <ItemImportado>[];
  String? categoria;
  String? marca;
  String? volumeAgua;
  var emAguas = false;
  final linhaItem = RegExp(
    r'^(\d+|o(?=\s*[x×]))(?:\s*[x×]\s*|\s+|(?=(?:cx|caixas?|fr|fardos?|un)\s))(?:(cx|caixas?|fr|fardos?|un)\s+)?(.+)$',
    caseSensitive: false,
  );
  final volume = RegExp(
    r'^\d+(?:[,.]\d+)?\s*(?:ml|l|litros?)$',
    caseSensitive: false,
  );
  for (final original
      in texto.replaceAll('&#x20;', ' ').split(RegExp(r'\r?\n'))) {
    final linha = original
        .replaceAll(r'\*', '*')
        .replaceAll(RegExp(r'\\+$'), '')
        .trim()
        .replaceAll(RegExp(r'^[*•\s]+|[*\s]+$'), '');
    if (linha.isEmpty || RegExp(r'^\\?-{3,}$').hasMatch(linha)) continue;

    final entreChaves = linha.startsWith('{') && linha.endsWith('}');
    final titulo = entreChaves
        ? linha.substring(1, linha.length - 1).trim()
        : linha;
    final normalizado = _normalizar(titulo);
    if (normalizado == 'novo estoque' || normalizado == 'nao tem nada') {
      continue;
    }
    if (volume.hasMatch(normalizado)) {
      if (emAguas) volumeAgua = titulo;
      continue;
    }

    final secao =
        _secoes[normalizado] ??
        (normalizado.startsWith('sabao') ? _limpeza : null);
    if (secao != null || entreChaves) {
      categoria = secao ?? titulo;
      emAguas = normalizado == 'aguas';
      volumeAgua = null;
      marca = switch (normalizado) {
        'monster' => 'Monster',
        'marata & nutri' => 'Maratá & Nutri',
        'nutri 200ml' => 'Nutri 200ml',
        'suco vig' => 'Suco Vig',
        'gatorede' || 'gatorade' => 'Gatorade',
        _ => null,
      };
      continue;
    }

    final campos = linhaItem.firstMatch(linha);
    final quantidadeBruta = campos?[1];
    final quantidade = quantidadeBruta?.toLowerCase() == 'o'
        ? 0
        : int.tryParse(quantidadeBruta ?? '');
    if (campos == null || quantidade == null || quantidade > 999999999) {
      semQuantidade.add(
        ItemImportado(
          campos?[3]?.trim() ?? linha,
          categoria ?? _categoriaDoNome(normalizado) ?? 'Outros',
          0,
          'un',
        ),
      );
      pendencias.add(linha);
      continue;
    }
    var nome = campos[3]!.trim();
    if (RegExp(
      r'^(?:x|×|cx|caixas?|fr|fardos?|un)?$',
      caseSensitive: false,
    ).hasMatch(nome)) {
      pendencias.add(linha);
      continue;
    }

    final embalagem = switch (_normalizar(campos[2] ?? '')) {
      'cx' || 'caixa' || 'caixas' => 'cx',
      'fr' || 'fardo' || 'fardos' => 'fardo',
      _ => 'un',
    };
    if (_normalizar(nome) == 'zero alcool it') nome = 'Itaipava sem álcool';
    final sugestao = _categoriaDoNome(_normalizar(nome));
    final categoriaItem = sugestao == _salgados || sugestao == _laticinios
        ? sugestao!
        : categoria ?? sugestao ?? 'Outros';
    if (marca != null && !_normalizar(nome).startsWith(_normalizar(marca))) {
      nome = '$marca $nome';
    }
    if (emAguas &&
        volumeAgua != null &&
        !_normalizar(nome).contains(_normalizar(volumeAgua))) {
      nome = '$nome $volumeAgua';
    }
    final item = ItemImportado(nome, categoriaItem, quantidade, embalagem);
    final anterior = itens[item.chave];
    if (anterior != null) {
      repetidos.add('${anterior.nome} (${anterior.quantidade} → $quantidade)');
    }
    itens[item.chave] = item;
  }
  return ListaImportada(
    itens.values.toList(),
    pendencias,
    repetidos,
    semQuantidade: semQuantidade,
  );
}

bool pareceCsvEstoque(String entrada) {
  final cabecalho = _normalizar(
    entrada.split('\n').first.replaceAll('\uFEFF', ''),
  );
  return (cabecalho.contains(';') || cabecalho.contains(',')) &&
      (cabecalho.contains('produto') || cabecalho.contains('nome')) &&
      (cabecalho.contains('quantidade') || cabecalho.contains('saldo'));
}

ListaImportada interpretarCsvEstoque(String entrada) {
  final texto = entrada.replaceFirst(RegExp(r'^\uFEFF'), '');
  final separador = texto.split('\n').first.contains(';') ? ';' : ',';
  final linhas = <List<String>>[];
  var linha = <String>[];
  var campo = StringBuffer();
  var entreAspas = false;
  for (var i = 0; i < texto.length; i++) {
    final c = texto[i];
    if (c == '"') {
      if (entreAspas && i + 1 < texto.length && texto[i + 1] == '"') {
        campo.write('"');
        i++;
      } else {
        entreAspas = !entreAspas;
      }
    } else if (!entreAspas && (c == separador || c == '\r' || c == '\n')) {
      linha.add(campo.toString());
      campo = StringBuffer();
      if (c != separador) {
        if (c == '\r' && i + 1 < texto.length && texto[i + 1] == '\n') i++;
        linhas.add(linha);
        linha = [];
      }
    } else {
      campo.write(c);
    }
  }
  if (entreAspas) throw const FormatException('Há aspas abertas no CSV.');
  linha.add(campo.toString());
  if (linha.any((v) => v.trim().isNotEmpty)) linhas.add(linha);
  if (linhas.isEmpty) throw const FormatException('O CSV está vazio.');
  final titulos = linhas.first.map(_normalizar).toList();
  int coluna(List<String> nomes) {
    for (final nome in nomes) {
      final i = titulos.indexOf(nome);
      if (i >= 0) return i;
    }
    return -1;
  }

  final nome = coluna(['produto', 'nome']);
  final qtd = coluna(['saldo no estoque', 'quantidade', 'saldo']);
  if (nome < 0 || qtd < 0)
    throw const FormatException(
      'O CSV precisa ter as colunas Produto e Quantidade.',
    );
  final codigo = coluna(['codigo', 'codigo de barras', 'ean', 'gtin']);
  final categoria = coluna(['categoria']);
  final unidade = coluna(['unidade']);
  final custo = coluna(['custo', 'preco de compra']);
  final preco = coluna(['preco de venda', 'preco']);
  final minimo = coluna(['minimo', 'quantidade minima']);
  final local = coluna(['local', 'localizacao']);
  final itens = <ItemImportado>[];
  final pendencias = <String>[];
  final faltando = <ItemImportado>[];
  for (final (indice, dados) in linhas.skip(1).indexed) {
    if (dados.every((v) => v.trim().isEmpty)) continue;
    String valor(int i) => i >= 0 && i < dados.length ? dados[i].trim() : '';
    final quantidade = int.tryParse(valor(qtd));
    final codigoLido = codigoDeProduto(valor(codigo));
    if (dados.length != titulos.length ||
        valor(nome).isEmpty ||
        (valor(qtd).isNotEmpty &&
            (quantidade == null || quantidade < 0 || quantidade > 999999999)) ||
        (valor(codigo).isNotEmpty && codigoLido == null) ||
        (valor(preco).isNotEmpty && lerReais(valor(preco)) == null) ||
        (valor(custo).isNotEmpty && lerReais(valor(custo)) == null) ||
        (valor(minimo).isNotEmpty && (int.tryParse(valor(minimo)) ?? -1) < 0)) {
      pendencias.add('Linha ${indice + 2}: confira produto, saldo e valores.');
      continue;
    }
    final item = ItemImportado(
      valor(nome),
      valor(categoria).isEmpty ? 'Outros' : valor(categoria),
      quantidade ?? 0,
      valor(unidade).isEmpty ? 'un' : valor(unidade).toLowerCase(),
      codigoBarras: codigoLido,
      preco: lerReais(valor(preco)),
      custo: lerReais(valor(custo)),
      minimo: int.tryParse(valor(minimo)),
      local: valor(local).isEmpty ? null : valor(local),
    );
    if (quantidade == null) {
      faltando.add(item);
      pendencias.add('Informe a quantidade de ${item.nome}.');
    } else {
      itens.add(item);
    }
  }
  return ListaImportada(itens, pendencias, const [], semQuantidade: faltando);
}
