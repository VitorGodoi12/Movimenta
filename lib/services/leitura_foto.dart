import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stokio/models/foto_cadastro.dart';
import 'package:stokio/utils/codigo_produto.dart';

class LeituraFoto {
  static final _camera = ImagePicker();

  static Future<FotoCadastro?> capturar(FinalidadeFoto finalidade) async {
    final produto = finalidade == FinalidadeFoto.produto;
    final arquivo = await _camera.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      maxWidth: produto ? 2048 : 3072,
      maxHeight: produto ? 2048 : 3072,
      imageQuality: 95,
    );
    if (arquivo == null) return null;
    final entrada = InputImage.fromFilePath(arquivo.path);
    final leitor = TextRecognizer(script: TextRecognitionScript.latin);
    final scanner = produto
        ? BarcodeScanner(
            formats: [
              BarcodeFormat.ean13,
              BarcodeFormat.ean8,
              BarcodeFormat.upca,
              BarcodeFormat.upce,
              BarcodeFormat.itf,
              BarcodeFormat.code128,
              BarcodeFormat.code39,
              BarcodeFormat.qrCode,
              BarcodeFormat.dataMatrix,
            ],
          )
        : null;
    try {
      final codigos = <String, String>{};
      if (scanner != null) {
        try {
          for (final leitura in await scanner.processImage(entrada)) {
            final codigo = codigoDeProduto(leitura.rawValue);
            if (codigo != null) {
              codigos.putIfAbsent(chaveCodigoProduto(codigo), () => codigo);
            }
          }
        } on Exception {
          // A leitura do texto ainda pode identificar o produto.
        }
      }

      var texto = '';
      try {
        texto = (await leitor.processImage(entrada)).text;
      } on Exception {
        if (codigos.isEmpty) rethrow;
      }
      return FotoCadastro(
        imagem: await arquivo.readAsBytes(),
        texto: texto,
        codigos: codigos.values.toList(),
      );
    } finally {
      await leitor.close();
      await scanner?.close();
    }
  }
}
