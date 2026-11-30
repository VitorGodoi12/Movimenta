import 'package:flutter/material.dart';
import 'package:stokio/services/atualizacao_service.dart';
import 'package:stokio/widgets/dialogos.dart';
import 'package:url_launcher/url_launcher.dart';

class VerificarAtualizacao extends StatefulWidget {
  const VerificarAtualizacao({super.key});

  @override
  State<VerificarAtualizacao> createState() => _VerificarAtualizacaoState();
}

class _VerificarAtualizacaoState extends State<VerificarAtualizacao> {
  bool _consultando = false;

  Future<void> _verificar() async {
    setState(() => _consultando = true);
    try {
      final nova = await AtualizacaoService.verificar();
      if (!mounted) return;
      if (nova == null) {
        avisar(context, 'O Movimenta já está atualizado.');
        return;
      }
      final abrir = await showDialog<bool>(
        context: context,
        builder: (dialogo) => AlertDialog(
          title: const Text('Atualização disponível'),
          content: Text(
            'Movimenta ${nova.versao}. Baixe o APK e confirme a instalação no Android.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogo, false),
              child: const Text('Agora não'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogo, true),
              child: const Text('Baixar APK'),
            ),
          ],
        ),
      );
      if (abrir == true &&
          mounted &&
          !await launchUrl(
            nova.download,
            mode: LaunchMode.externalApplication,
          ) &&
          mounted) {
        avisar(context, 'Não foi possível abrir o download.');
      }
    } on StateError catch (erro) {
      if (mounted) avisar(context, erro.message);
    } catch (_) {
      if (mounted)
        avisar(
          context,
          'Não foi possível verificar. Confira a conexão e tente novamente.',
        );
    } finally {
      if (mounted) setState(() => _consultando = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.system_update_outlined),
    title: Text(
      _consultando ? 'Verificando atualização…' : 'Verificar atualização',
    ),
    subtitle: const Text('Versão instalada: $versaoMovimenta'),
    onTap: _consultando ? null : _verificar,
    trailing: _consultando
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.chevron_right),
  );
}
