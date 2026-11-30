import 'package:appmistakemap/billing/billing_repository.dart';
import 'package:appmistakemap/billing/checkout_page.dart';
import 'package:appmistakemap/reports/school_reports_page.dart';
import 'package:appmistakemap/theme/design_tokens.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

// Cores que não mudam com a aparência: a ilustração do cartão e as marcas
// dos gráficos. Trocar uma delas por uma tinta do tema ou por um acento vivo
// parece inofensivo no claro e quebra no escuro (ou o contrário).

double _contraste(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return la > lb ? (la + .05) / (lb + .05) : (lb + .05) / (la + .05);
}

class _Cobranca implements BillingRepository {
  @override
  Future<BillingData> run(String action, [BillingData data = const {}]) async =>
      {};
}

void main() {
  tearDown(() => MistakeMapDesign.paleta = PaletaMistakeMap.claro);

  test('face do cartão: texto branco legível em todo o degradê', () {
    for (final cor in MistakeMapDesign.cardFace.colors) {
      expect(
        _contraste(cor, MistakeMapDesign.white),
        greaterThanOrEqualTo(4.5),
        reason: '$cor',
      );
    }
  });

  for (final (nome, paleta) in [
    ('claro', PaletaMistakeMap.claro),
    ('escuro', PaletaMistakeMap.escuro),
  ]) {
    testWidgets('cartão desenhado na cobrança continua grafite no $nome', (
      tester,
    ) async {
      MistakeMapDesign.paleta = paleta;
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        FluentApp(
          home: SchoolCheckoutPage(
            schoolName: 'Colégio Nexo',
            gateway: ServerCheckoutGateway(
              repository: _Cobranca(),
              schoolId: 'sch-1',
            ),
            pollEvery: const Duration(seconds: 1),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      for (final chave in const ['checkout-choose', 'checkout-card']) {
        await tester.ensureVisible(find.byKey(Key(chave)));
        await tester.tap(find.byKey(Key(chave)));
        await tester.pump(const Duration(milliseconds: 600));
      }

      // A face do cartão é a caixa na proporção de um cartão (ISO ID-1).
      final cartao = find.byWidgetPredicate(
        (w) => w is AspectRatio && (w.aspectRatio - 1.586).abs() < .001,
      );
      expect(cartao, findsOneWidget);
      final face = tester.widget<Container>(
        find.descendant(of: cartao, matching: find.byType(Container)).first,
      );
      final degrade = (face.decoration! as BoxDecoration).gradient!;
      expect(degrade, MistakeMapDesign.cardFace);
      for (final cor in degrade.colors) {
        expect(
          _contraste(cor, MistakeMapDesign.white),
          greaterThanOrEqualTo(4.5),
          reason: 'texto branco sobre $cor no $nome',
        );
      }
    });

    test('marcas de gráfico se destacam da superfície no $nome', () {
      // Barra de uma série, cartão e fatura paga: pelo menos 3:1 com a
      // superfície do cartão, nas duas aparências.
      for (final cor in [
        ReportColors.bar,
        ReportColors.series[1],
        ReportColors.paid,
      ]) {
        expect(
          _contraste(cor, paleta.raised),
          greaterThanOrEqualTo(3),
          reason: '$cor sobre ${paleta.raised}',
        );
      }
      // Limite conhecido da paleta publicada: o verde do Pix (2,8:1) e o
      // âmbar de "em aberto" (1,8:1) ficam abaixo de 3:1 no claro. Aqui só
      // não podem piorar; os dois têm o rótulo ao lado no relatório.
      expect(
        _contraste(ReportColors.series[2], paleta.raised),
        greaterThanOrEqualTo(2.8),
      );
      expect(
        _contraste(ReportColors.open, paleta.raised),
        greaterThanOrEqualTo(1.8),
      );
    });
  }

  test('pago e em aberto se distinguem pelo brilho, não só pelo matiz', () {
    expect(
      _contraste(ReportColors.paid, ReportColors.open),
      greaterThanOrEqualTo(1.8),
    );
  });
}
