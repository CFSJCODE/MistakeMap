import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../platform/platform_forms.dart' show PlatformCheck;
import '../layout/adaptativo.dart';
import '../theme/aparencia_dialogo.dart';
import '../theme/design_tokens.dart';
import '../theme/glass_surface.dart';
import 'escola_repositorio.dart';
import 'escola_ui.dart';
import 'perfil_modelos.dart';

// ─── Cadastro por perfil: "Quem é você?" ─────────────────────────────────────
// Primeira tela depois de criar a conta. A escolha define o que o app pede em
// seguida. Professor da escola, coordenação e TI só ganham o papel com
// convite: quem confere é o servidor (school-admin + trigger do banco).

class TelaQuemEVoce extends StatefulWidget {
  const TelaQuemEVoce({
    super.key,
    required this.repositorio,
    required this.onConcluido,
    this.onEntrarComConta,
    this.rodape,
    this.hoje,
    this.termosVersao,
    this.termosAceitos = false,
  });

  final RepositorioEscola repositorio;
  final ValueChanged<ContextoPerfil> onConcluido;

  /// "Já tenho conta: entrar" em cada perfil: sai desta conta e volta ao
  /// login com o perfil escolhido. Sem callback, o atalho não aparece.
  final ValueChanged<PerfilCadastro>? onEntrarComConta;

  /// Aparece no fim da escolha de perfil (o app passa as atualizações).
  final Widget? rodape;

  /// Data de referência para a idade (testes).
  final DateTime? hoje;

  /// Versão vigente dos Termos de Uso/Política de Privacidade (LGPD).
  /// Exigida de quem cria escola (perfil "dono"); `null` enquanto carrega.
  final String? termosVersao;

  /// Se esta conta já aceitou a versão vigente dos termos.
  final bool termosAceitos;

  @override
  State<TelaQuemEVoce> createState() => _TelaQuemEVoceState();
}

class _TelaQuemEVoceState extends State<TelaQuemEVoce> {
  PerfilCadastro? _perfil;
  bool _enviando = false;
  String? _erro;
  bool _semConvite = false;
  bool _aceite = false;
  String _funcao = 'programacao';

  final _nascimento = TextEditingController();
  final _codigo = TextEditingController();
  final _codigoTurma = TextEditingController();
  final _nome = TextEditingController();
  final _cnpj = TextEditingController();

  @override
  void dispose() {
    for (final c in [_nascimento, _codigo, _codigoTurma, _nome, _cnpj]) {
      c.dispose();
    }
    super.dispose();
  }

  void _escolher(PerfilCadastro? perfil) => setState(() {
    _perfil = perfil;
    _erro = null;
    _semConvite = false;
    _aceite = perfil == PerfilCadastro.dono ? widget.termosAceitos : false;
    _codigo.clear();
    _codigoTurma.clear();
  });

