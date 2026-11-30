import 'package:appmistakemap/main.dart';
import 'package:appmistakemap/theme/control_styles.dart';
import 'package:appmistakemap/theme/design_tokens.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _abrir(
  WidgetTester tester,
  Widget tela, {
  Size tamanho = const Size(390, 844),
  double escala = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = tamanho;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    LiquidGlassWidgets.wrap(
      theme: temaVidro,
      brightnessResolver: (context) => FluentTheme.maybeOf(context)?.brightness,
      child: FluentApp(
        theme: temaFluent,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: tela,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

SemanticsData _semantica(WidgetTester tester, Key chave) =>
    tester.getSemantics(find.byKey(chave)).getSemanticsData();

/// Com o foco na senha, a tela agenda para 350 ms depois a rolagem até o
/// botão Entrar. Deixa esse tempo passar antes de o teste terminar.
Future<void> _esperarRolagem(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

const _email = Key('login-email');
const _senha = Key('login-senha');
const _olho = Key('login-mostrar-senha');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('E-mail e Senha têm rótulo visível e nome de campo, com ou sem '
      'texto digitado', (tester) async {
    final semantica = tester.ensureSemantics();
    await _abrir(tester, const TelaCadastro(google: false));

    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Senha'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(_email)),
      isSemantics(isTextField: true),
    );
    expect(_semantica(tester, _email).label, contains('E-mail'));
    expect(
      tester.getSemantics(find.byKey(_senha)),
      isSemantics(isTextField: true, isObscured: true),
    );
    expect(_semantica(tester, _senha).label, 'Senha');

    await tester.enterText(find.byKey(_email), 'aluna@escola.dev');
    await tester.enterText(find.byKey(_senha), 'senha-de-teste');
    await tester.pump();

    // O texto de exemplo some ao digitar; o rótulo e o nome continuam.
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Senha'), findsOneWidget);
    expect(_semantica(tester, _email).label, 'E-mail');
    expect(_semantica(tester, _email).value, 'aluna@escola.dev');
    expect(_semantica(tester, _senha).label, 'Senha');
    await _esperarRolagem(tester);
    semantica.dispose();
  });

  testWidgets('mostrar e ocultar a senha é um botão com nome próprio, fora do '
      'nome do campo', (tester) async {
    final semantica = tester.ensureSemantics();
    await _abrir(tester, const TelaCadastro(google: false));

    expect(
      tester.getSemantics(find.byKey(_olho)),
      isSemantics(isButton: true, hasTapAction: true),
    );
    expect(_semantica(tester, _olho).label, 'Mostrar senha');
    expect(_semantica(tester, _senha).label, isNot(contains('Mostrar')));
    expect(tester.widget<TextBox>(find.byKey(_senha)).obscureText, isTrue);
    // Largura do alvo de toque do app; altura do próprio campo.
    final olho = tester.getSize(find.byKey(_olho));
    expect(olho.width, Espaco.alvoToque);
    expect(olho.height, tester.getSize(find.byKey(_senha)).height);

    await tester.tap(find.byKey(_olho));
    await tester.pump(const Duration(milliseconds: 200));

    expect(tester.widget<TextBox>(find.byKey(_senha)).obscureText, isFalse);
    expect(_semantica(tester, _olho).label, 'Ocultar senha');
    expect(_semantica(tester, _senha).label, 'Senha');
    semantica.dispose();
  });

  testWidgets('pelo teclado: Tab vai do e-mail à senha e ao botão de mostrar; '
      'Enter mostra a senha', (tester) async {
    await _abrir(tester, const TelaCadastro(google: false));

    await tester.tap(find.byKey(_email));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    // O foco chegou ao campo de senha: o que for digitado vai para ele.
    tester.testTextInput.enterText('abc');
    await tester.pump();
    expect(tester.widget<TextBox>(find.byKey(_senha)).controller!.text, 'abc');

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<TextBox>(find.byKey(_senha)).obscureText, isFalse);
    await _esperarRolagem(tester);
  });

  testWidgets('links da entrada e do cadastro têm 48 de altura para o toque', (
    tester,
  ) async {
    await _abrir(tester, const TelaCadastro(google: false));

    double altura(Finder alvo) => tester.getSize(alvo).height;
    final criar = find.widgetWithText(
      MistakeMapHyperlinkButton,
      'Não tenho conta — Criar',
    );
    expect(altura(criar), greaterThanOrEqualTo(48));
    expect(
      altura(find.byKey(const Key('login-esqueci-senha'))),
      greaterThanOrEqualTo(48),
    );

    await tester.tap(criar);
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      altura(
        find.widgetWithText(
          MistakeMapHyperlinkButton,
          'Já tenho conta — Entrar',
        ),
      ),
      greaterThanOrEqualTo(48),
    );
    // No cadastro os rótulos são os mesmos.
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Senha'), findsOneWidget);
  });

  testWidgets('em 320 px com texto a 200% a entrada não estoura e a marca '
      'fica numa linha só', (tester) async {
    await _abrir(
      tester,
      const TelaCadastro(google: false),
      tamanho: const Size(320, 700),
      escala: 2,
    );

    final marca = tester.renderObject<RenderParagraph>(find.text('MistakeMap'));
    expect(marca.didExceedMaxLines, isFalse);
    expect(find.text('E-mail'), findsOneWidget);
    expect(find.text('Senha'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nova senha: os dois campos têm rótulo visível e nome', (
    tester,
  ) async {
    final semantica = tester.ensureSemantics();
    await _abrir(tester, TelaNovaSenha(onConcluido: () {}));

    expect(find.text('Nova senha'), findsOneWidget);
    expect(find.text('Confirme a nova senha'), findsOneWidget);
    expect(_semantica(tester, const Key('nova-senha')).label, 'Nova senha');
    expect(
      _semantica(tester, const Key('nova-senha-confirmacao')).label,
      'Confirme a nova senha',
    );
    expect(
      tester
          .getSize(
            find.widgetWithText(
              MistakeMapHyperlinkButton,
              'Cancelar e voltar ao login',
            ),
          )
          .height,
      greaterThanOrEqualTo(48),
    );
    semantica.dispose();
  });
}
