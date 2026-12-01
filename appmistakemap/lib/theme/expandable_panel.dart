import 'package:fluent_ui/fluent_ui.dart';

import 'control_styles.dart';
import 'design_tokens.dart';
import 'glass_surface.dart';
import 'motion.dart';

/// Painel de acordeão: toque no cabeçalho revela [body], com a seta girando
/// 180°. Linha simples para dentro de [GrupoLista] (ex.: FAQ) ou [card] para
/// um item solto com pré-visualização (ex.: lista de exercícios, cadernos).
class ExpandablePanel extends StatefulWidget {
  const ExpandablePanel({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.leading,
    this.initiallyExpanded = false,
    this.onExpansionChanged,
    this.card = false,
    this.semanticsLabel,
  });

  final Widget title;
  final Widget body;
  final Widget? subtitle;
  final Widget? leading;
  final bool initiallyExpanded;
  final ValueChanged<bool>? onExpansionChanged;

  /// Verdadeiro para o cartão com [GlassSurface] própria; falso para a linha
  /// simples, pensada para já estar dentro de um [GrupoLista].
  final bool card;

  /// Some com [title]/[subtitle] quando eles não bastam para o leitor de
  /// tela anunciar a ação (ex.: título vindo de um widget rico).
  final String? semanticsLabel;

  @override
  State<ExpandablePanel> createState() => _ExpandablePanelState();
}

class _ExpandablePanelState extends State<ExpandablePanel> {
  late bool _expanded = widget.initiallyExpanded;

  void _toggle() {
    setState(() => _expanded = !_expanded);
    widget.onExpansionChanged?.call(_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final header = Semantics(
      button: true,
      expanded: _expanded,
      label: widget.semanticsLabel,
      excludeSemantics: widget.semanticsLabel != null,
      child: MistakeMapButton(
        onPressed: _toggle,
        style: MistakeMapControls.button(
          radius: widget.card ? Raio.lg : Raio.md,
          padding: const EdgeInsets.symmetric(
            horizontal: Espaco.md,
            vertical: Espaco.xs,
          ),
          background: const Color(0x00FFFFFF),
          foreground: MistakeMapDesign.abyss,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Espaco.alvoToque),
          child: Row(
            children: [
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: Espaco.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DefaultTextStyle.merge(
                      style: Tipo.tituloComponente,
                      child: widget.title,
                    ),
                    if (widget.subtitle != null) ...[
                      const SizedBox(height: 2),
                      DefaultTextStyle.merge(
                        style: Tipo.secundario,
                        child: widget.subtitle!,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: Espaco.xs),
              AnimatedRotation(
                turns: _expanded ? .5 : 0,
                duration: reduced ? Duration.zero : MistakeMapMotion.controls,
                curve: MistakeMapMotion.curve,
                child: Icon(
                  WindowsIcons.chevron_down,
                  size: 14,
                  color: MistakeMapDesign.steel,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final body = !_expanded
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: const EdgeInsets.fromLTRB(
              Espaco.md,
              0,
              Espaco.md,
              Espaco.sm,
            ),
            child: DefaultTextStyle.merge(
              style: Tipo.corpo,
              child: widget.body,
            ),
          );
    // Com movimento reduzido, não envolve em AnimatedSize: a troca de altura
    // é instantânea, e o SDK não aceita Duration.zero aqui (mutaria o próprio
    // RenderObject durante o layout).
    final content = reduced
        ? body
        : AnimatedSize(
            duration: MistakeMapMotion.section,
            curve: MistakeMapMotion.curve,
            alignment: Alignment.topCenter,
            child: body,
          );
    final panel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [header, content],
    );
    if (!widget.card) return panel;
    return GlassSurface(radius: Raio.lg, child: panel);
  }
}
