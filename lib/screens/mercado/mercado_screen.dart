import 'package:stokio/screens/mercado/atividades_mercado_screen.dart';
import 'package:stokio/screens/mercado/entrada_loja_equipe_screen.dart';
import 'package:stokio/services/atividade_mercado.dart';
import 'package:stokio/services/loja_equipe.dart';
import 'package:stokio/widgets/navegacao_movimenta.dart';
import 'package:stokio/widgets/marca_stokio.dart';
import 'package:stokio/widgets/resumo_destaque.dart';
import 'package:stokio/widgets/cartao_painel.dart';
import 'package:stokio/widgets/estado_vazio.dart';
import 'package:stokio/screens/configuracoes/configuracoes_screen.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:stokio/widgets/conferir_foto.dart';
import 'package:stokio/models/foto_cadastro.dart';

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:stokio/screens/estoque/produto_form_screen.dart';
import 'package:stokio/screens/scanner/scanner_screen.dart';
import 'package:stokio/screens/shell_screen.dart';
import 'package:stokio/services/fila_entradas_mercado.dart';
import 'package:stokio/services/mercado_firebase.dart';
import 'package:stokio/utils/codigo_produto.dart';
import 'package:stokio/utils/formatadores.dart';
import 'package:stokio/widgets/campo_data.dart';

typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

class MercadoScreen extends StatefulWidget {
  const MercadoScreen({
    super.key,
    required this.mercadoId,
    required this.cargo,
    this.apenasGestao = false,
    this.atualizarEstoque,
    this.trazerDadosLocais,
  });

  final String mercadoId;
  final String cargo;
  final bool apenasGestao;
  final Future<void> Function()? atualizarEstoque;
  final VoidCallback? trazerDadosLocais;

  @override
  State<MercadoScreen> createState() => _MercadoScreenState();
}

class _MercadoScreenState extends State<MercadoScreen> {
  late final _mercado = MercadoFirebase.mercado(widget.mercadoId);
  late final _fila = FilaEntradasMercado(
    MercadoFirebase.auth.currentUser!.uid,
    widget.mercadoId,
  );
  bool get _gerencia => widget.cargo == 'gerente' || widget.cargo == 'dono';
  late final _dados = _mercado.snapshots();
  final _buscas = {1: TextEditingController(), 3: TextEditingController()};
  int _aba = 0;

  @override
  void dispose() {
    for (final busca in _buscas.values) {
      busca.dispose();
    }
    super.dispose();
  }

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _produtos = _gerencia
      ? _mercado.collection('produtos').snapshots()
      : _mercado
            .collection('produtos')
            .where('naLoja', isEqualTo: true)
            .snapshots();

  @override
  void initState() {
    super.initState();
    if (!widget.apenasGestao && _gerencia && _fila.pendentes > 0)
      unawaited(_sincronizar(avisar: false));
  }

  void _aviso(String texto) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _sincronizar({bool avisar = true}) async {
    try {
      await _fila.sincronizar();
      if (avisar) _aviso('Entradas sincronizadas.');
    } catch (_) {
      if (avisar)
        _aviso('Ainda há entradas pendentes. Confira a conexão e o vínculo.');
    }
    if (mounted) setState(() {});
  }

  Future<ProdutoDoMercado?> _buscarProduto(String codigo) async {
    if (codigoDeProduto(codigo) != codigo) return null;
    final documento = await _mercado
        .collection('produtos')
        .doc('cod_' + chaveCodigoProduto(codigo))
        .get()
        .timeout(const Duration(seconds: 4));
    final dados = documento.data();
    if (dados == null) return null;
    return (
      nome: dados['nome'] as String,
      categoria: dados['categoria'] as String,
      preco: (dados['preco'] as num).toDouble(),
      unidade: dados['unidade'] as String,
    );
  }

