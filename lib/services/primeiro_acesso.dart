import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class PrimeiroAcesso {
  static const _canal = MethodChannel('movimenta/instalacao');
  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> precisaMostrar() async {
    if (!_android) return false;
    try {
      return await _canal.invokeMethod<bool>('primeiraEntrada') ?? false;
    } on Exception {
      return false;
    }
  }

  static Future<void> concluir() async {
    if (!_android) return;
    try {
      await _canal.invokeMethod<void>('concluir');
    } on Exception catch (erro) {
      debugPrint('Não foi possível registrar a primeira entrada: $erro');
    }
  }
}
