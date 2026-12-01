import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stokio/screens/scanner/scanner_screen.dart';
import 'package:stokio/services/categorias_mercado.dart';
import 'package:stokio/services/loja_equipe.dart';
import 'package:stokio/utils/codigo_produto.dart';
import 'package:stokio/utils/entrada_rapida.dart';
import 'package:stokio/widgets/campo_data.dart';

class EntradaLojaEquipeScreen extends StatefulWidget {
  const EntradaLojaEquipeScreen({
    super.key,
    required this.mercadoId,
    this.codigo,
  });
  final String mercadoId;
  final String? codigo;

  @override
  State<EntradaLojaEquipeScreen> createState() =>
      _EntradaLojaEquipeScreenState();
}

class _EntradaLojaEquipeScreenState extends State<EntradaLojaEquipeScreen> {
  final _form = GlobalKey<FormState>();
  late final _codigo = TextEditingController(text: widget.codigo);
  final _nome = TextEditingController();
  final _categoria = TextEditingController();
  final _preco = TextEditingController();
  final _quantidade = TextEditingController(text: '1');
  DateTime? _validade;
  bool _salvando = false;

  @override
  void dispose() {
    for (final c in [_codigo, _nome, _categoria, _preco, _quantidade]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _salvar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _salvando = true);
    try {
      await LojaEquipe(widget.mercadoId).adicionar(
        nome: _nome.text.trim().toUpperCase(),
        categoria: _categoria.text.trim(),
        codigo: codigoDeProduto(_codigo.text) ?? '',
        preco: lerReais(_preco.text)!,
        quantidade: int.parse(_quantidade.text),
        validade: _validade,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível adicionar à Loja. Confira sua conexão e o acesso ao mercado.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  String? _obrigatorio(String? v) =>
      v == null || v.trim().isEmpty ? 'Preencha este campo.' : null;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Adicionar à Loja')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          TextFormField(
            controller: _nome,
            maxLength: 180,
            decoration: const InputDecoration(
              labelText: 'Nome do produto',
              counterText: '',
            ),
            validator: _obrigatorio,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _codigo,
            decoration: InputDecoration(
              labelText: 'Código de barras (opcional)',
              suffixIcon: IconButton(
                tooltip: 'Ler código',
                icon: const Icon(Icons.qr_code_scanner),
                onPressed: () async {
                  final codigo = await lerCodigo(context);
                  if (mounted && codigo != null) _codigo.text = codigo;
                },
              ),
            ),
            validator: (texto) =>
                (texto?.trim().isNotEmpty ?? false) &&
                    codigoDeProduto(texto!) == null
                ? 'Digite um código válido.'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _categoria,
            maxLength: 80,
            decoration: InputDecoration(
              labelText: 'Categoria',
              counterText: '',
              suffixIcon: IconButton(
                tooltip: 'Escolher categoria',
                icon: const Icon(Icons.keyboard_arrow_down),
                onPressed: () async {
                  final escolhida = await showDialog<String>(
                    context: context,
                    builder: (context) => SimpleDialog(
                      title: const Text('Categorias'),
                      children: [
                        for (final categoria in categoriasMercado)
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(context, categoria),
                            child: Text(categoria),
                          ),
                      ],
                    ),
                  );
                  if (mounted && escolhida != null) _categoria.text = escolhida;
                },
              ),
            ),
            validator: _obrigatorio,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _quantidade,
            decoration: const InputDecoration(labelText: 'Quantidade na loja'),
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            validator: (v) {
              final q = int.tryParse(v ?? '');
              return q == null || q < 1 || q > 999999999
                  ? 'Informe a quantidade da entrada.'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _preco,
            decoration: const InputDecoration(
              labelText: 'Preço de venda',
              prefixText: r'R$ ',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [MascaraReais()],
            validator: (v) {
              final preco = lerReais(v ?? '');
              return preco == null || preco < 0 || preco > 9999999
                  ? 'Informe um preço válido.'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          CampoData(
            rotulo: 'Validade do lote',
            valor: _validade,
            aoMudar: (v) => _validade = v,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _salvando ? null : _salvar,
            child: Text(_salvando ? 'Salvando…' : 'Adicionar à Loja'),
          ),
        ],
      ),
    ),
  );
}
