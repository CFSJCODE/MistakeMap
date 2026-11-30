import 'dart:io';

import 'package:flutter/services.dart';

/// Carrega a Roboto do SDK do Flutter (a fonte do Android) com o nome
/// `Roboto` e diz se achou.
///
/// A fonte padrão dos testes desenha cada letra como um quadrado, bem mais
/// larga que uma fonte real. Para conferir o que cabe num componente de
/// tamanho fixo, como o cartão de plano da cobrança, é preciso uma fonte de
/// verdade. O `flutter test` define `FLUTTER_ROOT`, então o caminho vale em
/// qualquer máquina e na CI.
Future<bool> carregarRoboto() async {
  final raiz = Platform.environment['FLUTTER_ROOT'];
  if (raiz == null) return false;
  final carregador = FontLoader('Roboto');
  var achou = false;
  for (final peso in const ['regular', 'medium', 'bold']) {
    final arquivo = File(
      '$raiz/bin/cache/artifacts/material_fonts/roboto-$peso.ttf',
    );
    if (!arquivo.existsSync()) continue;
    carregador.addFont(
      Future.value(ByteData.sublistView(arquivo.readAsBytesSync())),
    );
    achou = true;
  }
  if (achou) await carregador.load();
  return achou;
}
