import 'package:flutter/painting.dart';

import '../theme/design_tokens.dart';

/// Visual do cartão de um plano na cobrança: gradiente, brilho a 135° e as
/// tintas do texto.
///
/// Regra: toda tinta mantém pelo menos 4,5:1 em qualquer ponto do cartão,
/// com o brilho por cima (conferido em `test/plan_card_look_test.dart`).
/// Sobre os acentos vivos o texto é escuro ([MistakeMapDesign.onAccent]),
/// como no resto do app: assim o brilho só aumenta o contraste.
final class PlanCardLook {
  const PlanCardLook({
    required this.fill,
    required this.gloss,
    required this.ink,
    required this.support,
    required this.note,
    this.bordered = false,
  });

  /// Preenchimento do cartão.
  final LinearGradient fill;

  /// Brilho a 135° pintado sobre o preenchimento, por baixo do texto.
  final LinearGradient gloss;

  /// Tinta do nome, do preço e da marca.
  final Color ink;

  /// Tinta dos benefícios.
  final Color support;

  /// Tinta da nota do preço.
  final Color note;

  /// Cartão neutro leva contorno para se destacar do fundo.
  final bool bordered;

  /// Opacidade da marca "MISTAKEMAP" no rodapé do cartão.
  static const brandOpacity = .9;

  static LinearGradient _gloss(Color light) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [light, light.withAlpha(0)],
    stops: const [0, .45],
  );

  /// Brilho cheio sobre os acentos vivos: com a tinta escura, ele só soma
  /// contraste, nas duas aparências.
  static final _glossAccent = _gloss(MistakeMapDesign.white.withAlpha(0x8C));

  static PlanCardLook of(String planId) => switch (planId) {
    'escola' => PlanCardLook(
      // Claro → aqua → azure: os acentos Aurora do token central.
      fill: LinearGradient(
        begin: const Alignment(-.6, -1),
        end: const Alignment(.6, 1),
        colors: [
          Color.lerp(MistakeMapDesign.white, MistakeMapDesign.aqua, .4)!,
          MistakeMapDesign.aqua,
          MistakeMapDesign.azure,
        ],
        stops: const [0, .38, 1],
      ),
      gloss: _glossAccent,
      ink: MistakeMapDesign.onAccent,
      // No escuro, deep é tinta clara: não serve sobre o acento. Slate, na
      // nota, ficava em 4,4:1 sobre o azure do canto; deep passa de 5,9:1.
      support: MistakeMapDesign.escuro
          ? MistakeMapDesign.onAccent
          : MistakeMapDesign.deep,
      note: MistakeMapDesign.escuro
          ? MistakeMapDesign.onAccent
          : MistakeMapDesign.deep,
    ),
    'plus' => PlanCardLook(
      // Claro → violet → um tom entre violet e azure, todos do token
      // central. Com texto branco o canto claro ficava abaixo de 2:1; com a
      // tinta escura dos acentos o cartão inteiro passa de 4,5:1.
      fill: LinearGradient(
        begin: const Alignment(-.6, -1),
        end: const Alignment(.6, 1),
        colors: [
          Color.lerp(MistakeMapDesign.white, MistakeMapDesign.violet, .25)!,
          MistakeMapDesign.violet,
          Color.lerp(MistakeMapDesign.violet, MistakeMapDesign.azure, .5)!,
        ],
        stops: const [0, .45, 1],
      ),
      gloss: _glossAccent,
      ink: MistakeMapDesign.onAccent,
      support: MistakeMapDesign.onAccent,
      note: MistakeMapDesign.onAccent,
    ),
    _ => PlanCardLook(
      fill: LinearGradient(
        begin: const Alignment(-.35, -1),
        end: const Alignment(.35, 1),
        colors: [
          MistakeMapDesign.raised,
          MistakeMapDesign.escuro
              ? MistakeMapDesign.well
              : const Color(0xFFE7ECEE),
        ],
        stops: const [0, .7],
      ),
      // No escuro o texto é claro: o brilho cheio o apagaria no canto.
      gloss: _gloss(MistakeMapDesign.brilho(0x8C)),
      ink: MistakeMapDesign.abyss,
      support: MistakeMapDesign.deep,
      note: MistakeMapDesign.slate,
      bordered: true,
    ),
  };
}