  Future<void> _novaEntrada([String? codigo, bool lojaInicial = false]) async {
    final entradaId = _mercado.collection('entradas').doc().id;
    String corredorId = '';
    Map<bool, List<String>> locais = const {};
    try {
      final dadosMercado = (await _mercado.get().timeout(
        const Duration(seconds: 3),
      )).data();
      locais = {
        true:
            (dadosMercado?['locaisLoja'] as List?)
                ?.whereType<String>()
                .toList() ??
            [],
        false:
            (dadosMercado?['locaisEstoque'] as List?)
                ?.whereType<String>()
                .toList() ??
            [],
      };
      if (MercadoFirebase.spark) {
        final tags = await _mercado
            .collection('localizacoes')
            .get()
            .timeout(const Duration(seconds: 3));
        for (final tag in tags.docs) {
          final dados = tag.data();
          final loja = dados['destino'] == 'loja';
          final nome = dados['nome'] as String;
          if (!locais[loja]!.contains(nome)) locais[loja]!.add(nome);
        }
      }
      final corredores = await _mercado
          .collection('corredores')
          .get()
          .timeout(const Duration(seconds: 4));
      if (!mounted) return;
      if (corredores.docs.isNotEmpty) {
        final escolha = await showDialog<String>(
          context: context,
          builder: (dialogo) => SimpleDialog(
            title: const Text('Corredor da entrada'),
            children: [
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogo, ''),
                child: const Text('Sem corredor'),
              ),
              for (final corredor in corredores.docs)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialogo, corredor.id),
                  child: Text(corredor.data()['nome'] as String),
                ),
            ],
          ),
        );
        if (escolha == null) return;
        corredorId = escolha;
      }
    } catch (_) {
      // Sem conexão, a entrada pode ser preparada sem selecionar corredor.
    }
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ProdutoFormScreen(
          codigoInicial: codigo,
          lojaInicial: lojaInicial,
          buscarProdutoMercado: _buscarProduto,
          locaisMercado: locais,
          confirmarMercado: (entrada) => _fila.enviar({
            ...entrada.paraDados(),
            'entradaId': entradaId,
            'mercadoId': widget.mercadoId,
            'corredorId': corredorId,
          }),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _bipar() async {
    final codigo = await lerCodigo(context);
    if (codigo == null || !mounted) return;
    try {
      var consulta = _mercado
          .collection('produtos')
          .where('codigoBarras', isEqualTo: codigo);
      if (!_gerencia) consulta = consulta.where('naLoja', isEqualTo: true);
      final encontrados = (await consulta.limit(1).get()).docs;
      if (!mounted) return;
      if (encontrados.isEmpty) {
        if (_gerencia) {
          await _novaEntrada(codigo);
        } else {
          if (MercadoFirebase.spark) await _entradaEquipe(codigo);
        }
        return;
      }
      final produto = encontrados.first;
      if (_gerencia) {
        final entrada = await showDialog<bool>(
          context: context,
          builder: (dialogo) => SimpleDialog(
            title: Text(produto.data()['nome'] as String? ?? 'Produto'),
            children: [
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogo, false),
                child: const Text('Abrir detalhes'),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogo, true),
                child: const Text('Registrar entrada'),
              ),
            ],
          ),
        );
        if (!mounted || entrada == null) return;
        if (entrada) {
          await _novaEntrada(codigo);
          return;
        }
      }
      _abrir(
        _ProdutoMercado(referencia: produto.reference, gerencia: _gerencia),
      );
    } catch (_) {
      _aviso('Não foi possível localizar o produto no mercado.');
    }
  }

  void _abrir(Widget tela) =>
      Navigator.push<void>(context, MaterialPageRoute(builder: (_) => tela));

  void _selecionar(int aba) => setState(() => _aba = aba);

  Future<void> _copiarConvite(String codigo) async {
    await Clipboard.setData(ClipboardData(text: codigo));
    if (!mounted) return;
    _aviso('Código de convite copiado.');
    await Share.share(codigo);
  }

  Future<void> _entradaEquipe([String? codigo]) async {
    final salvo = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EntradaLojaEquipeScreen(
          mercadoId: widget.mercadoId,
          codigo: codigo,
        ),
      ),
    );
    if (salvo == true) _aviso('Produto registrado na Loja.');
  }

  late final _consultaEstoque = _mercado
      .collection('consultaEstoque')
      .snapshots();
  late final _meusCorredores = _mercado
      .collection('corredores')
      .where(
        'funcionarioResponsavelId',
        isEqualTo: MercadoFirebase.auth.currentUser!.uid,
      )
      .snapshots();

  Widget _estoqueSomenteConsulta() => StreamBuilder(
    stream: _consultaEstoque,
    builder: (context, estado) {
      if (estado.hasError)
        return const Center(child: Text('Estoque indisponível.'));
      if (!estado.hasData)
        return const Center(child: CircularProgressIndicator());
      final busca = _buscas[1]!;
      final docs =
          estado.data!.docs
              .where(
                (doc) => (doc.data()['nome'] as String).toLowerCase().contains(
                  busca.text.trim().toLowerCase(),
                ),
              )
              .toList()
            ..sort(
              (a, b) => (a.data()['nome'] as String).compareTo(
                b.data()['nome'] as String,
              ),
            );
      return ListView(
        padding: const EdgeInsets.all(18),
        children: [
          TextField(
            controller: busca,
            decoration: const InputDecoration(
              labelText: 'Buscar no estoque',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          if (docs.isEmpty)
            const ListTile(title: Text('Nenhum produto encontrado')),
          for (final doc in docs)
            ListTile(
              title: Text(doc.data()['nome'] as String),
              subtitle: Text(
                (doc.data()['validades'] as List).isEmpty
                    ? 'Sem validade informada'
                    : (doc.data()['validades'] as List)
                          .map((d) => formatarData(DateTime.parse(d as String)))
                          .join(' · '),
              ),
            ),
        ],
      );
    },
  );

  Widget _lista(List<_Doc> docs, {required bool loja}) {
    if (!_gerencia && !loja && MercadoFirebase.spark)
      return _estoqueSomenteConsulta();
    if (!_gerencia && !loja) {
      return const EstadoVazio(
        icone: Icons.lock_outline,
        titulo: 'Estoque reservado à gestão',
        texto: 'Use a aba Loja para consultar produtos disponíveis.',
      );
    }
    final aba = loja ? 3 : 1;
    final busca = _buscas[aba]!;
    final termo = busca.text.toLowerCase().trim();
    final filtrados =
        [
          for (final p in docs)
            if ((!loja || p.data()['naLoja'] == true) &&
                [
                  p.data()['nome'],
                  p.data()['codigoBarras'],
                  p.data()['categoria'],
                ].any(
                  (campo) => campo.toString().toLowerCase().contains(termo),
                ))
              p,
        ]..sort(
          (a, b) => (a.data()['nome'] as String).compareTo(
            b.data()['nome'] as String,
          ),
        );
    final destino = loja ? 'loja' : 'estoque';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: TextField(
            controller: busca,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Buscar produto',
              hintText: 'Nome, código ou categoria',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: termo.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar busca',
                      onPressed: () => setState(busca.clear),
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
        ),
        Expanded(
          child: filtrados.isEmpty
              ? EstadoVazio(
                  icone: Icons.inventory_2_outlined,
                  titulo: termo.isEmpty
                      ? 'Nenhum produto disponível'
                      : 'Nenhum resultado',
                  texto: termo.isEmpty
                      ? 'Os produtos do mercado aparecerão aqui.'
                      : 'Confira o nome ou o código digitado.',
                )
              : ListView.separated(
                  key: PageStorageKey('mercado-$destino'),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 84),
                  itemCount: filtrados.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final produto = filtrados[i];
                    return _LinhaMercado(
                      key: ValueKey((produto.id, destino)),
                      produto: produto,
                      destino: destino,
                      onTap: () => _abrir(
                        _ProdutoMercado(
                          referencia: produto.reference,
                          gerencia: _gerencia,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _inicio(String nome, int total, bool cache) => ListView(
    key: const PageStorageKey('mercado-inicio'),
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
    children: [
      const MarcaStokio(altura: 28),
      const SizedBox(height: 18),
      ResumoDestaque(
        rotulo: nome,
        valor: '$total',
        detalhe: _gerencia
            ? 'Produtos cadastrados'
            : 'Produtos disponíveis na Loja',
        onTap: () => _selecionar(_gerencia ? 1 : 3),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _bipar,
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Ler código'),
      ),
      if (!_gerencia && MercadoFirebase.spark)
        StreamBuilder(
          stream: _meusCorredores,
          builder: (context, estado) {
            final nomes = estado.data?.docs
                .map((doc) => doc.data()['nome'] as String)
                .join(', ');
            return ListTile(
              leading: const Icon(Icons.place_outlined),
              title: const Text('Meus corredores'),
              subtitle: Text(
                nomes == null || nomes.isEmpty
                    ? 'Aguardando atribuição da gestão'
                    : nomes,
              ),
            );
          },
        ),
      if (_gerencia) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _novaEntrada,
          icon: const Icon(Icons.add),
          label: const Text('Novo produto ou entrada'),
        ),
      ],
      const SizedBox(height: 16),
      CartaoPainel(
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(
            cache ? Icons.cloud_off_outlined : Icons.cloud_done_outlined,
          ),
          title: Text(cache ? 'Exibindo a última cópia' : 'Estoque conectado'),
          subtitle: Text(
            cache
                ? 'Os saldos podem mudar quando a conexão voltar.'
                : 'Os saldos vêm do mercado compartilhado.',
          ),
        ),
      ),
    ],
  );

  Future<void> _abrirSincronizacao() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => _SincronizacaoMercado(fila: _fila)),
    );
    if (mounted) setState(() {});
  }

  Widget _mais(Map<String, dynamic>? info) => ListView(
    key: const PageStorageKey('mercado-mais'),
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: [
      const MarcaStokio(altura: 28),
      const SizedBox(height: 16),
      if (_gerencia) ...[
        if (MercadoFirebase.spark)
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Atividades da equipe'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _abrir(
              AtividadesMercadoScreen(
                mercadoId: widget.mercadoId,
                cargo: widget.cargo,
              ),
            ),
          ),
        ListTile(
          leading: const Icon(Icons.groups_outlined),
          title: const Text('Minha equipe'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _abrir(
            _Equipe(mercadoId: widget.mercadoId, cargoAtual: widget.cargo),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.place_outlined),
          title: const Text('Corredores'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _abrir(_Corredores(mercadoId: widget.mercadoId)),
        ),
        if (info?['codigoConvite'] case final String codigo)
          ListTile(
            leading: const Icon(Icons.person_add_outlined),
            title: const Text('Convidar funcionário'),
            trailing: const Icon(Icons.share_outlined),
            onTap: () => _copiarConvite(codigo),
          ),
      ],
      if (_gerencia)
        ListTile(
          leading: const Icon(Icons.sync),
          title: const Text('Sincronização'),
          subtitle: Text(
            _fila.pendentes == 0
                ? 'Nenhuma entrada pendente'
                : '${_fila.pendentes} entradas no aparelho',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: _abrirSincronizacao,
        ),
      ListTile(
        leading: const Icon(Icons.settings_outlined),
        title: const Text('Configurações'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _abrir(const ConfiguracoesScreen(compartilhado: true)),
      ),
      if (!widget.apenasGestao && widget.cargo == 'dono')
        ListTile(
          leading: const Icon(Icons.phone_android),
          title: const Text('Estoque deste aparelho'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _abrir(const ShellScreen()),
        ),
      if (widget.atualizarEstoque != null)
        ListTile(
          leading: const Icon(Icons.refresh),
          title: const Text('Atualizar dados do mercado'),
          onTap: widget.atualizarEstoque,
        ),
      if (widget.trazerDadosLocais != null)
        ListTile(
          leading: const Icon(Icons.cloud_upload_outlined),
          title: const Text('Trazer estoque deste aparelho'),
          onTap: widget.trazerDadosLocais,
        ),
      ListTile(
        leading: const Icon(Icons.logout),
        title: const Text('Sair da conta'),
        onTap: MercadoFirebase.auth.signOut,
      ),
    ],
  );

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _dados,
    builder: (context, mercado) {
      final info = mercado.data?.data();
      if (widget.apenasGestao) {
        return Scaffold(
          appBar: AppBar(title: const Text('Equipe e mercado')),
          body: _mais(info),
        );
      }
      final nome = info?['nome'] as String? ?? 'Mercado';
      return PopScope(
        canPop: _aba == 0,
        onPopInvokedWithResult: (saiu, _) {
          if (!saiu && _aba != 0) _selecionar(0);
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(switch (_aba) {
              1 => 'Estoque',
              3 => 'Loja',
              4 => 'Mais',
              _ => 'Início',
            }),
          ),
          floatingActionButton:
              (_gerencia && _aba == 1) ||
                  (_aba == 3 && (_gerencia || MercadoFirebase.spark))
              ? FloatingActionButton.extended(
                  onPressed: _gerencia
                      ? () => _novaEntrada(null, _aba == 3)
                      : _entradaEquipe,
                  icon: const Icon(Icons.add),
                  label: Text(_gerencia ? 'Nova entrada' : 'Adicionar à Loja'),
                )
              : null,
          bottomNavigationBar: NavegacaoMovimenta(
            indice: _aba,
            selecionar: _selecionar,
            ler: _bipar,
          ),
          body: Column(
            children: [
              if (!widget.apenasGestao && _gerencia && _fila.pendentes > 0)
                ListTile(
                  leading: const Icon(Icons.sync_problem_outlined),
                  subtitle: const Text(
                    'Salvo no aparelho, aguardando sincronização',
                  ),
                  title: Text('${_fila.pendentes} entradas pendentes'),
                  trailing: TextButton(
                    onPressed: _sincronizar,
                    child: const Text('Sincronizar'),
                  ),
                ),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _produtos,
                  builder: (context, dados) {
                    if (_aba == 4) return _mais(info);
                    if (dados.hasError) {
                      return const EstadoVazio(
                        icone: Icons.cloud_off_outlined,
                        titulo: 'Não foi possível consultar o mercado',
                        texto: 'Confira a conexão ou o acesso da sua conta.',
                      );
                    }
                    if (!dados.hasData)
                      return const Center(child: CircularProgressIndicator());
                    final docs = dados.data!.docs;
                    return switch (_aba) {
                      1 => _lista(docs, loja: false),
                      3 => _lista(docs, loja: true),
                      _ => _inicio(
                        nome,
                        docs.length,
                        dados.data!.metadata.isFromCache,
                      ),
                    };
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _SincronizacaoMercado extends StatefulWidget {
  const _SincronizacaoMercado({required this.fila});
  final FilaEntradasMercado fila;

  @override
  State<_SincronizacaoMercado> createState() => _SincronizacaoMercadoState();
}

class _SincronizacaoMercadoState extends State<_SincronizacaoMercado> {
  bool _sincronizando = false;

  Future<void> _sincronizar() async {
    setState(() => _sincronizando = true);
    try {
      await widget.fila.sincronizar();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'A fila continua no aparelho. Confira a conexão e tente novamente.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sincronizando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fila = widget.fila;
    final ultima = fila.ultimaSincronizacao;
    return Scaffold(
      appBar: AppBar(title: const Text('Sincronização')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ResumoDestaque(
            rotulo: 'Entradas pendentes',
            valor: '${fila.pendentes}',
            detalhe: ultima == null
                ? 'Nenhuma sincronização registrada'
                : 'Última sincronização: ${formatarQuando(ultima)}',
          ),
          const SizedBox(height: 16),
          for (final entrada in fila.resumo)
            ListTile(
              leading: const Icon(Icons.cloud_upload_outlined),
              title: Text(entrada.nome),
              subtitle: Text('${entrada.quantidade} un. · aguardando envio'),
            ),
          if (fila.pendentes > 0)
            FilledButton(
              onPressed: _sincronizando ? null : _sincronizar,
              child: Text(
                _sincronizando ? 'Sincronizando…' : 'Sincronizar agora',
              ),
            ),
        ],
      ),
    );
  }
}

class _LinhaMercado extends StatefulWidget {
  const _LinhaMercado({
    super.key,
    required this.produto,
    required this.destino,
    required this.onTap,
  });

  final _Doc produto;
  final String destino;
  final VoidCallback onTap;

  @override
  State<_LinhaMercado> createState() => _LinhaMercadoState();
}

class _LinhaMercadoState extends State<_LinhaMercado> {
  late final _lotes = widget.produto.reference
      .collection('lotes')
      .where('destino', isEqualTo: widget.destino)
      .snapshots();

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _lotes,
        builder: (context, lote) {
          final dados = widget.produto.data();
          final posicoes = lote.data?.docs;
          final saldo = posicoes?.fold(
            0,
            (q, p) => q + (p.data()['quantidade'] as num).toInt(),
          );
          final validades =
              posicoes
                  ?.map((p) => p.data()['validade'])
                  .whereType<Timestamp>()
                  .toList()
                ?..sort();
          final validade = validades?.firstOrNull?.toDate();
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(dados['nome'] as String? ?? 'Produto'),
            subtitle: Text(
              [
                dados['categoria'] as String? ?? 'Outros',
                if (validade != null) 'Vence ${formatarData(validade)}',
              ].join(' · '),
            ),
            trailing: Text(
              saldo == null ? '—' : '$saldo ${dados['unidade'] ?? 'un'}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            onTap: widget.onTap,
          );
        },
      );
}

class _ProdutoMercado extends StatefulWidget {
  const _ProdutoMercado({required this.referencia, required this.gerencia});
  final DocumentReference<Map<String, dynamic>> referencia;
  final bool gerencia;
  @override
  State<_ProdutoMercado> createState() => _ProdutoMercadoState();
}

class _ProdutoMercadoState extends State<_ProdutoMercado> {
  late final _ficha = widget.referencia.snapshots();
  late final _lotes =
      (widget.gerencia
              ? widget.referencia.collection('lotes')
              : widget.referencia
                    .collection('lotes')
                    .where('destino', isEqualTo: 'loja'))
          .snapshots(includeMetadataChanges: true);
  static const _diasAviso = 7;

  void _aviso(String texto) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(texto)));
  }

  void _atualizar(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, Object?> campos,
  ) {
    unawaited(
      ref
          .update({...campos, 'atualizadoEm': FieldValue.serverTimestamp()})
          .then(
            (_) => _aviso('Sincronizado.'),
            onError: (Object _) =>
                _aviso('Não foi possível salvar a alteração.'),
          ),
    );
    _aviso(
      'Alteração enviada. Pode aguardar sincronização se estiver offline.',
    );
  }

  bool _ajustando = false;

  Future<void> _ajustarSaldo(String destino, List<_Doc> lotes) async {
    if (_ajustando) return;
    final posicoes = lotes
        .where((p) => p.data()['destino'] == destino)
        .toList();
    final anterior = posicoes.fold(
      0,
      (q, p) => q + (p.data()['quantidade'] as int),
    );
    final semLocal = posicoes
        .where((p) => p.data()['local'] == null && p.data()['validade'] == null)
        .fold(0, (q, p) => q + (p.data()['quantidade'] as int));
    String loteId = '';
    var novo = anterior;
    final formulario = GlobalKey<FormState>();
    setState(() => _ajustando = true);
    try {
      final confirmado = await showDialog<bool>(
        context: context,
        builder: (dialogo) => StatefulBuilder(
          builder: (context, atualizar) => AlertDialog(
            title: Text(
              'Quantidade atual · ${destino == 'loja' ? 'Loja' : 'Estoque'}',
            ),
            scrollable: true,
            content: Form(
              key: formulario,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: '$anterior',
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Saldo desejado',
                      helperText: '$anterior → $novo',
                    ),
                    onChanged: (v) =>
                        atualizar(() => novo = int.tryParse(v) ?? -1),
                    validator: (_) => novo < 0 ? 'Informe o novo saldo.' : null,
                  ),
                  if (novo < anterior)
                    DropdownButtonFormField<String>(
                      initialValue: loteId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Retirar de',
                      ),
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text('Sem localização e validade ($semLocal)'),
                        ),
                        for (final p in posicoes)
                          DropdownMenuItem(
                            value: p.id,
                            child: Text(
                              '${p.data()['local'] ?? 'Sem localização'} · ${p.data()['quantidade']} un. · ${p.data()['validade'] is Timestamp ? formatarData((p.data()['validade'] as Timestamp).toDate()) : 'Sem validade'}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (valor) =>
                          atualizar(() => loteId = valor ?? ''),
                      validator: (_) {
                        final limite = loteId.isEmpty
                            ? semLocal
                            : posicoes
                                      .firstWhere((p) => p.id == loteId)
                                      .data()['quantidade']
                                  as int;
                        return anterior - novo > limite
                            ? 'Escolha uma posição com saldo suficiente.'
                            : null;
                      },
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogo, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  if (formulario.currentState!.validate())
                    Navigator.pop(dialogo, true);
                },
                child: const Text('Confirmar ajuste'),
              ),
            ],
          ),
        ),
      );
      if (!mounted || confirmado != true || novo == anterior) return;
      final produto = widget.referencia;
      await MercadoFirebase.chamar('corrigirSaldo', {
        'mercadoId': produto.parent.parent!.id,
        'produtoId': produto.id,
        'ajusteId': produto.collection('ajustes').doc().id,
        'destino': destino,
        'anterior': anterior,
        'novo': novo,
        if (novo < anterior && loteId.isNotEmpty) 'loteId': loteId,
      });
      if (mounted) _aviso('Ajuste sincronizado.');
    } on FirebaseFunctionsException catch (erro) {
      if (mounted)
        _aviso(erro.message ?? 'Não foi possível sincronizar o ajuste.');
    } on StateError catch (erro) {
      if (mounted) _aviso(erro.message);
    } on FirebaseException {
      if (mounted) _aviso('Não foi possível sincronizar o ajuste.');
    } finally {
      if (mounted) setState(() => _ajustando = false);
    }
  }

  Future<void> _editarPreco(double preco) async {
    final novo = await showDialog<double>(
      context: context,
      builder: (_) => _EditarValor(preco: preco),
    );
    if (novo == null || !mounted) return;
    if (!MercadoFirebase.spark) {
      _atualizar(widget.referencia, {'preco': novo});
      return;
    }
    try {
      await LojaEquipe(widget.referencia.parent.parent!.id)
          .editarPreco(widget.referencia, novo);
      _aviso('Preço atualizado.');
    } catch (_) {
      _aviso('Não foi possível salvar o preço.');
    }
  }

  Future<void> _editarData(_Doc lote, DateTime? anterior) async {
    final edicao = await showDialog<(bool, DateTime?)>(
      context: context,
      builder: (_) => _EditarValidade(anterior: anterior),
    );
    if (edicao != null && mounted) {
      final data = edicao.$2;
      try {
        if (MercadoFirebase.spark) {
          await LojaEquipe(widget.referencia.parent.parent!.id)
              .editarValidade(widget.referencia, lote.reference, data);
          _aviso('Validade atualizada.');
          return;
        }
        final batch = widget.referencia.firestore.batch();
        final agora = FieldValue.serverTimestamp();
        batch.update(lote.reference, {
          'validade': data == null ? null : Timestamp.fromDate(data),
          'atualizadoEm': agora,
        });
        batch.update(widget.referencia, {'atualizadoEm': agora});
        await batch.commit();
      } on FirebaseException catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Não foi possível salvar a validade.'),
            ),
          );
        }
      }
    }
  }

  (String, Color) _validade(DateTime? data) {
    if (data == null) return ('Validade não informada', Colors.blueGrey);
    final dias = -diasDesde(data);
    if (dias < 0) return ('Vencido', Colors.red);
    if (dias <= _diasAviso) return ('Próximo do vencimento', Colors.amber);
    return ('Dentro do prazo', Colors.green);
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: _ficha,
    builder: (context, ficha) {
      final d = ficha.data?.data();
      return Scaffold(
        appBar: AppBar(title: Text(d?['nome'] as String? ?? 'Produto')),
        body: d == null
            ? Center(
                child: Text(
                  ficha.hasError
                      ? 'Acesso indisponível.'
                      : 'Carregando produto…',
                ),
              )
            : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _lotes,
                builder: (context, snapshot) {
                  final preco = (d['preco'] as num?)?.toDouble() ?? 0;
                  final lotes = [...?snapshot.data?.docs]
                    ..sort((a, b) {
                      final primeira = a.data()['validade'] as Timestamp?;
                      final segunda = b.data()['validade'] as Timestamp?;
                      if (primeira == null) return segunda == null ? 0 : 1;
                      return segunda == null ? -1 : primeira.compareTo(segunda);
                    });
                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (widget.gerencia && snapshot.hasData)
                        for (final (area, rotulo) in [
                          ('loja', 'Loja'),
                          ('estoque', 'Estoque'),
                        ])
                          ListTile(
                            title: Text(rotulo),
                            subtitle: Text(
                              '${lotes.where((p) => p.data()['destino'] == area).fold(0, (q, p) => q + (p.data()['quantidade'] as int))} unidades',
                            ),
                            trailing: const Icon(Icons.edit_outlined),
                            onTap: _ajustando
                                ? null
                                : () => _ajustarSaldo(area, lotes),
                          ),
                      ListTile(
                        title: const Text('Preço'),
                        subtitle: Text(formatarPreco(preco)),
                        trailing: const Icon(Icons.edit),
                        onTap: () => _editarPreco(preco),
                      ),
                      if (snapshot.data?.metadata.hasPendingWrites == true)
                        const Text(
                          'Salvo no dispositivo, aguardando sincronização',
                        ),
                      if (snapshot.hasError)
                        const Text('Não foi possível consultar os lotes.'),
                      for (final lote in lotes)
                        Builder(
                          builder: (context) {
                            final dados = lote.data();
                            final data = (dados['validade'] as Timestamp?)
                                ?.toDate();
                            final (rotulo, cor) = _validade(data);
                            return Card(
                              child: ListTile(
                                leading: Icon(Icons.event_outlined, color: cor),
                                title: Text(rotulo),
                                subtitle: Text(
                                  (data == null
                                          ? ''
                                          : formatarData(data) + ' · ') +
                                      dados['quantidade'].toString() +
                                      ' · ' +
                                      dados['destino'].toString() +
                                      (dados['local'] == null
                                          ? ''
                                          : ' · ${dados['local']}'),
                                ),
                                trailing: const Icon(Icons.edit_outlined),
                                onTap: () => _editarData(lote, data),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
      );
    },
  );
}

class _EditarValidade extends StatefulWidget {
  const _EditarValidade({required this.anterior});
  final DateTime? anterior;
  @override
  State<_EditarValidade> createState() => _EditarValidadeState();
}

class _EditarValidadeState extends State<_EditarValidade> {
  final _form = GlobalKey<FormState>();
  late DateTime? _data = widget.anterior;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Validade do lote'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CampoData(
            rotulo: 'Validade',
            valor: _data,
            aoMudar: (valor) => _data = valor,
            aoFotografar: () async {
              final lida = await conferirFoto<DataLida>(
                context,
                tipo: 'validade',
                interpretar: (foto) => foto.validades,
                rotulo: (v) => v.trecho,
              );
              if (lida != null && mounted) setState(() => _data = lida.data);
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate())
            Navigator.pop(context, (true, _data));
        },
        child: const Text('Salvar alterações'),
      ),
    ],
  );
}

