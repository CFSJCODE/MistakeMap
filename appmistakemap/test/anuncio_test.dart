import 'package:appmistakemap/anuncios/anuncio_config.dart';
import 'package:appmistakemap/anuncios/banner_anuncio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('ElegibilidadeAnuncio', () {
    test('mostra só quando o servidor diz show_banner=true', () {
      final e = ElegibilidadeAnuncio.daResposta({
        'show_banner': true,
        'max_ad_content_rating': 'PG',
      });
      expect(e.mostrarBanner, isTrue);
      expect(e.classificacaoMaxima, 'PG');
    });

    test('resposta ausente, estranha ou falsa não mostra anúncio', () {
      for (final r in <Object?>[
        null,
        'sim',
        <String, Object?>{},
        {'show_banner': 'true'},
        {'show_banner': 1},
        {'show_banner': false},
      ]) {
        expect(ElegibilidadeAnuncio.daResposta(r).mostrarBanner, isFalse);
      }
    });

    test('classificação desconhecida cai para G (livre)', () {
      final e = ElegibilidadeAnuncio.daResposta({
        'show_banner': true,
        'max_ad_content_rating': 'MA',
      });
      expect(e.classificacaoMaxima, 'G');
    });

    test('sem configuração usa o bloco de teste do Google', () {
      expect(admobBannerAndroid, admobBannerTesteAndroid);
    });
  });

  // Cliente criado fora do relógio falso do teste de widget.
  late final SupabaseClient cliente;
  setUpAll(() {
    cliente = SupabaseClient(
      'https://anuncios-teste.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });

  testWidgets('fora do Android o banner não ocupa espaço', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: BannerAnuncio(client: cliente)),
      ),
    );
    expect(tester.getSize(find.byType(BannerAnuncio)), Size.zero);
  });

  test('conta da equipe usa o bloco de teste', () {
    final equipe = ElegibilidadeAnuncio.daResposta({
      'show_banner': true,
      'test_ad': true,
    });
    expect(equipe.blocoAndroid, admobBannerTesteAndroid);
    final aluno = ElegibilidadeAnuncio.daResposta({'show_banner': true});
    expect(aluno.anuncioTeste, isFalse);
    final textoNaoVale = ElegibilidadeAnuncio.daResposta({
      'show_banner': true,
      'test_ad': 'true',
    });
    expect(textoNaoVale.anuncioTeste, isFalse);
  });
}
