import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stokio/models/foto_cadastro.dart';
import 'package:stokio/services/leitura_foto.dart';

Future<T?> conferirFoto<T>(
  BuildContext context, {
  required String tipo,
  required List<T> Function(FotoCadastro) interpretar,
  required String Function(T) rotulo,
}) async {
  while (context.mounted) {
    FotoCadastro? foto;
    var mensagem = '';
    try {
      foto = await LeituraFoto.capturar();
      if (foto == null) return null;
      if (foto.texto.trim().isEmpty)
        mensagem = 'A foto não apresentou texto legível.';
    } on PlatformException catch (erro) {
      mensagem =
          erro.code.contains('access') || erro.code.contains('permission')
          ? 'A câmera está sem permissão. Autorize o Movimenta nas configurações.'
          : 'Não foi possível abrir ou analisar a foto.';
    } on Exception {
      mensagem = 'Não foi possível analisar a foto.';
    }
    if (!context.mounted) return null;
    final imagem = foto;
    final candidatos = imagem == null ? <T>[] : interpretar(imagem);
    if (mensagem.isEmpty && candidatos.isEmpty) {
      mensagem = 'Encontrei texto, mas nenhum valor de $tipo.';
    }
    final (escolha, repetir) =
        await showDialog<(T?, bool)>(
          context: context,
          builder: (dialogo) => SimpleDialog(
            title: Text('Conferir $tipo'),
            children: [
              if (imagem != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Image.memory(
                    imagem.imagem,
                    height: 148,
                    cacheWidth: 720,
                    fit: BoxFit.contain,
                  ),
                ),
              if (mensagem.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(mensagem),
                ),
              for (final candidato in candidatos)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialogo, (candidato, false)),
                  child: Text(rotulo(candidato)),
                ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogo, (null as T?, true)),
                child: const Text('Tirar outra foto'),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogo),
                child: const Text('Digitar'),
              ),
            ],
          ),
        ) ??
        (null, false);
    if (!repetir) return escolha;
  }
  return null;
}