  Future<void> _continuar() async {
    final perfil = _perfil;
    if (perfil == null || _enviando) return;
    DateTime? nascimento;
    if (perfil.pedeNascimento) {
      nascimento = lerDataNascimento(_nascimento.text, hoje: widget.hoje);
      if (nascimento == null) {
        setState(() => _erro = 'Informe a data de nascimento (DD/MM/AAAA).');
        return;
      }
    }
    final codigo = _codigo.text.trim();
    final turma = _codigoTurma.text.trim();
    final faltando = switch (perfil) {
      PerfilCadastro.estudanteEquipe when codigo.isEmpty =>
        'Informe o código da equipe.',
      PerfilCadastro.professor when !_semConvite && codigo.isEmpty =>
        'Informe o código do convite ou comece no plano Grátis.',
      PerfilCadastro.professor when _semConvite && _nome.text.trim().isEmpty =>
        'Dê um nome ao seu espaço de turmas.',
      PerfilCadastro.responsavel when codigo.isEmpty =>
        'Informe o código que você recebeu.',
      PerfilCadastro.responsavel when !_aceite =>
        'Confirme o termo do responsável para continuar.',
      PerfilCadastro.dono when _nome.text.trim().length < 2 =>
        'Informe o nome da escola.',
      PerfilCadastro.dono when !_aceite =>
        'Confirme a leitura e o aceite dos Termos de Uso e da Política de '
            'Privacidade para criar a escola.',
      PerfilCadastro.coordenador ||
      PerfilCadastro.ti ||
      PerfilCadastro.financeiro when codigo.isEmpty =>
        'Informe o código do convite enviado pelo dono da escola.',
      _ => null,
    };
    if (faltando != null) {
      setState(() => _erro = faltando);
      return;
    }
    setState(() {
      _enviando = true;
      _erro = null;
    });
    final repo = widget.repositorio;
    try {
      switch (perfil) {
        case PerfilCadastro.estudante:
          if (codigo.isNotEmpty) {
            await repo.executar('join_class', {'code': codigo});
          }
        case PerfilCadastro.estudanteEquipe:
          await repo.executar('join_team', {
            'code': codigo,
            'team_role': _funcao,
          });
          if (turma.isNotEmpty) {
            await repo.executar('join_class', {'code': turma});
          }
        case PerfilCadastro.professor:
          if (_semConvite) {
            await repo.executar('start_free_teacher', {
              'name': _nome.text.trim(),
            });
          } else {
            await repo.executar('redeem_invite', {
              'code': codigo,
              'persona': perfil.codigo,
            });
          }
        case PerfilCadastro.responsavel:
          await repo.executar('guardian_code', {
            'code': codigo,
            'accepted': _aceite,
          });
        case PerfilCadastro.dono:
          if (!widget.termosAceitos && widget.termosVersao != null) {
            await repo.executar('accept_terms', {
              'version': widget.termosVersao,
              'accepted': _aceite,
            });
          }
          await repo.executar('create_school', {
            'name': _nome.text.trim(),
            if (_cnpj.text.trim().isNotEmpty) 'cnpj': _cnpj.text.trim(),
          });
        case PerfilCadastro.coordenador ||
            PerfilCadastro.ti ||
            PerfilCadastro.financeiro:
          await repo.executar('redeem_invite', {
            'code': codigo,
            'persona': perfil.codigo,
          });
      }
      final resposta = await repo.executar('save_profile', {
        'persona': perfil.codigo,
        if (nascimento != null) 'birth_date': dataIso(nascimento),
      });
      if (!mounted) return;
      widget.onConcluido(ContextoPerfil.deJson(resposta));
    } on FalhaEscola catch (falha) {
      if (mounted) setState(() => _erro = falha.mensagem);
    } catch (_) {
      if (mounted) {
        setState(() => _erro = 'Não foi possível concluir. Tente de novo.');
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Voltar do sistema no formulário volta à lista de perfis.
    canPop: _perfil == null,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_enviando) _escolher(null);
    },
    child: AuroraBackground(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
              children: _perfil == null ? _escolha() : _formulario(_perfil!),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _escolha() => [
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            'Quem é você?',
            style: Tipo.tituloPagina.copyWith(color: MistakeMapDesign.primary),
          ),
        ),
        const SizedBox(width: 12),
        const BotaoAparencia(),
      ],
    ),
    const SizedBox(height: 8),
    Text(
      'Escolha como você vai usar o MistakeMap. Dá para ter mais de um perfil '
      'depois: o app mostra um seletor no topo.',
      style: Tipo.corpo.copyWith(color: MistakeMapDesign.content),
    ),
    const SizedBox(height: 24),
    LayoutBuilder(
      builder: (context, caixa) => GradeAlinhada(
        colunas: caixa.maxWidth >= 640 ? 2 : 1,
        children: [
          for (final p in PerfilCadastro.values)
            CartaoPerfil(
              perfil: p,
              onTap: () => _escolher(p),
              onEntrar: widget.onEntrarComConta == null
                  ? null
                  : () => widget.onEntrarComConta!(p),
            ),
        ],
      ),
    ),
    if (widget.rodape != null) ...[const SizedBox(height: 24), widget.rodape!],
  ];

  List<Widget> _formulario(PerfilCadastro perfil) => [
    Row(
      children: [
        Tooltip(
          message: 'Voltar',
          child: IconButton(
            icon: const Icon(WindowsIcons.back, size: 18),
            onPressed: _enviando ? null : () => _escolher(null),
          ),
        ),
        const SizedBox(width: 8),
        GlassIconTile(
          icon: perfil.icone,
          ink: perfil.tinta,
          accent: perfil.acento,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            perfil.titulo,
            style: Tipo.tituloPagina.copyWith(color: MistakeMapDesign.primary),
          ),
        ),
      ],
    ),
    const SizedBox(height: 16),
    CartaoEscola(
      titulo: _tituloFormulario(perfil),
      subtitulo: _explicacao(perfil),
      children: [
        if (_erro != null) AvisoEscola(_erro!),
        ..._campos(perfil),
        const SizedBox(height: 8),
        BotaoEscola(
          _enviando ? 'Enviando…' : 'Continuar',
          principal: true,
          onPressed: _enviando ? null : _continuar,
        ),
        if (widget.onEntrarComConta != null) ...[
          const SizedBox(height: 8),
          BotaoEscola(
            'Já tenho conta de ${perfil.titulo.toLowerCase()}: entrar',
            onPressed: _enviando
                ? null
                : () => widget.onEntrarComConta!(perfil),
          ),
        ],
      ],
    ),
  ];

  String _tituloFormulario(PerfilCadastro p) => switch (p) {
    PerfilCadastro.estudante => 'Sua turma e sua idade',
    PerfilCadastro.estudanteEquipe => 'Sua equipe e sua função',
    PerfilCadastro.professor => 'Convite da escola ou plano Grátis',
    PerfilCadastro.responsavel => 'Código do seu filho ou da escola',
    PerfilCadastro.dono => 'Sua escola',
    PerfilCadastro.coordenador ||
    PerfilCadastro.ti ||
    PerfilCadastro.financeiro => 'Convite do dono',
  };

  String _explicacao(PerfilCadastro p) => switch (p) {
    PerfilCadastro.estudante =>
      'Sem código, você estuda por conta própria. Menores de 18 anos sem '
          'escola precisam do consentimento do responsável para usar a IA.',
    PerfilCadastro.estudanteEquipe =>
      'O técnico da equipe passa o código. Você pode trocar de função ou sair '
          'da equipe depois.',
    PerfilCadastro.professor =>
      'Com o convite da escola você entra nas turmas dela. Sem convite, '
          'começa no plano Grátis: 1 turma com até 4 alunos.',
    PerfilCadastro.responsavel =>
      'Use o código que seu filho mostrou no app (consentimento) ou o que a '
          'escola enviou. Você acompanha a evolução, sem ver respostas nem o '
          'caderno.',
    PerfilCadastro.dono =>
      'A escola começa no plano Grátis. No painel do dono você escolhe o '
          'plano, paga por Pix, boleto ou cartão e define quem paga: você ou o '
          'Financeiro/Compras.',
    PerfilCadastro.coordenador ||
    PerfilCadastro.ti ||
    PerfilCadastro.financeiro =>
      'Este perfil só é liberado com o convite pessoal que o dono da escola '
          'criou para o seu e-mail.',
  };

  List<Widget> _campos(PerfilCadastro p) {
    final nascimento = CampoEscola(
      rotulo: 'Data de nascimento',
      controle: _nascimento,
      dica: 'DD/MM/AAAA',
      teclado: TextInputType.number,
      formatos: const [FormatoData()],
    );
    final codigoConvite = CampoEscola(
      rotulo: 'Código do convite',
      controle: _codigo,
      dica: 'Ex.: K7P2M9QRT4WX',
      maiusculas: true,
    );
    switch (p) {
      case PerfilCadastro.estudante:
        return [
          nascimento,
          CampoEscola(
            rotulo: 'Código da turma ou da escola (opcional)',
            controle: _codigo,
            dica: 'Deixe em branco para estudar por conta própria',
          ),
        ];
      case PerfilCadastro.estudanteEquipe:
        return [
          nascimento,
          CampoEscola(
            rotulo: 'Código da equipe',
            controle: _codigo,
            maiusculas: true,
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: InfoLabel(
              label: 'Sua função na equipe',
              child: ComboBox<String>(
                isExpanded: true,
                value: _funcao,
                items: [
                  for (final f in funcoesEquipe.entries)
                    ComboBoxItem(value: f.key, child: Text(f.value)),
                ],
                onChanged: (v) => setState(() => _funcao = v ?? _funcao),
              ),
            ),
          ),
          CampoEscola(
            rotulo: 'Código da turma (opcional)',
            controle: _codigoTurma,
          ),
        ];
      case PerfilCadastro.professor:
        return [
          PlatformCheck(
            checked: _semConvite,
            onChanged: (v) => setState(() => _semConvite = v ?? false),
            content: const Text('Não tenho convite: começar no plano Grátis'),
          ),
          const SizedBox(height: 12),
          if (_semConvite)
            CampoEscola(
              rotulo: 'Nome do seu espaço de turmas',
              controle: _nome,
              dica: 'Ex.: Robótica com a Prof.ª Ana',
            )
          else
            codigoConvite,
        ];
      case PerfilCadastro.responsavel:
        return [
          CampoEscola(rotulo: 'Código', controle: _codigo, maiusculas: true),
          PlatformCheck(
            checked: _aceite,
            onChanged: (v) => setState(() => _aceite = v ?? false),
            content: const Text(
              'Sou maior de idade e responsável legal pelo estudante. Autorizo '
              'o uso do MistakeMap e da análise por IA dos exercícios dele, '
              'sem anúncios, e sei que posso retirar esta autorização a '
              'qualquer momento.',
            ),
          ),
          const SizedBox(height: 12),
        ];
      case PerfilCadastro.dono:
        return [
          CampoEscola(
            rotulo: 'Nome da escola, curso ou equipe',
            controle: _nome,
          ),
          CampoEscola(
            rotulo: 'CNPJ (opcional agora, obrigatório para cobrança)',
            controle: _cnpj,
            dica: '00.000.000/0000-00',
            teclado: TextInputType.number,
            formatos: [FilteringTextInputFormatter.allow(RegExp(r'[0-9./-]'))],
          ),
          const SizedBox(height: 12),
          if (widget.termosAceitos)
            const InfoBar(
              title: Text('Termos já aceitos nesta conta.'),
              severity: InfoBarSeverity.success,
            )
          else ...[
            const InfoBar(
              title: Text(
                '⚠️ RASCUNHO — texto ainda não aprovado pelo responsável legal',
              ),
              content: Text(
                'Os Termos de Uso e a Política de Privacidade abaixo são um '
                'rascunho temporário só para validar este mecanismo de '
                'aceite. O texto definitivo será apresentado para novo '
                'aceite antes de qualquer uso em produção.',
              ),
              severity: InfoBarSeverity.warning,
            ),
            const SizedBox(height: 8),
            PlatformCheck(
              checked: _aceite,
              onChanged: widget.termosVersao == null
                  ? null
                  : (v) => setState(() => _aceite = v ?? false),
              content: Text(
                widget.termosVersao == null
                    ? 'Carregando os termos vigentes...'
                    : 'Li e aceito os Termos de Uso e a Política de '
                          'Privacidade (versão ${widget.termosVersao}, '
                          'rascunho) para criar esta escola.',
              ),
            ),
          ],
        ];
      case PerfilCadastro.coordenador ||
          PerfilCadastro.ti ||
          PerfilCadastro.financeiro:
        return [codigoConvite];
    }
  }
}

