import 'package:stokio/services/atividade_mercado.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:stokio/models/cliente.dart';
import 'package:stokio/screens/mercado/mercado_screen.dart';
import 'package:stokio/screens/shell_screen.dart';
import 'package:stokio/services/estoque_compartilhado.dart';
import 'package:stokio/services/estoque_service.dart';
import 'package:stokio/services/fila_entradas_mercado.dart';
import 'package:stokio/services/mercado_firebase.dart';
import 'package:stokio/services/notificacoes.dart';
import 'package:stokio/services/perfil_service.dart';

class MercadoUnificadoScreen extends StatefulWidget {
  const MercadoUnificadoScreen({
    super.key,
    required this.uid,
    required this.mercadoId,
    required this.cargo,
    required this.membro,
  });

  final String uid;
  final String mercadoId;
  final String cargo;
  final Map<String, dynamic> membro;

  @override
  State<MercadoUnificadoScreen> createState() => _MercadoUnificadoScreenState();
}

class _MercadoUnificadoScreenState extends State<MercadoUnificadoScreen> {
  late final EstoqueService _local;
  late final _remoto = EstoqueCompartilhado(
    MercadoFirebase.mercado(widget.mercadoId),
    widget.uid,
    widget.membro['nome'] as String,
  );
  late final _estoque = EstoqueService(persistirNaNuvem: _salvar);
  late final _perfil = PerfilService(
    sufixo: '_${widget.uid}_${widget.mercadoId}',
  );
  final _avisos = GlobalKey<ScaffoldMessengerState>();
  final _navegador = GlobalKey<NavigatorState>();
  final _rotaPrincipal = ValueNotifier(true);
  StreamSubscription<dynamic>? _alteracoes;
  StreamSubscription<dynamic>? _fichas;
  StreamSubscription<dynamic>? _corredores;
  Timer? _atualizacao;
  List<StreamSubscription<dynamic>> _atividades = [];
  bool _recarregar = false;
  bool _pronto = false;
  bool _ocupado = false;
  bool _falha = false;

  @override
  void initState() {
    super.initState();
    // Capture o estoque local e a sessão antes de abrir as rotas do mercado.
    _local = estoque;
    unawaited(_iniciar());
  }

