import 'package:appmistakemap/billing/checkout_models.dart';
import 'package:appmistakemap/billing/plan_card_look.dart';
import 'package:appmistakemap/theme/design_tokens.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

double _contraste(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return la > lb ? (la + .05) / (lb + .05) : (lb + .05) / (la + .05);
}

/// Cor de um gradiente linear num ponto do cartão, como o motor a pinta:
/// projeção do ponto no eixo início → fim e interpolação entre as paradas.
Color _corEm(LinearGradient gradiente, Size tamanho, Offset ponto) {
  final inicio = gradiente.begin.resolve(TextDirection.ltr).alongSize(tamanho);
  final fim = gradiente.end.resolve(TextDirection.ltr).alongSize(tamanho);
  final eixo = fim - inicio;
  final t =
      (((ponto - inicio).dx * eixo.dx + (ponto - inicio).dy * eixo.dy) /
              eixo.distanceSquared)
          .clamp(0.0, 1.0);
  final cores = gradiente.colors;
  final paradas =
      gradiente.stops ??
      [for (var i = 0; i < cores.length; i++) i / (cores.length - 1)];
  if (t <= paradas.first) return cores.first;
  for (var i = 1; i < paradas.length; i++) {
    if (t <= paradas[i]) {
      final trecho = (t - paradas[i - 1]) / (paradas[i] - paradas[i - 1]);
      return Color.lerp(cores[i - 1], cores[i], trecho)!;
    }
  }
  return cores.last;
}

/// O que fica por trás do texto: o preenchimento com o brilho por cima.
Color _fundoEm(PlanCardLook visual, Size tamanho, Offset ponto) =>
    Color.alphaBlend(
      _corEm(visual.gloss, tamanho, ponto),
      _corEm(visual.fill, tamanho, ponto),
    );

void main() {
  tearDown(() => MistakeMapDesign.paleta = PaletaMistakeMap.claro);

  // Cartão do carrossel, cartão compacto da confirmação e um intermediário:
  // o brilho e o preenchimento têm direções diferentes, então a combinação
  // muda com a proporção.
  const tamanhos = [Size(224, 312), Size(350, 118), Size(280, 180)];

  for (final (nome, paleta) in [
    ('claro', PaletaMistakeMap.claro),
    ('escuro', PaletaMistakeMap.escuro),
  ]) {
    for (final plano in checkoutPlans) {
      test('cartão ${plano.name} ($nome): todo texto tem pelo menos 4,5:1 em '
          'qualquer ponto', () {
        MistakeMapDesign.paleta = paleta;
        final visual = PlanCardLook.of(plano.id);
        for (final tamanho in tamanhos) {
          var pior = double.infinity;
          for (var x = 0.0; x <= tamanho.width; x += 4) {
            for (var y = 0.0; y <= tamanho.height; y += 4) {
              final fundo = _fundoEm(visual, tamanho, Offset(x, y));
              for (final tinta in [
                visual.ink,
                visual.support,
                visual.note,
                // A marca do rodapé é a tinta com um pouco de transparência.
                Color.alphaBlend(
                  visual.ink.withValues(alpha: PlanCardLook.brandOpacity),
                  fundo,
                ),
              ]) {
                final c = _contraste(tinta, fundo);
                if (c < pior) pior = c;
              }
            }
          }
          expect(
            pior,
            greaterThanOrEqualTo(4.5),
            reason:
                '${plano.name}, $nome, cartão de '
                '${tamanho.width.toInt()}×${tamanho.height.toInt()}',
          );
        }
      });
    }
  }

  test('Plus usa o violeta do sistema com a tinta escura dos acentos', () {
    final visual = PlanCardLook.of('plus');
    expect(visual.fill.colors, contains(MistakeMapDesign.violet));
    expect(visual.ink, MistakeMapDesign.onAccent);
  });

  test('só o cartão neutro leva contorno', () {
    expect(PlanCardLook.of('free').bordered, isTrue);
    expect(PlanCardLook.of('escola').bordered, isFalse);
    expect(PlanCardLook.of('plus').bordered, isFalse);
  });
}
