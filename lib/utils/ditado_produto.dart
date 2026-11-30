import 'package:stokio/utils/entrada_rapida.dart';

typedef DadosDitados = ({double? preco, int? quantidade, DateTime? validade});

const _unidades = {
  'zero': 0,
  'um': 1,
  'uma': 1,
  'dois': 2,
  'duas': 2,
  'tres': 3,
  'quatro': 4,
  'cinco': 5,
  'seis': 6,
  'sete': 7,
  'oito': 8,
  'nove': 9,
  'dez': 10,
  'onze': 11,
  'doze': 12,
  'treze': 13,
  'quatorze': 14,
  'catorze': 14,
  'quinze': 15,
  'dezesseis': 16,
  'dezessete': 17,
  'dezoito': 18,
  'dezenove': 19,
  'vinte': 20,
  'trinta': 30,
  'quarenta': 40,
  'cinquenta': 50,
  'sessenta': 60,
  'setenta': 70,
  'oitenta': 80,
  'noventa': 90,
  'cem': 100,
  'cento': 100,
  'duzentos': 200,
  'trezentos': 300,
  'quatrocentos': 400,
  'quinhentos': 500,
  'seiscentos': 600,
  'setecentos': 700,
  'oitocentos': 800,
  'novecentos': 900,
};

int? _numero(String texto) {
  final palavras = texto.trim().split(RegExp(r'\s+')).where((p) => p != 'e');
  var total = 0;
  var atual = 0;
  var encontrou = false;
  for (final p in palavras) {
    if (p == 'mil') {
      total += (atual == 0 ? 1 : atual) * 1000;
      atual = 0;
      encontrou = true;
      continue;
    }
    final valor = int.tryParse(p) ?? _unidades[p];
    if (valor == null) return null;
    atual += valor;
    encontrou = true;
  }
  return encontrou ? total + atual : null;
}

DateTime? _data(String texto) {
  final direta = lerDataBrasileira(texto.replaceAll('.', '/'));
  if (direta != null) return direta;
  final correspondencia = RegExp(r'^(.+?) de (\w+) de (.+)$').firstMatch(texto);
  if (correspondencia == null) return null;
  const meses = [
    'janeiro',
    'fevereiro',
    'marco',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];
  final mes = meses.indexOf(correspondencia[2]!) + 1;
  final dia = _numero(correspondencia[1]!);
  final ano = _numero(correspondencia[3]!);
  if (dia == null || ano == null || mes == 0) return null;
  return lerDataBrasileira(
    '${dia.toString().padLeft(2, '0')}/${mes.toString().padLeft(2, '0')}/$ano',
  );
}

double? _preco(String texto) {
  final direto = lerReais(texto);
  if (direto != null) return direto;
  final verbal = RegExp(
    r'^(.+?)\s+rea(?:l|is)(?:\s+e\s+(.+?)(?:\s+centavos?)?)?$',
  ).firstMatch(texto);
  if (verbal == null) {
    final inteiro = _numero(texto);
    return inteiro?.toDouble();
  }
  final reais = _numero(verbal[1]!);
  final centavos = verbal[2] == null ? 0 : _numero(verbal[2]!);
  if (reais == null || centavos == null || centavos > 99) return null;
  return reais + centavos / 100;
}

DadosDitados interpretarDitado(String texto) {
  var limpo = texto.toLowerCase();
  for (final (origem, destino) in [
    ('[áàâã]', 'a'),
    ('[éê]', 'e'),
    ('[í]', 'i'),
    ('[óôõ]', 'o'),
    ('[ú]', 'u'),
    ('ç', 'c'),
  ]) {
    limpo = limpo.replaceAll(RegExp(origem), destino);
  }
  final campos = RegExp(
    r'\b(preco|quantidade|validade|vence(?: em)?|vencimento)\b',
  ).allMatches(limpo).toList();
  double? preco;
  int? quantidade;
  DateTime? validade;
  for (var i = 0; i < campos.length; i++) {
    final m = campos[i];
    final trecho = limpo
        .substring(
          m.end,
          i + 1 < campos.length ? campos[i + 1].start : limpo.length,
        )
        .replaceAll(RegExp(r'^[\s,:;=]+|[\s,.;]+$'), '');
    switch (m[1]) {
      case 'preco':
        preco = _preco(trecho);
      case 'quantidade':
        quantidade = _numero(
          trecho.replaceFirst(RegExp(r'\s+(?:unidades?|itens)$'), ''),
        );
      default:
        validade = _data(trecho);
    }
  }
  if (campos.isEmpty) {
    validade = _data(limpo.trim());
    if (validade == null &&
        RegExp(r'rea(?:l|is)|r\$|\d[.,]\d').hasMatch(limpo)) {
      preco = _preco(limpo.trim());
    } else if (validade == null) {
      quantidade = _numero(
        limpo.trim().replaceFirst(RegExp(r'\s+(?:unidades?|itens)$'), ''),
      );
    }
  }
  return (preco: preco, quantidade: quantidade, validade: validade);
}
