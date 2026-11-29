import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:stokio/models/foto_cadastro.dart';

class LeituraFoto {
  static final _camera = ImagePicker();

  static Future<FotoCadastro?> capturarPreco() async {
    final arquivo = await _camera.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      maxWidth: 3072,
      maxHeight: 3072,
      imageQuality: 100,
    );
    if (arquivo == null) return null;
    final leitor = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final resultado = await leitor.processImage(
        InputImage.fromFilePath(arquivo.path),
      );
      return FotoCadastro(
        imagem: await arquivo.readAsBytes(),
        texto: resultado.text,
      );
    } finally {
      await leitor.close();
    }
  }
}
