import 'package:flutter/services.dart';

DateTime? lerDataBrasileira(String texto) {
  final normal = texto.trim();
  if (!RegExp(r'^\d{2}/\d{2}/(?:\d{2}|\d{4})$|^(?:\d{6}|\d{8})$')
      .hasMatch(normal))
    return null;
  final digitos = normal.replaceAll('/', '');
  final dia = int.parse(digitos.substring(0, 2));
  final mes = int.parse(digitos.substring(2, 4));
  final ano =
      int.parse(digitos.substring(4)) + (digitos.length == 6 ? 2000 : 0);
  final data = DateTime(ano, mes, dia);
  return ano >= 1900 && data.day == dia && data.month == mes ? data : null;
}

double? lerReais(String texto) {
  final valor = texto
      .replaceFirst(RegExp(r'^\s*R\s*\$\s*', caseSensitive: false), '')
      .trim();
  if (!RegExp(r'^(?:\d{1,3}(?:\.\d{3})+|\d+)(?:,\d{1,2})?$|^\d+\.\d{1,2}$')
      .hasMatch(valor))
    return null;
  final normal = valor.contains(',') || RegExp(r'\.\d{3}$').hasMatch(valor)
      ? valor.replaceAll('.', '').replaceAll(',', '.')
      : valor;
  final numero = double.tryParse(normal);
  return numero != null && numero.isFinite && numero <= 9999999 ? numero : null;
}

class MascaraReais extends TextInputFormatter {
  const MascaraReais();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue anterior,
    TextEditingValue novo,
  ) {
    if (novo.text.isEmpty || novo.text.trim().isEmpty)
      return TextEditingValue.empty;
    final trocaCompleta =
        anterior.text.isEmpty ||
        (anterior.selection.start == 0 &&
            anterior.selection.end == anterior.text.length);
    if (trocaCompleta && RegExp(r'[,.$]').hasMatch(novo.text)) {
      final valor = lerReais(novo.text);
      if (valor != null) {
        final formatado = valor.toStringAsFixed(2).replaceAll('.', ',');
        return TextEditingValue(
          text: formatado,
          selection: TextSelection.collapsed(offset: formatado.length),
        );
      }
    }
    final numeros = novo.text.replaceAll(RegExp(r'\D'), '');
    if (numeros.isEmpty) return TextEditingValue.empty;
    var significativos = numeros.replaceFirst(RegExp(r'^0+'), '');
    if (significativos.length > 9) return anterior;
    significativos = significativos.padLeft(3, '0');
    final corte = significativos.length - 2;
    final texto =
        '${significativos.substring(0, corte)},${significativos.substring(corte)}';
    final cursor = novo.selection.extentOffset;
    final apos = cursor < 0
        ? 0
        : novo.text.substring(cursor).replaceAll(RegExp(r'\D'), '').length;
    var posicao = texto.length;
    for (var faltam = apos; posicao > 0 && faltam > 0;) {
      if (texto[--posicao] != ',') faltam--;
    }
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: posicao),
    );
  }
}

String telefoneBrasileiro(String entrada) {
  final d = entrada.replaceAll(RegExp(r'\D'), '');
  if (d.length <= 2) return d;
  final numero = d.substring(2);
  if (numero.length <= 4) return '(${d.substring(0, 2)}) $numero';
  final corte = numero.length > 8 ? 5 : 4;
  return '(${d.substring(0, 2)}) ${numero.substring(0, corte)}-${numero.substring(corte)}';
}

String? validarTelefoneBrasileiro(String? entrada) {
  final tamanho = (entrada ?? '').replaceAll(RegExp(r'\D'), '').length;
  return tamanho == 10 || tamanho == 11
      ? null
      : 'Informe o DDD e um telefone de 10 ou 11 dígitos.';
}

class MascaraTelefone extends TextInputFormatter {
  const MascaraTelefone();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue anterior,
    TextEditingValue novo,
  ) {
    if (novo.text.replaceAll(RegExp(r'\D'), '').length > 11) return anterior;
    final formato = telefoneBrasileiro(novo.text);
    return TextEditingValue(
      text: formato,
      selection: TextSelection.collapsed(offset: formato.length),
    );
  }
}

String? validarEmail(String? entrada) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(entrada?.trim() ?? '')
    ? null
    : 'Informe um e-mail válido.';
