import 'dart:convert';

import 'package:http/http.dart' as http;

const versaoMovimenta = '2.2.0';

typedef AtualizacaoDisponivel = ({String versao, Uri download});

class AtualizacaoService {
  static final _fonte = Uri.https(
    'api.github.com',
    '/repos/VitorGodoi12/Movimenta/releases/latest',
  );

  static Future<AtualizacaoDisponivel?> verificar() async {
    final resposta = await http
        .get(
          _fonte,
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': 'Movimenta/$versaoMovimenta',
          },
        )
        .timeout(const Duration(seconds: 8));
    if (resposta.statusCode != 200) throw StateError('Consulta indisponível.');
    return interpretar(jsonDecode(resposta.body) as Map<String, dynamic>);
  }

  static AtualizacaoDisponivel? interpretar(
    Map<String, dynamic> release, {
    String atual = versaoMovimenta,
  }) {
    if (release['draft'] == true || release['prerelease'] == true) return null;
    final tag = release['tag_name'];
    if (tag is! String) throw const FormatException('Versão inválida.');
    final formato = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)$');
    final anterior = formato.firstMatch(atual);
    final nova = formato.firstMatch(tag);
    if (anterior == null || nova == null)
      throw const FormatException('Versão inválida.');
    for (var i = 1; i <= 3; i++) {
      final diferenca = int.parse(nova[i]!).compareTo(int.parse(anterior[i]!));
      if (diferenca < 0 || (i == 3 && diferenca == 0)) return null;
      if (diferenca > 0) break;
    }
    final versao = '${nova[1]}.${nova[2]}.${nova[3]}';
    final nome = 'Movimenta-$versao-Android.apk';
    final esperado = Uri.https(
      'github.com',
      '/VitorGodoi12/Movimenta/releases/download/$tag/$nome',
    );
    for (final item in (release['assets'] as List? ?? [])) {
      if (item is Map &&
          item['state'] == 'uploaded' &&
          item['name'] == nome &&
          item['browser_download_url'] == esperado.toString()) {
        return (versao: versao, download: esperado);
      }
    }
    throw StateError('A versão nova ainda não tem um APK disponível.');
  }
}
