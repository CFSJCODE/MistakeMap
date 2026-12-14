import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/design_tokens.dart';
import 'anuncio_config.dart';

/// Banner AdMob (320×50) no fim do Início, só no Android.
///
/// Ordem: pergunta ao servidor se esta conta pode ver anúncio; se puder,
/// passa pelo consentimento do Google (UMP); só então inicia o SDK e pede o
/// banner. Qualquer falha some com o banner em silêncio: anúncio nunca
/// atrapalha o estudo.
///
/// Quando [geracao] muda (o Início recarregou), a pergunta ao servidor é
/// refeita: quem entrou numa escola, virou Pro ou teve o anúncio desligado
/// perde o banner na hora.
class BannerAnuncio extends StatefulWidget {
  const BannerAnuncio({super.key, required this.client, this.geracao = 0});

  final SupabaseClient client;
  final int geracao;

  @override
  State<BannerAnuncio> createState() => _BannerAnuncioState();
}

class _BannerAnuncioState extends State<BannerAnuncio> {
  static Future<InitializationStatus>? _sdkIniciado;

  BannerAd? _banner;
  bool _carregado = false;
  bool _opcoesPrivacidade = false;
  bool _consultando = false;

  bool get _android => !kIsWeb && Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    if (_android) unawaited(_preparar());
  }

  @override
  void didUpdateWidget(BannerAnuncio antigo) {
    super.didUpdateWidget(antigo);
    if (_android && antigo.geracao != widget.geracao) unawaited(_preparar());
  }

  Future<void> _preparar() async {
    if (_consultando) return;
    _consultando = true;
    try {
      final resposta = await widget.client
          .rpc('my_ad_eligibility_v2')
          .timeout(const Duration(seconds: 8));
      final elegivel = ElegibilidadeAnuncio.daResposta(resposta);
      if (!mounted) return;
      if (!elegivel.mostrarBanner) {
        _remover();
        return;
      }
      if (_banner != null) return;
      if (!await _consentimento() || !mounted) return;
      await MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(
          maxAdContentRating: elegivel.classificacaoMaxima == 'PG'
              ? MaxAdContentRating.pg
              : MaxAdContentRating.g,
        ),
      );
      await (_sdkIniciado ??= MobileAds.instance.initialize());
      if (!mounted) return;
      final banner = BannerAd(
        size: AdSize.banner,
        adUnitId: elegivel.blocoAndroid,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            if (mounted) setState(() => _carregado = true);
          },
          onAdFailedToLoad: (ad, _) {
            ad.dispose();
            if (mounted && identical(ad, _banner)) {
              setState(() {
                _banner = null;
                _carregado = false;
              });
            }
          },
        ),
      );
      setState(() => _banner = banner);
      await banner.load();
    } catch (_) {
      // Sem rede, sem permissão ou SDK indisponível: segue sem anúncio. Uma
      // falha na consulta não tira um banner já liberado; a próxima consulta
      // decide.
    } finally {
      _consultando = false;
    }
  }

  void _remover() {
    final banner = _banner;
    if (banner == null) return;
    setState(() {
      _banner = null;
      _carregado = false;
    });
    banner.dispose();
  }

  /// Consentimento pela plataforma de mensagens do Google (UMP). Onde a lei
  /// não pede formulário, o Google libera direto. Se a pessoa precisa poder
  /// mudar a escolha depois, o banner ganha o link "Privacidade dos anúncios".
  Future<bool> _consentimento() async {
    final atualizado = Completer<bool>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => atualizado.complete(true),
      (_) => atualizado.complete(false),
    );
    await atualizado.future;
    final formulario = Completer<void>();
    await ConsentForm.loadAndShowConsentFormIfRequired(
      (_) => formulario.complete(),
    );
    await formulario.future;
    final status = await ConsentInformation.instance
        .getPrivacyOptionsRequirementStatus();
    if (mounted) {
      setState(
        () => _opcoesPrivacidade =
            status == PrivacyOptionsRequirementStatus.required,
      );
    }
    return ConsentInformation.instance.canRequestAds();
  }

  Future<void> _abrirPrivacidade() async {
    final fechado = Completer<void>();
    await ConsentForm.showPrivacyOptionsForm((_) => fechado.complete());
    await fechado.future;
    // A escolha pode ter mudado: some com o banner e pergunta de novo.
    if (!mounted) return;
    _remover();
    if (await ConsentInformation.instance.canRequestAds()) {
      unawaited(_preparar());
    }
  }

  @override
  void dispose() {
    _banner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _banner;
    final mostrarBanner = banner != null && _carregado;
    if (!mostrarBanner && !_opcoesPrivacidade) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Espaco.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (mostrarBanner) ...[
            Text('Anúncio', style: Tipo.legenda),
            const SizedBox(height: Espaco.xs),
            SizedBox(
              width: banner.size.width.toDouble(),
              height: banner.size.height.toDouble(),
              child: AdWidget(ad: banner),
            ),
          ],
          if (_opcoesPrivacidade)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _abrirPrivacidade,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Espaco.sm),
                child: Text(
                  'Privacidade dos anúncios',
                  style: Tipo.legenda.copyWith(
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
