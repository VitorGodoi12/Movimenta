import 'package:stokio/utils/entrada_rapida.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stokio/utils/formatadores.dart';

class CampoData extends StatefulWidget {
  const CampoData({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.aoMudar,
    this.obrigatorio = false,
    this.aoFotografar,
  });

  final String rotulo;
  final DateTime? valor;
  final ValueChanged<DateTime?> aoMudar;
  final bool obrigatorio;
  final VoidCallback? aoFotografar;

  @override
  State<CampoData> createState() => _CampoDataState();
}

class _CampoDataState extends State<CampoData> {
  late final _texto = TextEditingController(
    text: widget.valor == null ? '' : formatarData(widget.valor!),
  );

  late final FocusNode _foco = FocusNode()
    ..addListener(() {
      if (_foco.hasFocus) return;
      final data = lerDataBrasileira(_texto.text);
      if (data != null) _texto.text = formatarData(data);
    });

  Future<void> _calendario() async {
    final agora = DateTime.now();
    final ultimo = DateTime(agora.year + 30, 12, 31);
    final valor = lerDataBrasileira(_texto.text);
    final data = await showDatePicker(
      context: context,
      initialDate: valor != null && !valor.isAfter(ultimo) ? valor : agora,
      firstDate: DateTime(1900),
      lastDate: ultimo,
      helpText: widget.rotulo,
    );
    if (data == null || !mounted) return;
    _texto.text = formatarData(data);
    widget.aoMudar(data);
  }

  @override
  void didUpdateWidget(covariant CampoData anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.valor != widget.valor &&
        lerDataBrasileira(_texto.text) != widget.valor) {
      _texto.text = widget.valor == null ? '' : formatarData(widget.valor!);
    }
  }

  @override
  void dispose() {
    _foco.dispose();
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: _texto,
    focusNode: _foco,
    keyboardType: TextInputType.number,
    inputFormatters: [
      TextInputFormatter.withFunction((antes, depois) {
        final digitos = depois.text.replaceAll(RegExp(r'\D'), '');
        if (digitos.length > 8) return antes;
        if (antes.text == '$digitos/' && depois.text == digitos) return depois;
        final texto = [
          digitos.substring(0, digitos.length.clamp(0, 2)),
          if (digitos.length > 2)
            digitos.substring(2, digitos.length.clamp(2, 4)),
          if (digitos.length > 4) digitos.substring(4),
        ].join('/');
        int posicao(int offset) {
          if (offset < 0) return texto.length;
          final prefixo = depois.text.substring(0, offset);
          final antesDoCursor = prefixo.replaceAll(RegExp(r'\D'), '').length;
          if (antesDoCursor == 0) return 0;
          var vistos = 0;
          for (var i = 0; i < texto.length; i++) {
            if (texto[i] == '/') continue;
            if (++vistos == antesDoCursor) {
              final aposBarra =
                  prefixo.endsWith('/') &&
                  i + 1 < texto.length &&
                  texto[i + 1] == '/';
              return i + (aposBarra ? 2 : 1);
            }
          }
          return texto.length;
        }

        return TextEditingValue(
          text: texto,
          selection: TextSelection(
            baseOffset: posicao(depois.selection.baseOffset),
            extentOffset: posicao(depois.selection.extentOffset),
          ),
        );
      }),
    ],
    decoration: InputDecoration(
      labelText: widget.rotulo,
      hintText: 'DD/MM/AAAA',
      suffixIcon: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.aoFotografar case final fotografar?)
            IconButton(
              tooltip: 'Fotografar validade',
              icon: const Icon(Icons.camera_alt_outlined),
              onPressed: fotografar,
            ),
          IconButton(
            tooltip: 'Abrir calendário',
            icon: const Icon(Icons.calendar_today_outlined),
            onPressed: _calendario,
          ),
        ],
      ),
    ),
    validator: (texto) {
      if (texto == null || texto.isEmpty)
        return widget.obrigatorio ? 'Informe a data.' : null;
      return lerDataBrasileira(texto) == null
          ? 'Digite uma data válida.'
          : null;
    },
    onChanged: (texto) => widget.aoMudar(lerDataBrasileira(texto)),
  );
}
