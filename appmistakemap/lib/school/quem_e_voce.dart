import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../platform/platform_forms.dart' show PlatformCheck;
import '../layout/adaptativo.dart';
import '../theme/aparencia_dialogo.dart';
import '../theme/componentes.dart';
import '../theme/design_tokens.dart';
import '../theme/esqueleto.dart';
import '../theme/glass_surface.dart';
import 'escola_repositorio.dart';
import 'escola_ui.dart';
import 'perfil_modelos.dart';

// ─── Cadastro por perfil: "Quem é você?" ─────────────────────────────────────
// Primeira tela depois de criar a conta. A escolha define o que o app pede em
// seguida. Professor da escola, coordenação e TI só ganham o papel com
// convite: quem confere é o servidor (school-admin + trigger do banco).

// Avisos do topo do cartão enquanto o documento não está na tela. Saem
// sozinhos quando ele chega.
const _aguardeTermos =
    'Aguarde os Termos de Uso e a Política de Privacidade carregarem para '
    'continuar.';
const _termosSemCarga =
    'Os Termos de Uso e a Política de Privacidade ainda não foram carregados. '
    'Toque em "Tentar novamente".';

/// Termos de Uso e Política de Privacidade em vigor, como o servidor devolve
/// em `terms_document`. O texto mostrado é o da versão que a pessoa aceita.
typedef _Termos = ({
  String versao,
  String titulo,
  String conteudo,
  bool aceitos,
});