class _EditarValor extends StatefulWidget {
  const _EditarValor({required this.preco});
  final double preco;
  @override
  State<_EditarValor> createState() => _EditarValorState();
}

class _EditarValorState extends State<_EditarValor> {
  late final _campo = TextEditingController(
    text: widget.preco.toStringAsFixed(2).replaceAll('.', ','),
  );
  final _form = GlobalKey<FormState>();
  double? get _valor =>
      double.tryParse(_campo.text.trim().replaceAll(',', '.'));
  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Editar preço'),
    content: Form(
      key: _form,
      child: TextFormField(
        controller: _campo,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (_) {
          final v = _valor;
          return v != null && v.isFinite && v >= 0 && v <= 9999999
              ? null
              : 'Informe um preço válido.';
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) Navigator.pop(context, _valor);
        },
        child: const Text('Salvar alterações'),
      ),
    ],
  );
}

class _Equipe extends StatelessWidget {
  const _Equipe({required this.mercadoId, required this.cargoAtual});
  final String cargoAtual;
  final String mercadoId;

  Future<void> _acao(BuildContext context, _Doc membro, String acao) async {
    if (acao == 'corredor') {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => _Corredores(mercadoId: mercadoId, atribuir: membro),
        ),
      );
      return;
    }
    String? cargo;
    if (acao == 'aprovar' || acao == 'cargo') {
      cargo = await showDialog<String>(
        context: context,
        builder: (dialogo) => SimpleDialog(
          title: const Text('Escolher cargo'),
          children: [
            for (final cargo in [
              'funcionario',
              if (cargoAtual == 'dono' || !MercadoFirebase.spark) 'gerente',
              if (!MercadoFirebase.spark) 'dono',
            ])
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogo, cargo),
                child: Text(cargo),
              ),
          ],
        ),
      );
      if (cargo == null) return;
    }
    try {
      await MercadoFirebase.chamar('alterarEquipe', {
        'uid': membro.id,
        'acao': acao,
        'cargo': cargo,
      });
    } catch (_) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível atualizar o vínculo.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Minha Equipe'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Solicitações pendentes'),
            Tab(text: 'Membros ativos'),
          ],
        ),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: MercadoFirebase.banco
            .collection('users')
            .where('mercadoId', isEqualTo: mercadoId)
            .snapshots(),
        builder: (context, estado) {
          if (estado.hasError)
            return const Center(child: Text('A equipe não está disponível.'));
          if (!estado.hasData)
            return const Center(child: CircularProgressIndicator());
          final equipe = estado.data!.docs;
          return TabBarView(
            children: [
              for (final status in ['pendente', 'ativo'])
                ListView(
                  children: [
                    for (final membro in equipe.where(
                      (e) => e.data()['status'] == status,
                    ))
                      ListTile(
                        title: Text(membro.data()['nome'] as String? ?? ''),
                        subtitle: Text(membro.data()['cargo'] as String? ?? ''),
                        trailing:
                            membro.id == MercadoFirebase.auth.currentUser?.uid
                            ? null
                            : PopupMenuButton<String>(
                                onSelected: (acao) =>
                                    _acao(context, membro, acao),
                                itemBuilder: (_) => status == 'pendente'
                                    ? const [
                                        PopupMenuItem(
                                          value: 'aprovar',
                                          child: Text('Aprovar'),
                                        ),
                                        PopupMenuItem(
                                          value: 'recusar',
                                          child: Text('Recusar'),
                                        ),
                                      ]
                                    : [
                                        if (MercadoFirebase.spark &&
                                            membro.data()['cargo'] ==
                                                'funcionario')
                                          const PopupMenuItem(
                                            value: 'corredor',
                                            child: Text('Atribuir corredor'),
                                          ),
                                        const PopupMenuItem(
                                          value: 'cargo',
                                          child: Text('Alterar cargo'),
                                        ),
                                        PopupMenuItem(
                                          value: 'remover',
                                          child: Text('Remover'),
                                        ),
                                      ],
                              ),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _Corredores extends StatelessWidget {
  const _Corredores({required this.mercadoId, this.atribuir});
  final _Doc? atribuir;
  final String mercadoId;

  CollectionReference<Map<String, dynamic>> get _colecao =>
      MercadoFirebase.mercado(mercadoId).collection('corredores');

  Future<void> _gravar(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic>? resultado,
    Map<String, dynamic>? anterior,
  ) async {
    if (!MercadoFirebase.spark) {
      if (resultado == null) {
        await ref.delete();
      } else {
        await ref.set(resultado);
      }
      return;
    }
    final atividade = AtividadeMercado(mercadoId);
    final membro = await atividade.membroAtual();
    final batch = ref.firestore.batch();
    if (resultado == null) {
      batch.delete(ref);
    } else {
      batch.set(ref, resultado);
    }
    if (membro['cargo'] == 'gerente') {
      final acao = resultado == null
          ? 'Excluiu'
          : anterior == null
          ? 'Criou'
          : 'Atualizou';
      final nome = (resultado ?? anterior)?['nome'] ?? 'Corredor';
      final antes =
          anterior?['funcionarioResponsavelNome'] ?? 'Sem responsável';
      final depois =
          resultado?['funcionarioResponsavelNome'] ?? 'Sem responsável';
      batch.set(
        atividade.registros.doc(),
        atividade.dados(
          membro,
          'corredor',
          '$acao $nome · $antes → $depois',
          ref.id,
        ),
      );
    }
    await batch.commit();
  }

  Future<void> _editar(BuildContext context, [_Doc? corredor]) async {
    try {
      final equipe = await MercadoFirebase.banco
          .collection('users')
          .where('mercadoId', isEqualTo: mercadoId)
          .get();
      if (!context.mounted) return;
      final resultado = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => _EditarCorredor(
          inicial: corredor?.data(),
          responsavelInicial: atribuir?.id,
          membros: equipe.docs
              .where(
                (m) =>
                    m.data()['status'] == 'ativo' &&
                    (atribuir == null || m.id == atribuir!.id),
              )
              .toList(),
        ),
      );
      if (resultado != null)
        await _gravar(
          corredor?.reference ?? _colecao.doc(),
          resultado,
          corredor?.data(),
        );
    } catch (_) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível alterar o corredor.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        atribuir == null
            ? 'Corredores'
            : 'Corredor de ${atribuir!.data()['nome']}',
      ),
    ),
    floatingActionButton: FloatingActionButton(
      onPressed: () => _editar(context),
      child: const Icon(Icons.add),
    ),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _colecao.snapshots(),
      builder: (context, dados) {
        if (dados.hasError)
          return const Center(child: Text('Corredores indisponíveis.'));
        if (!dados.hasData)
          return const Center(child: CircularProgressIndicator());
        return ListView(
          children: [
            for (final corredor in dados.data!.docs)
              ListTile(
                title: Text(corredor.data()['nome'] as String),
                subtitle: Text(
                  corredor.data()['funcionarioResponsavelNome'] as String? ??
                      '',
                ),
                onTap: () => _editar(context, corredor),
                trailing: IconButton(
                  tooltip: 'Excluir corredor',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final excluir = await showDialog<bool>(
                      context: context,
                      builder: (d) => AlertDialog(
                        title: const Text('Excluir corredor?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(d),
                            child: const Text('Cancelar'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(d, true),
                            child: const Text('Excluir'),
                          ),
                        ],
                      ),
                    );
                    if (excluir == true) {
                      try {
                        await _gravar(
                          corredor.reference,
                          null,
                          corredor.data(),
                        );
                      } catch (_) {
                        if (context.mounted)
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Não foi possível excluir o corredor.',
                              ),
                            ),
                          );
                      }
                    }
                  },
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _EditarCorredor extends StatefulWidget {
  const _EditarCorredor({
    required this.inicial,
    required this.membros,
    this.responsavelInicial,
  });
  final Map<String, dynamic>? inicial;
  final String? responsavelInicial;
  final List<_Doc> membros;
  @override
  State<_EditarCorredor> createState() => _EditarCorredorState();
}

class _EditarCorredorState extends State<_EditarCorredor> {
  late final _nome = TextEditingController(
    text: widget.inicial?['nome'] as String?,
  );
  late var _id =
      widget.responsavelInicial ??
      (widget.membros.any(
            (m) => m.id == widget.inicial?['funcionarioResponsavelId'],
          )
          ? widget.inicial!['funcionarioResponsavelId'] as String
          : '');
  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Editar corredor'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nome,
            maxLength: 120,
            decoration: const InputDecoration(labelText: 'Nome do corredor'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _id,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Responsável'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Sem responsável')),
              for (final membro in widget.membros)
                DropdownMenuItem(
                  value: membro.id,
                  child: Text(
                    membro.data()['nome'] as String,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) => setState(() => _id = id ?? ''),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _nome.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, {
                'nome': _nome.text.trim(),
                'funcionarioResponsavelId': _id,
                'funcionarioResponsavelNome': _id.isEmpty
                    ? ''
                    : widget.membros
                          .firstWhere((m) => m.id == _id)
                          .data()['nome'],
              }),
        child: const Text('Salvar'),
      ),
    ],
  );
}
