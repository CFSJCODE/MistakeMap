import 'package:appmistakemap/billing/billing_repository.dart';
import 'package:appmistakemap/billing/checkout_models.dart';
import 'package:appmistakemap/billing/checkout_page.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fonte_de_teste.dart';

/// Nenhuma destas telas chama o servidor: o orçamento é calculado no app.
class _SemServidor implements BillingRepository {
  @override
  Future<BillingData> run(String action, [BillingData data = const {}]) async =>
      const {};
}

Future<void> _abrir(
  WidgetTester tester, {
  required Size tela,
  double escala = 1,
  String? planoAtual,
  String? fonte,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = tela;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    FluentApp(
      theme: FluentThemeData(fontFamily: fonte),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(escala)),
        child: child!,
      ),
      home: SchoolCheckoutPage(
        schoolName: 'Colégio Nexo — Unidade Vale do Ferro',
        currentPlanId: planoAtual,
        gateway: ServerCheckoutGateway(
          repository: _SemServidor(),
          schoolId: 'sch-1',
        ),
        pollEvery: const Duration(hours: 1),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
}

/// Rola até o alvo e toca perto do canto de cima: com texto ampliado um
/// cartão pode ficar mais alto que a área visível, e o centro, fora dela.
Future<void> _tocar(WidgetTester tester, Finder alvo) async {
  await tester.ensureVisible(alvo);
  await tester.pump();
  await tester.tapAt(tester.getTopLeft(alvo) + const Offset(24, 24));
  // A troca de etapa anima: um quadro inicia, outro termina e um terceiro
  // tira a etapa anterior da árvore (e da semântica).
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump();
}

/// O texto está inteiro na tela: sem reticências e com área para ler.
void _esperaLegivel(WidgetTester tester, String texto) {
  final achado = find.text(texto);
  expect(achado, findsOneWidget, reason: '"$texto" deveria aparecer');
  final paragrafo = tester.renderObject<RenderParagraph>(achado);
  expect(paragrafo.didExceedMaxLines, isFalse, reason: '"$texto" foi cortado');
  expect(tester.getSize(achado).height, greaterThan(0));
}

CheckoutPlan _plano(String id) => checkoutPlans.firstWhere((p) => p.id == id);

bool _emLista() =>
    find.byKey(const Key('checkout-plan-list')).evaluate().isNotEmpty;

void main() {
  var temRoboto = false;
  setUpAll(() async => temRoboto = await carregarRoboto());

  /// Os testes que dependem do que cabe no cartão usam uma fonte real.
  bool semFonteReal() {
    if (temRoboto) return false;
    markTestSkipped('Roboto do SDK do Flutter não encontrada.');
    return true;
  }

  testWidgets('em 320 px com texto a 200%, os planos viram lista com todos os '
      'benefícios e dá para trocar de plano', (tester) async {
    await _abrir(
      tester,
      tela: const Size(320, 700),
      escala: 2,
      planoAtual: 'plus',
    );

    expect(find.byKey(const Key('checkout-plan-list')), findsOneWidget);
    expect(find.byType(PageView), findsNothing);
    for (final plano in checkoutPlans) {
      _esperaLegivel(tester, plano.name);
      _esperaLegivel(tester, plano.priceLabel);
      for (final beneficio in plano.features) {
        _esperaLegivel(tester, beneficio);
      }
    }
    // A nota do preço é a mesma nos dois planos pagos.
    expect(find.text(_plano('plus').priceNote), findsNWidgets(2));
    expect(find.text(_plano('free').priceNote), findsOneWidget);
    expect(find.byKey(const Key('checkout-current-plan')), findsOneWidget);
    expect(find.text('Continuar no Plus'), findsOneWidget);

    await _tocar(tester, find.byKey(const Key('checkout-plan-escola')));
    expect(find.text('Escolher Escola'), findsOneWidget);

    await _tocar(tester, find.byKey(const Key('checkout-choose')));
    expect(find.text('Confirmar assinatura'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a lista de planos é uma escolha única para o leitor de tela', (
    tester,
  ) async {
    final semantica = tester.ensureSemantics();
    await _abrir(
      tester,
      tela: const Size(390, 844),
      escala: 2,
      planoAtual: 'plus',
    );

    final plus = tester.getSemantics(
      find.byKey(const Key('checkout-plan-plus')),
    );
    expect(
      plus,
      isSemantics(
        hasCheckedState: true,
        isChecked: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    final dados = plus.getSemanticsData();
    expect(dados.label, contains('Plus'));
    expect(dados.label, contains('Seu plano atual'));
    expect(dados.label, contains(_plano('plus').priceLabel));
    expect(dados.label, contains(_plano('plus').features.last));
    // O marcador da lista é só visual.
    expect(dados.label, isNot(contains('•')));

    expect(
      tester.getSemantics(find.byKey(const Key('checkout-plan-free'))),
      isSemantics(
        hasCheckedState: true,
        isChecked: false,
        isInMutuallyExclusiveGroup: true,
      ),
    );
    semantica.dispose();
  });

  testWidgets('com texto no tamanho padrão o carrossel continua, do celular '
      'estreito ao computador', (tester) async {
    if (semFonteReal()) return;
    for (final tela in const [
      Size(320, 700),
      Size(390, 844),
      Size(1280, 800),
    ]) {
      await _abrir(tester, tela: tela, planoAtual: 'plus', fonte: 'Roboto');
      expect(find.byType(PageView), findsOneWidget, reason: '$tela');
      expect(_emLista(), isFalse, reason: '$tela');
      expect(tester.takeException(), isNull, reason: '$tela');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  // O que vale em qualquer largura e escala: ou o cartão do carrossel mostra
  // os três benefícios acima do preço, ou os planos estão em lista. Nunca um
  // benefício cortado.
  for (final largura in const [320.0, 360.0, 390.0, 440.0]) {
    for (final escala in const [1.0, 1.15, 1.3, 1.5, 2.0]) {
      testWidgets('nenhum benefício é cortado em ${largura.toInt()} px com '
          'texto a ${(escala * 100).round()}%', (tester) async {
        if (semFonteReal()) return;
        for (final plano in ['escola', 'plus']) {
          await _abrir(
            tester,
            tela: Size(largura, 844),
            escala: escala,
            planoAtual: plano,
            fonte: 'Roboto',
          );
          final escolhido = _plano(plano);
          if (_emLista()) {
            for (final beneficio in escolhido.features) {
              _esperaLegivel(tester, beneficio);
            }
          } else {
            final preco = tester.getRect(find.text(escolhido.priceLabel));
            for (final beneficio in escolhido.features) {
              expect(
                tester.getRect(find.text(beneficio)).bottom,
                lessThanOrEqualTo(preco.top),
                reason: '$plano: "$beneficio" passou por baixo do preço',
              );
            }
          }
          expect(tester.takeException(), isNull, reason: plano);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });
    }
  }

  testWidgets('com texto a 115% em 390 px o carrossel ainda comporta os três '
      'benefícios; em 320 px os planos já viram lista', (tester) async {
    if (semFonteReal()) return;
    await _abrir(
      tester,
      tela: const Size(390, 844),
      escala: 1.15,
      planoAtual: 'escola',
      fonte: 'Roboto',
    );
    expect(find.byType(PageView), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _abrir(
      tester,
      tela: const Size(320, 700),
      escala: 1.15,
      planoAtual: 'escola',
      fonte: 'Roboto',
    );
    expect(_emLista(), isTrue);
  });

  testWidgets(
    'alvos de toque da cobrança têm 48 e o campo de alunos tem nome',
    (tester) async {
      final semantica = tester.ensureSemantics();
      await _abrir(tester, tela: const Size(390, 844), planoAtual: 'escola');

      Size alvo(String nome) =>
          tester.getSize(find.bySemanticsLabel(nome).first);
      expect(alvo('Voltar').shortestSide, greaterThanOrEqualTo(48));

      await _tocar(tester, find.byKey(const Key('checkout-choose')));
      expect(alvo('Voltar').shortestSide, greaterThanOrEqualTo(48));
      expect(alvo('Menos 5 alunos').shortestSide, greaterThanOrEqualTo(48));
      expect(alvo('Mais 5 alunos').shortestSide, greaterThanOrEqualTo(48));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Menos 5 alunos').first),
        isSemantics(isButton: true, hasTapAction: true),
      );

      final campo = tester.getSemantics(
        find.byKey(const Key('checkout-students')),
      );
      expect(campo, isSemantics(isTextField: true));
      expect(campo.getSemanticsData().label, contains('Alunos ativos'));

      // O valor muda pelos botões como antes.
      await tester.tap(find.bySemanticsLabel('Mais 5 alunos').first);
      // O botão solta o estado de pressionado 100 ms depois do toque.
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        tester
            .widget<TextBox>(find.byKey(const Key('checkout-students')))
            .controller!
            .text,
        '35',
      );
      semantica.dispose();
    },
  );

  for (final escala in [1.0, 2.0]) {
    testWidgets('na confirmação em 320 px com texto a '
        '${(escala * 100).toInt()}%, o controle desce para baixo do rótulo', (
      tester,
    ) async {
      await _abrir(
        tester,
        tela: const Size(320, 700),
        escala: escala,
        planoAtual: 'escola',
      );
      await _tocar(tester, find.byKey(const Key('checkout-choose')));

      const rotulo = 'Alunos ativos (estimativa)';
      _esperaLegivel(tester, rotulo);
      expect(
        tester.getRect(find.byKey(const Key('checkout-students'))).top,
        greaterThanOrEqualTo(tester.getRect(find.text(rotulo)).bottom),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('na confirmação em 390 px, rótulo e controle ficam lado a lado', (
    tester,
  ) async {
    await _abrir(tester, tela: const Size(390, 844), planoAtual: 'escola');
    await _tocar(tester, find.byKey(const Key('checkout-choose')));

    final rotulo = tester.getRect(find.text('Alunos ativos (estimativa)'));
    final campo = tester.getRect(find.byKey(const Key('checkout-students')));
    expect(campo.left, greaterThan(rotulo.right));
    expect(campo.center.dy, closeTo(rotulo.center.dy, 12));
    expect(tester.takeException(), isNull);
  });
}