class TelaQuemEVoce extends StatefulWidget {
  const TelaQuemEVoce({
    super.key,
    required this.repositorio,
    required this.onConcluido,
    this.onEntrarComConta,
    this.rodape,
    this.hoje,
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

  // Documento em vigor, lido do servidor quando o perfil escolhido cria uma
  // escola. Nulo enquanto carrega ou quando a leitura falhou.
  _Termos? _termos;
  bool _carregandoTermos = false;
  String? _erroTermos;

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

  void _escolher(PerfilCadastro? perfil) {
    setState(() {
      _perfil = perfil;
      _erro = null;
      _semConvite = false;
      _aceite = false;
      _codigo.clear();
      _codigoTurma.clear();
    });
    _garantirTermos();
  }

  /// Dono e professor sem convite criam uma escola, e por isso aceitam antes
  /// os Termos de Uso e a Política de Privacidade.
  bool get _criaEscola =>
      _perfil == PerfilCadastro.dono ||
      (_perfil == PerfilCadastro.professor && _semConvite);

  void _garantirTermos() {
    if (_criaEscola && _termos == null && !_carregandoTermos) {
      _carregarTermos();
    }
  }

  Future<void> _carregarTermos() async {
    if (_carregandoTermos) return;
    setState(() {
      _carregandoTermos = true;
      _erroTermos = null;
    });
    _Termos? termos;
    String? erro;
    try {
      final r = await widget.repositorio.executar('terms_document');
      final versao = r['version'], titulo = r['title'], conteudo = r['content'];
      if (versao is String &&
          titulo is String &&
          conteudo is String &&
          conteudo.trim().isNotEmpty) {
        termos = (
          versao: versao,
          titulo: titulo,
          conteudo: conteudo,
          aceitos: r['accepted'] == true,
        );
      } else {
        erro =
            'Os Termos de Uso e a Política de Privacidade não estão '
            'disponíveis agora. Tente novamente em instantes.';
      }
    } on FalhaEscola catch (falha) {
      erro = falha.mensagem;
    } catch (_) {
      erro =
          'Não foi possível carregar os Termos de Uso e a Política de '
          'Privacidade. Tente novamente.';
    }
    if (!mounted) return;
    setState(() {
      _carregandoTermos = false;
      _erroTermos = erro;
      // O aceite marcado valia para o texto que estava na tela: versão nova
      // (ou leitura que falhou) pede a marcação de novo.
      if (termos?.versao != _termos?.versao) _aceite = false;
      _termos = termos;
      // O aviso de "ainda não carregou" deixa de valer com o documento na
      // tela.
      if (termos != null &&
          (_erro == _aguardeTermos || _erro == _termosSemCarga)) {
        _erro = null;
      }
    });
  }

  /// O que ainda falta nos termos para [para], ou nulo se está tudo certo.
  String? _faltaNosTermos(String para) {
    final termos = _termos;
    if (termos == null) {
      return _carregandoTermos ? _aguardeTermos : _termosSemCarga;
    }
    if (termos.aceitos || _aceite) return null;
    return 'Confirme a leitura e o aceite dos Termos de Uso e da Política de '
        'Privacidade para $para.';
  }

  /// Registra o aceite da versão que está na tela, uma vez por versão.
  Future<void> _aceitarTermos(RepositorioEscola repo) async {
    final termos = _termos;
    if (termos == null || termos.aceitos) return;
    await repo.executar('accept_terms', {
      'version': termos.versao,
      'accepted': _aceite,
    });
    if (!mounted) return;
    setState(
      () => _termos = (
        versao: termos.versao,
        titulo: termos.titulo,
        conteudo: termos.conteudo,
        aceitos: true,
      ),
    );
  }

  Future<void> _lerTermos(_Termos termos) => showDialog<void>(
    context: context,
    builder: (dialogo) => ContentDialog(
      // Largura de leitura do tema: uma coluna de texto corrido, não a
      // largura de um diálogo de confirmação.
      constraints: kDefaultContentDialogConstraints.copyWith(
        maxWidth: Espaco.larguraLeitura,
      ),
      content: SingleChildScrollView(
        // Rola com as setas e Page Down mesmo com o foco no botão Fechar.
        primary: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // O título rola junto com o texto: no `title` do diálogo ele fica
            // fixo e, com a fonte ampliada numa tela estreita, toma a altura
            // toda.
            SecaoTitulo(termos.titulo, descricao: 'Versão ${termos.versao}'),
            SelectableText(termos.conteudo, style: Tipo.corpo),
          ],
        ),
      ),
      actions: [
        BotaoEscola(
          'Fechar',
          principal: true,
          onPressed: () => Navigator.of(dialogo).pop(),
        ),
      ],
    ),
  );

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
    final faltaNosTermos = !_criaEscola
        ? null
        : _faltaNosTermos(
            perfil == PerfilCadastro.dono
                ? 'criar a escola'
                : 'começar no plano Grátis',
          );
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
      PerfilCadastro.professor ||
      PerfilCadastro.dono when faltaNosTermos != null => faltaNosTermos,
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
            // O espaço do plano Grátis é uma escola: o servidor só a cria
            // com o aceite da versão em vigor.
            await _aceitarTermos(repo);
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
          await _aceitarTermos(repo);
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
      // A recusa pode vir de uma versão publicada depois que o documento
      // foi lido, mesmo com aceite já registrado: relê sempre, e a versão
      // nova volta a pedir a marcação.
      if (mounted && _criaEscola) await _carregarTermos();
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
            onChanged: (v) {
              setState(() {
                _semConvite = v ?? false;
                _aceite = false;
              });
              _garantirTermos();
            },
            content: const Text('Não tenho convite: começar no plano Grátis'),
          ),
          const SizedBox(height: 12),
          if (_semConvite) ...[
            CampoEscola(
              rotulo: 'Nome do seu espaço de turmas',
              controle: _nome,
              dica: 'Ex.: Robótica com a Prof.ª Ana',
            ),
            ..._aceiteTermos(),
          ] else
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
          ..._aceiteTermos(),
        ];
      case PerfilCadastro.coordenador ||
          PerfilCadastro.ti ||
          PerfilCadastro.financeiro:
        return [codigoConvite];
    }
  }

  /// Aceite dos Termos de Uso e da Política de Privacidade: o documento em
  /// vigor (título, versão e leitura completa) e a caixa "Li e aceito".
  List<Widget> _aceiteTermos() {
    final termos = _termos;
    if (termos == null) {
      final erro = _erroTermos;
      if (erro != null) {
        return [
          AvisoEscola(erro),
          BotaoEscola('Tentar novamente', onPressed: _carregarTermos),
          const SizedBox(height: Espaco.sm),
        ];
      }
      return const [
        Esqueleto(
          rotulo: 'Carregando os Termos de Uso e a Política de Privacidade',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Espaco.xs,
            children: [
              BlocoEsqueleto(fracao: .72, altura: 14),
              BlocoEsqueleto(fracao: .4, altura: 10),
              BlocoEsqueleto(altura: Espaco.alvoToque),
            ],
          ),
        ),
        SizedBox(height: Espaco.sm),
      ];
    }
    return [
      Text(
        termos.titulo,
        style: Tipo.tituloComponente.copyWith(color: MistakeMapDesign.primary),
      ),
      const SizedBox(height: Espaco.xxs),
      Text('Versão ${termos.versao}', style: Tipo.secundario),
      const SizedBox(height: Espaco.xs),
      BotaoEscola('Ler o documento', onPressed: () => _lerTermos(termos)),
      const SizedBox(height: Espaco.xs),
      if (termos.aceitos)
        const AvisoEscola(
          'Você já aceitou esta versão dos Termos de Uso e da Política de '
          'Privacidade.',
          sucesso: true,
        )
      else ...[
        PlatformCheck(
          checked: _aceite,
          onChanged: (v) => setState(() => _aceite = v ?? false),
          content: Text(
            'Li e aceito os Termos de Uso e a Política de Privacidade '
            '(versão ${termos.versao}).',
          ),
        ),
        const SizedBox(height: Espaco.sm),
      ],
    ];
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
