import 'package:stokio/utils/entrada_rapida.dart';
import 'package:flutter/services.dart';
import 'package:stokio/services/backup_service.dart';
import 'package:stokio/widgets/dialogos.dart';
import 'package:stokio/widgets/painel_acesso.dart';
import 'package:flutter/material.dart';
import 'package:stokio/models/cliente.dart';
import 'package:stokio/screens/shell_screen.dart';
import 'package:stokio/services/perfil_service.dart';
import 'package:stokio/theme/app_theme.dart';

/// Acesso ao perfil armazenado neste aparelho.

class BoasVindasScreen extends StatefulWidget {
  const BoasVindasScreen({super.key});

  @override
  State<BoasVindasScreen> createState() => _BoasVindasScreenState();
}

class _BoasVindasScreenState extends State<BoasVindasScreen> {
  final _chave = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _estabelecimento = TextEditingController();
  final _email = TextEditingController();
  final _telefone = TextEditingController();
  final _endereco = TextEditingController();

  @override
  void dispose() {
    _nome.dispose();
    _estabelecimento.dispose();
    _email.dispose();
    _telefone.dispose();
    _endereco.dispose();
    super.dispose();
  }

  String? _obrigatorio(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Preencha este campo.' : null;

  bool _ocupado = false;
  bool _cadastro = false;

  Future<void> _comecar() async {
    if (_ocupado) return;
    if (perfil.cliente == null) {
      if (!_cadastro) {
        avisar(
          context,
          'Ainda não há um perfil neste aparelho. Toque em Criar conta.',
        );
        return;
      }
      if (!_chave.currentState!.validate()) return;
    }
    setState(() => _ocupado = true);
    try {
      if (perfil.cliente == null) {
        await perfil.definirCliente(
          Cliente(
            nome: _nome.text.trim(),
            estabelecimento: _estabelecimento.text.trim(),
            email: _email.text.trim(),
            telefone: _telefone.text.trim(),
            endereco: _endereco.text.trim(),
          ),
        );
      }
      if (!mounted) return;
      Navigator.pushReplacement<void, void>(
        context,
        MaterialPageRoute(builder: (_) => const ShellScreen()),
      );
    } catch (_) {
      if (mounted)
        avisar(context, 'Não foi possível abrir o estoque. Tente novamente.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _restaurar() async {
    setState(() => _ocupado = true);
    try {
      final texto = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (!mounted) return;
      if (texto == null || texto.trim().isEmpty) {
        avisar(context, 'Copie o texto do backup e volte para restaurar.');
        return;
      }
      final resumo = BackupService.testar(texto);
      final ok = await confirmar(
        context,
        titulo: 'Restaurar backup?',
        texto:
            'O backup tem ' +
            resumo.produtos.toString() +
            ' produtos. Confirme para substituir os dados locais.',
        rotuloConfirmar: 'Restaurar',
        destrutivo: true,
      );
      if (!ok || !mounted) return;
      await BackupService.importar(texto);
      if (mounted) {
        setState(() => _cadastro = false);
        avisar(
          context,
          'Backup restaurado. Toque em Entrar para abrir seu estoque.',
        );
      }
    } catch (_) {
      if (mounted)
        avisar(
          context,
          'O texto copiado não é um backup válido ou não pôde ser restaurado.',
        );
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cliente = perfil.cliente;
    final t = Theme.of(context).textTheme;
    return PainelAcesso(
      titulo: _cadastro ? 'Seu primeiro acesso' : 'Bem-vindo ao Movimenta',
      descricao: _cadastro
          ? 'Crie o perfil do seu estabelecimento.'
          : 'Acesse seu estoque ou cadastre seu estabelecimento.',
      child: Form(
        key: _chave,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_cadastro) ...[
              Text('Dados do dono', style: t.titleMedium),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nome,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nome do dono',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: _obrigatorio,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'E-mail para contato',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
                validator: validarEmail,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _telefone,
                inputFormatters: const [MascaraTelefone()],
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Telefone com DDD',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: validarTelefoneBrasileiro,
              ),
              const SizedBox(height: 20),
              Text('Dados do estabelecimento', style: t.titleMedium),
              const SizedBox(height: 8),
              TextFormField(
                controller: _estabelecimento,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nome do mercado',
                  prefixIcon: Icon(Icons.storefront_outlined),
                ),
                validator: _obrigatorio,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _endereco,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Endereço do mercado (opcional)',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _ocupado ? null : _comecar,
                child: const Text('Criar perfil'),
              ),
              TextButton(
                onPressed: _ocupado
                    ? null
                    : () => setState(() => _cadastro = false),
                child: const Text('Voltar para Entrar'),
              ),
            ] else ...[
              Text(
                cliente?.estabelecimento ?? 'Acesso neste aparelho',
                style: t.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                cliente == null
                    ? 'Cadastre um perfil para começar.'
                    : 'Perfil de ${cliente.nomeExibicao}',
                style: t.bodyMedium?.copyWith(
                  color: context.cores.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _ocupado ? null : _comecar,
                icon: const Icon(Icons.login),
                label: const Text('Entrar'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _ocupado
                    ? null
                    : () {
                        if (cliente == null) {
                          setState(() => _cadastro = true);
                        } else {
                          avisar(
                            context,
                            'Já há um perfil neste aparelho. Entre para editá-lo pelo menu do perfil.',
                          );
                        }
                      },
                icon: const Icon(Icons.person_add_outlined),
                label: const Text('Criar conta'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _ocupado ? null : _restaurar,
                icon: const Icon(Icons.settings_backup_restore),
                label: const Text('Restaurar backup copiado'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
