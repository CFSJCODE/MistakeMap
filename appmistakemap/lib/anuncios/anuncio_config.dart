// Banner AdMob: o que o servidor decidiu (my_ad_eligibility) e os IDs.
//
// O app não decide quem vê anúncio. A regra (adulto, plano grátis, sem
// escola, banner ligado) fica na função my_ad_eligibility do banco; aqui só
// se lê a resposta. Qualquer falha ou resposta estranha vale "não mostrar".

/// IDs de TESTE publicados pelo Google. Os reais entram no build com
/// `--dart-define=ADMOB_BANNER_ANDROID=ca-app-pub-.../...` (não são segredo,
/// mas ficam fora do código para não misturar teste e produção).
const admobBannerTesteAndroid = 'ca-app-pub-3940256099942544/6300978111';

const _bannerConfigurado = String.fromEnvironment('ADMOB_BANNER_ANDROID');

/// Bloco de anúncio usado no Android.
String get admobBannerAndroid =>
    _bannerConfigurado.isEmpty ? admobBannerTesteAndroid : _bannerConfigurado;

/// Resposta do servidor sobre anúncios para a conta atual.
class ElegibilidadeAnuncio {
  const ElegibilidadeAnuncio({
    required this.mostrarBanner,
    required this.classificacaoMaxima,
  });

  /// Nada de anúncio: o padrão sempre que algo dá errado.
  static const nenhum = ElegibilidadeAnuncio(
    mostrarBanner: false,
    classificacaoMaxima: 'G',
  );

  final bool mostrarBanner;

  /// Classificação máxima do conteúdo do anúncio no AdMob ('G' ou 'PG').
  final String classificacaoMaxima;

  factory ElegibilidadeAnuncio.daResposta(Object? resposta) {
    if (resposta is! Map) return nenhum;
    final mostrar = resposta['show_banner'] == true;
    final classificacao = resposta['max_ad_content_rating'];
    return ElegibilidadeAnuncio(
      mostrarBanner: mostrar,
      classificacaoMaxima: classificacao == 'PG' ? 'PG' : 'G',
    );
  }
}
