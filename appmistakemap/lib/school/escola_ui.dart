import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../theme/control_styles.dart';
import '../theme/design_tokens.dart';

// Peças de tela do cadastro por perfil e dos painéis da escola. Seguem o
// mesmo desenho do Espaço de estudos (platform_hub.dart): cartão branco com
// borda fina, botão de 48 px e InfoBar para erro.

class CartaoEscola extends StatelessWidget {
  const CartaoEscola({
    super.key,
    required this.titulo,
    required this.children,
    this.subtitulo,
  });

  final String titulo;
  final String? subtitulo;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: MistakeMapDesign.surface,
      border: Border.all(color: MistakeMapDesign.border),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          titulo,
          style: Tipo.tituloSecao.copyWith(color: MistakeMapDesign.primary),
        ),
        if (subtitulo != null) ...[
          const SizedBox(height: 6),
          Text(subtitulo!, style: TextStyle(color: MistakeMapDesign.steel)),
        ],
        const SizedBox(height: 16),
        ...children,
      ],
    ),
  );
}

class BotaoEscola extends StatelessWidget {
  const BotaoEscola(
    this.texto, {
    super.key,
    required this.onPressed,
    this.principal = false,
  });

  final String texto;
  final VoidCallback? onPressed;
  final bool principal;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: MistakeMapButton(
      style: MistakeMapControls.button(
        background: principal ? MistakeMapDesign.aqua : null,
        foreground: principal ? MistakeMapDesign.abyss : null,
      ),
      onPressed: onPressed,
      child: Text(texto),
    ),
  );
}

class CampoEscola extends StatelessWidget {
  const CampoEscola({
    super.key,
    required this.rotulo,
    required this.controle,
    this.dica,
    this.teclado,
    this.formatos,
    this.maiusculas = false,
  });

  final String rotulo;
  final TextEditingController controle;
  final String? dica;
  final TextInputType? teclado;
  final List<TextInputFormatter>? formatos;
  final bool maiusculas;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: InfoLabel(
      label: rotulo,
      child: TextBox(
        controller: controle,
        placeholder: dica,
        keyboardType: teclado,
        inputFormatters: formatos,
        textCapitalization: maiusculas
            ? TextCapitalization.characters
            : TextCapitalization.none,
      ),
    ),
  );
}

class AvisoEscola extends StatelessWidget {
  const AvisoEscola(
    this.mensagem, {
    super.key,
    this.sucesso = false,
    this.textoTentarNovo,
    this.onTentarNovo,
  });
  final String mensagem;
  final bool sucesso;

  /// Botão de nova tentativa dentro do próprio aviso, para a tela que não
  /// tem outra ação de recarregar (as que já têm um botão "Atualizar" no
  /// cabeçalho não precisam destes dois).
  final String? textoTentarNovo;
  final VoidCallback? onTentarNovo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: InfoBar(
      title: Text(sucesso ? 'Pronto' : 'Vamos tentar de novo'),
      content: Text(mensagem),
      severity: sucesso ? InfoBarSeverity.success : InfoBarSeverity.warning,
      action: textoTentarNovo == null || onTentarNovo == null
          ? null
          : Button(onPressed: onTentarNovo, child: Text(textoTentarNovo!)),
    ),
  );
}

/// Formata DD/MM/AAAA enquanto a pessoa digita.
class FormatoData extends TextInputFormatter {
  const FormatoData();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitos = newValue.text.replaceAll(RegExp(r'\D'), '');
    final limitado = digitos.length > 8 ? digitos.substring(0, 8) : digitos;
    final saida = StringBuffer();
    for (var i = 0; i < limitado.length; i++) {
      if (i == 2 || i == 4) saida.write('/');
      saida.write(limitado[i]);
    }
    final texto = saida.toString();
    return TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
  }
}

/// Mostra um código uma única vez (o servidor guarda só o hash).
Future<void> mostrarCodigo(
  BuildContext context, {
  required String titulo,
  required String codigo,
  required String explicacao,
}) => showDialog<void>(
  context: context,
  builder: (dialogo) => ContentDialog(
    title: Text(titulo),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(explicacao),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            color: MistakeMapDesign.well,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: MistakeMapDesign.border),
          ),
          child: SelectableText(
            codigo,
            textAlign: TextAlign.center,
            style: Tipo.numero.copyWith(
              letterSpacing: 3,
              color: MistakeMapDesign.primary,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Anote ou copie agora: por segurança ele não aparece de novo.',
          style: TextStyle(color: MistakeMapDesign.steel),
        ),
      ],
    ),
    actions: [
      BotaoEscola(
        'Copiar',
        onPressed: () => Clipboard.setData(ClipboardData(text: codigo)),
      ),
      BotaoEscola(
        'Fechar',
        principal: true,
        onPressed: () => Navigator.of(dialogo).pop(),
      ),
    ],
  ),
);

/// Um número da Visão geral: valor grande, rótulo e, se houver, a comparação
/// com o mês anterior.
typedef IndicadorEscola = ({
  String rotulo,
  String valor,
  IconData icone,
  Acento acento,
  String? nota,
});

/// Indicadores da Visão geral dos painéis: 2 colunas no celular, 4 em telas
/// largas, 1 com fonte muito ampliada. Mesmo desenho do [CartaoEscola]
/// (superfície com borda fina), um cartão por número.
class GradeIndicadoresEscola extends StatelessWidget {
  const GradeIndicadoresEscola({super.key, required this.itens});

  final List<IndicadorEscola> itens;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Espaco.md),
    child: LayoutBuilder(
      builder: (context, caixa) {
        final escala = MediaQuery.textScalerOf(context).scale(1);
        final largura = caixa.maxWidth / escala;
        final colunas = largura >= 720
            ? 4
            : largura >= 280
            ? 2
            : 1;
        // Cada linha numa altura só: o cartão com a comparação não deixa
        // o vizinho mais baixo.
        return Column(
          spacing: Espaco.sm,
          children: [
            for (var n = 0; n < itens.length; n += colunas)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Espaco.sm,
                  children: [
                    for (var k = n; k < n + colunas; k++)
                      Expanded(
                        child: k < itens.length
                            ? _CartaoIndicador(itens[k])
                            : const SizedBox(),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _CartaoIndicador extends StatelessWidget {
  const _CartaoIndicador(this.i);

  final IndicadorEscola i;

  @override
  Widget build(BuildContext context) => Semantics(
    label: [i.rotulo, i.valor, ?i.nota].join(': '),
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.all(Espaco.md),
      decoration: BoxDecoration(
        color: MistakeMapDesign.surface,
        border: Border.all(color: MistakeMapDesign.border),
        borderRadius: BorderRadius.circular(Raio.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: i.acento.cor.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(Raio.sm),
            ),
            child: Icon(i.icone, size: 16, color: i.acento.tinta),
          ),
          const SizedBox(height: Espaco.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              i.valor,
              style: Tipo.numero.copyWith(color: MistakeMapDesign.primary),
            ),
          ),
          const SizedBox(height: Espaco.xxs),
          Text(
            i.rotulo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Tipo.secundario.copyWith(color: MistakeMapDesign.content),
          ),
          if (i.nota != null) ...[
            const SizedBox(height: Espaco.xxs),
            Text(
              i.nota!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tipo.legenda.copyWith(color: MistakeMapDesign.steel),
            ),
          ],
        ],
      ),
    ),
  );
}