class CartaoPerfil extends StatelessWidget {
  const CartaoPerfil({
    super.key,
    required this.perfil,
    required this.onTap,
    this.onEntrar,
  });

  final PerfilCadastro perfil;
  final VoidCallback onTap;
  final VoidCallback? onEntrar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: perfil.titulo,
    child: HoverButton(
      onPressed: onTap,
      builder: (context, estados) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        constraints: const BoxConstraints(minHeight: 112),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: estados.isHovered
              ? MistakeMapDesign.hover
              : MistakeMapDesign.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: estados.isHovered
                ? MistakeMapDesign.highlight
                : MistakeMapDesign.border,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GlassIconTile(
              icon: perfil.icone,
              ink: perfil.tinta,
              accent: perfil.acento,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    perfil.titulo,
                    style: Tipo.tituloComponente.copyWith(
                      color: MistakeMapDesign.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    perfil.descricao,
                    style: TextStyle(color: MistakeMapDesign.content),
                  ),
                  if (perfil.soComConvite) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Só com convite',
                      style: Tipo.legenda.copyWith(
                        fontWeight: FontWeight.w600,
                        color: MistakeMapDesign.warn,
                      ),
                    ),
                  ],
                  if (onEntrar != null) ...[
                    const SizedBox(height: 4),
                    HyperlinkButton(
                      key: ValueKey('entrar-${perfil.codigo}'),
                      onPressed: onEntrar,
                      child: const Text('Já tenho conta: entrar'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
