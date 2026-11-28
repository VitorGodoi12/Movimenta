import 'package:flutter/services.dart';
import 'package:stokio/services/backup_service.dart';
import 'package:stokio/services/primeiro_acesso.dart';
import 'package:stokio/theme/tema_preferencia.dart';
import 'package:stokio/widgets/dialogos.dart';
import 'package:stokio/widgets/painel_acesso.dart';
import 'package:flutter/material.dart';
import 'package:stokio/models/cliente.dart';
import 'package:stokio/screens/shell_screen.dart';
import 'package:stokio/services/perfil_service.dart';
import 'package:stokio/theme/app_theme.dart';

/// Primeira entrada do modo local.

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

  @override
  void dispose() {
    _nome.dispose();
    _estabelecimento.dispose();
    _email.dispose();
    super.dispose();
  }

  String? _obrigatorio(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Preencha este campo.' : null;

  bool _ocupado = false;

  Future<void> _comecar() async {
    if (_ocupado) return;
    if (perfil.cliente == null && !_chave.currentState!.validate()) return;
    setState(() => _ocupado = true);
    try {
      if (perfil.cliente == null) {
        await perfil.definirCliente(
          Cliente(
            nome: _nome.text.trim(),
            estabelecimento: _estabelecimento.text.trim(),
            email: _email.text.trim(),
          ),
        );
      }
      await PrimeiroAcesso.concluir();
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
      if (mounted)
        avisar(context, 'Backup restaurado. Confira seu perfil e continue.');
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
    final t = Theme.of(context).textTheme;
    return PainelAcesso(
      titulo: 'Bem-vindo ao Movimenta',
      descricao: 'Configure o acesso ou continue com os dados deste aparelho.',
      child: Form(
        key: _chave,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (perfil.cliente == null) ...[
              Text(
                'Vamos configurar o básico',
                style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Seus dados ficam salvos neste aparelho.',
                style: t.bodyMedium?.copyWith(
                  color: context.cores.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nome,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Seu nome',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: _obrigatorio,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _estabelecimento,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nome do estabelecimento',
                  prefixIcon: Icon(Icons.storefront_outlined),
                ),
                validator: _obrigatorio,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail (opcional)',
                  prefixIcon: Icon(Icons.mail_outline),
                ),
              ),
            ] else
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.storefront_outlined),
                title: Text(perfil.cliente!.estabelecimento),
                subtitle: Text('Perfil de ' + perfil.cliente!.nomeExibicao),
              ),
            const SizedBox(height: 16),
            ValueListenableBuilder(
              valueListenable: TemaPreferencia.modo,
              builder: (context, modo, _) => DropdownButtonFormField<ThemeMode>(
                initialValue: modo,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Aparência',
                  prefixIcon: Icon(Icons.contrast),
                ),
                items: const [
                  DropdownMenuItem(
                    value: ThemeMode.system,
                    child: Text('Seguir o aparelho'),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.light,
                    child: Text('Claro'),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.dark,
                    child: Text('Escuro'),
                  ),
                ],
                onChanged: _ocupado
                    ? null
                    : (novo) {
                        if (novo != null) TemaPreferencia.definir(novo);
                      },
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _ocupado ? null : _comecar,
              child: Text(
                perfil.cliente == null
                    ? 'Começar a usar'
                    : 'Continuar para meu estoque',
              ),
            ),
            TextButton.icon(
              onPressed: _ocupado ? null : _restaurar,
              icon: const Icon(Icons.settings_backup_restore),
              label: const Text('Restaurar backup copiado'),
            ),
          ],
        ),
      ),
    );
  }
}
