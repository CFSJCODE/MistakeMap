// Banner AdMob: o que o servidor decidiu (my_ad_eligibility_v2) e os IDs.
//
// O app não decide quem vê anúncio. A regra (adulto, plano grátis, sem
// escola, banner ligado) fica na função my_ad_eligibility_v2 do banco; aqui só
// se lê a resposta. Qualquer falha ou resposta estranha vale "não mostrar".

import 'package:flutter/foundation.dart' show kReleaseMode;

/// Bloco de TESTE publicado pelo Google: usado em debug e nos testes, para
/// ninguém da equipe clicar em anúncio real (proibido pelas políticas).
const admobBannerTesteAndroid = 'ca-app-pub-3940256099942544/6300978111';

/// Bloco real "Inicio-banner" da conta AdMob do MistakeMap. IDs de anúncio
/// não são segredo: vão dentro do APK.
const admobBannerRealAndroid = 'ca-app-pub-7345797857421736/6070750484';

const _bannerConfigurado = String.fromEnvironment('ADMOB_BANNER_ANDROID');

/// Bloco de anúncio usado no Android: o real só no build de release, salvo
/// `--dart-define=ADMOB_BANNER_ANDROID=...`.
String get admobBannerAndroid {
  if (_bannerConfigurado.isNotEmpty) return _bannerConfigurado;
  return kReleaseMode ? admobBannerRealAndroid : admobBannerTesteAndroid;
}

/// Resposta do servidor sobre anúncios para a conta atual.
class ElegibilidadeAnuncio {
  const ElegibilidadeAnuncio({
    required this.mostrarBanner,
    required this.classificacaoMaxima,
    this.anuncioTeste = false,
  });

  /// Nada de anúncio: o padrão sempre que algo dá errado.
  static const nenhum = ElegibilidadeAnuncio(
    mostrarBanner: false,
    classificacaoMaxima: 'G',
  );

  final bool mostrarBanner;

  /// Classificação máxima do conteúdo do anúncio no AdMob ('G' ou 'PG').
  final String classificacaoMaxima;

  /// Conta da equipe (admin/developer): o servidor manda usar o bloco de
  /// TESTE do Google, para ver o banner sem clicar em anúncio real.
  final bool anuncioTeste;

  /// Bloco a usar nesta conta.
  String get blocoAndroid =>
      anuncioTeste ? admobBannerTesteAndroid : admobBannerAndroid;

  factory ElegibilidadeAnuncio.daResposta(Object? resposta) {
    if (resposta is! Map) return nenhum;
    final mostrar = resposta['show_banner'] == true;
    final classificacao = resposta['max_ad_content_rating'];
    return ElegibilidadeAnuncio(
      mostrarBanner: mostrar,
      classificacaoMaxima: classificacao == 'PG' ? 'PG' : 'G',
      anuncioTeste: resposta['test_ad'] == true,
    );
  }
}