  Future<void> _iniciar() async {
    setState(() => _ocupado = true);
    try {
      final fila = FilaEntradasMercado(widget.uid, widget.mercadoId);
      if (fila.pendentes > 0) {
        await fila.sincronizar();
      }
      final info = (await _remoto.mercado.get()).data()!;
      await _perfil.carregar();
      final antigo = _perfil.cliente;
      _perfil.cliente = Cliente(
        nome: widget.membro['nome'] as String,
        estabelecimento: info['nome'] as String,
        email: widget.membro['email'] as String? ?? '',
        telefone: widget.membro['telefone'] as String? ?? '',
        endereco: info['endereco'] as String? ?? '',
        apelido: antigo?.apelido ?? '',
        foto: antigo?.foto,
        corAvatar: antigo?.corAvatar ?? 0,
      );
      _estoque.aplicarJson(await _remoto.carregar());
      if (!mounted) return;
      estoqueDaSessao = _estoque;
      perfilDaSessao = _perfil;
      _estoque.addListener(_notificar);
      _perfil.addListener(_notificar);
      _notificar();
      _atividades = AtividadeMercado(widget.mercadoId)
          .avisar(widget.cargo, widget.uid);
      _alteracoes = _remoto.revisao
          .snapshots()
          .skip(1)
          .listen(
            (_) => _programarAtualizacao(),
            onError: (Object _) => _programarAtualizacao(),
          );
      _fichas = _remoto.produtos
          .snapshots()
          .skip(1)
          .listen(
            (_) => _programarAtualizacao(),
            onError: (Object _) => _programarAtualizacao(),
          );
      _corredores = _remoto.mercado
          .collection('corredores')
          .snapshots()
          .skip(1)
          .listen(
            (_) => _programarAtualizacao(),
            onError: (Object _) => _programarAtualizacao(),
          );
      setState(() {
        _pronto = true;
        _falha = false;
      });
    } catch (_) {
      if (mounted) setState(() => _falha = true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _notificar() => unawaited(Notificacoes.sincronizar());

  void _programarAtualizacao() {
    _recarregar = true;
    _atualizacao?.cancel();
    _atualizacao = Timer(const Duration(milliseconds: 600), () {
      if (mounted && !_ocupado && _rotaPrincipal.value) unawaited(_atualizar());
    });
  }

  Future<void> _atualizar() async {
    if (_ocupado) return;
    _recarregar = false;
    setState(() => _ocupado = true);
    try {
      final dados = await _remoto.carregar();
      if (mounted) {
        _estoque.aplicarJson(dados);
        setState(() => _falha = false);
      }
    } catch (_) {
      _mensagem(
        'Não foi possível atualizar. Confira a conexão e tente novamente.',
      );
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _mensagem(String texto) {
    if (!mounted) return;
    _avisos.currentState?.showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _salvar(Map<String, dynamic> dados) async {
    if (!mounted || MercadoFirebase.auth.currentUser?.uid != widget.uid) {
      throw StateError('A conta mudou. Entre novamente.');
    }
    if (_ocupado) throw StateError('Aguarde a sincronização em andamento.');
    setState(() => _ocupado = true);
    try {
      await _remoto.salvar(dados);
      final atual = await _remoto.carregar();
      if (mounted) {
        _estoque.aplicarJson(atual);
        _falha = false;
      }
    } catch (erro) {
      if (!mounted) return;
      _navegador.currentState?.popUntil((rota) => rota.isFirst);
      try {
        final atual = await _remoto.carregar();
        if (mounted) _estoque.aplicarJson(atual);
      } catch (_) {
        if (mounted) setState(() => _falha = true);
      }
      _mensagem(
        erro is StateError ? '${erro.message}' : 'Confira a conexão e atualize o estoque para verificar a operação.',
      );
      rethrow;
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
        if (_recarregar && _rotaPrincipal.value) _programarAtualizacao();
      }
    }
  }

  Future<void> _trazerDados(BuildContext context) async {
    final aceitou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Trazer o estoque deste aparelho?'),
        content: const Text(
          'Os produtos, fornecedores e o histórico locais serão copiados para este mercado. '
          'O estoque compartilhado precisa estar vazio.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Copiar'),
          ),
        ],
      ),
    );
    if (aceitou != true || !mounted) return;
    if (_estoque.produtos.isNotEmpty ||
        _estoque.fornecedores.isNotEmpty ||
        _estoque.historico.isNotEmpty) {
      _mensagem(
        'O mercado já tem dados. Use Importar estoque pronto para adicionar produtos.',
      );
      return;
    }
    try {
      await _salvar(_local.toJson());
      _mensagem('Estoque copiado para o mercado.');
      if (context.mounted) Navigator.pop(context);
    } catch (_) {
      // O salvamento apresenta o erro e recarrega a versão do mercado.
    }
  }

  @override
  void dispose() {
    _atualizacao?.cancel();
    for (final atividade in _atividades) {
      unawaited(atividade.cancel());
    }
    unawaited(_alteracoes?.cancel());
    unawaited(_fichas?.cancel());
    unawaited(_corredores?.cancel());
    _estoque.removeListener(_notificar);
    _perfil.removeListener(_notificar);
    if (identical(estoqueDaSessao, _estoque)) {
      estoqueDaSessao = null;
      perfilDaSessao = null;
      unawaited(Notificacoes.limpar());
    }
    _estoque.dispose();
    _perfil.dispose();
    _rotaPrincipal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_pronto) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mercado compartilhado')),
        body: Center(
          child: _ocupado
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Não foi possível carregar o estoque do mercado.',
                    ),
                    TextButton(
                      onPressed: () => _iniciar(),
                      child: const Text('Tentar novamente'),
                    ),
                    TextButton(
                      onPressed: MercadoFirebase.auth.signOut,
                      child: const Text('Sair da conta'),
                    ),
                  ],
                ),
        ),
      );
    }
    return ScaffoldMessenger(
      key: _avisos,
      child: Stack(
        fit: StackFit.expand,
        children: [
          NotificationListener<NavigationNotification>(
            onNotification: (_) {
              _rotaPrincipal.value =
                  !(_navegador.currentState?.canPop() ?? false);
              if (_rotaPrincipal.value && _recarregar) _programarAtualizacao();
              return false;
            },
            child: NavigatorPopHandler(
              onPopWithResult: (_) => _navegador.currentState?.maybePop(),
              child: Navigator(
                key: _navegador,
                onGenerateRoute: (_) => MaterialPageRoute<void>(
                  builder: (_) => ShellScreen(
                    gestao: (context) => MercadoScreen(
                      mercadoId: widget.mercadoId,
                      cargo: widget.cargo,
                      apenasGestao: true,
                      atualizarEstoque: _atualizar,
                      trazerDadosLocais:
                          widget.cargo == 'dono' && _local.produtos.isNotEmpty
                          ? () => _trazerDados(context)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_ocupado || _falha)
            ColoredBox(
              color: Theme.of(context).colorScheme.surface
                  .withValues(alpha: .70),
              child: Center(
                child: _ocupado
                    ? const CircularProgressIndicator()
                    : FilledButton(
                        onPressed: () async {
                          await _atualizar();
                        },
                        child: const Text('Reconectar ao mercado'),
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
