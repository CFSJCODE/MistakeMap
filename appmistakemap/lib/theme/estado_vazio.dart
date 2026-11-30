import 'package:fluent_ui/fluent_ui.dart';

import 'control_styles.dart';
import 'design_tokens.dart';

// Estado vazio compartilhado pelas listas e cartões dos painéis Fluent
// (escola, TI, Central da Equipe, plataforma do estudante): ícone discreto,
// a mensagem específica da tela e, quando há algo a fazer a respeito, uma
// ação. Não é a tela inteira — o Mapa de erros tem seu próprio estado vazio,
// maior e em Material (`ListaVazia`, em main.dart).
class EstadoVazio extends StatelessWidget {
  const EstadoVazio(
    this.mensagem, {
    super.key,
    this.icone = WindowsIcons.bulleted_list,
    this.textoAcao,
    this.onAcao,
  });

  final String mensagem;
  final IconData icone;
  final String? textoAcao;
  final VoidCallback? onAcao;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Espaco.md),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icone, size: 28, color: MistakeMapDesign.steel),
        const SizedBox(height: Espaco.sm),
        Text(
          mensagem,
          textAlign: TextAlign.center,
          style: TextStyle(color: MistakeMapDesign.steel),
        ),
        if (textoAcao != null && onAcao != null) ...[
          const SizedBox(height: Espaco.xs),
          MistakeMapHyperlinkButton(onPressed: onAcao, child: Text(textoAcao!)),
        ],
      ],
    ),
  );
}
