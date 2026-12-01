import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/team_login.dart' show kTeamBuild;
import '../billing/billing_repository.dart';
import '../layout/conta.dart';
import '../reports/school_reports.dart';
import '../theme/design_tokens.dart';
import '../theme/glass_surface.dart';
import 'escola_repositorio.dart';
import 'escola_ui.dart';
import 'painel_escola.dart';
import 'perfil_modelos.dart';
import 'quem_e_voce.dart';

// ─── Porta de perfil ─────────────────────────────────────────────────────────
// Fica entre o login e o app. Conta sem perfil vê "Quem é você?"; menor sem
// escola e sem consentimento vê o pedido ao responsável antes de entrar. Sem
// rede e sem contexto salvo, abre direto o app de estudante (a regra de
// acesso fica no servidor, então abrir a tela errada não libera nada). Cada
// conta tem o seu próprio perfil: a troca pelo botão de conta só existe no
// app da Equipe (testes/suporte), nunca para aluno, professor, financeiro...

class PortaDePerfil extends StatefulWidget {
  const PortaDePerfil({
    super.key,
    required this.usuarioId,
    required this.estudante,
    this.repositorio,
    this.cobranca,
    this.relatorios,
    this.preferencias = const PreferenciasPerfil(),
    this.sair,
    this.rodapeCadastro,
    this.modoEquipe = kTeamBuild,
    this.onVoltarAoInicio,
  });

  final String usuarioId;

  /// O app de sempre (navegação do estudante).
  final Widget estudante;
  final RepositorioEscola? repositorio;
  final BillingRepository? cobranca;
  final SchoolReportsRepository? relatorios;
  final PreferenciasPerfil preferencias;

  /// Sai da conta (testes trocam). Padrão: signOut do Supabase.
  final Future<void> Function()? sair;

  /// Fica no fim do "Quem é você?" (o app passa o cartão de atualização).
  final Widget? rodapeCadastro;

  /// App da equipe: quem entra já é dev ou admin, então nunca vê o
  /// "Quem é você?" (nem o login por perfil). Abre direto, com o seletor dos
  /// papéis que a conta tiver nas escolas.
  final bool modoEquipe;

  /// Volta à tela inicial do app (o login). Com ela, a lista de perfis da
  /// conta não aparece: o app abre no último perfil usado e a troca fica no
  /// botão de conta.
  final VoidCallback? onVoltarAoInicio;

  @override
  State<PortaDePerfil> createState() => _PortaDePerfilState();
}

class _PortaDePerfilState extends State<PortaDePerfil> {
  late final RepositorioEscola _repo =
      widget.repositorio ?? RepositorioEscolaSupabase(Supabase.instance.client);

  /// Cobrança da escola. Testes que trocam o repositório também trocam (ou
  /// dispensam) a cobrança.
  late final BillingRepository? _cobranca =
      widget.cobranca ??
      (widget.repositorio == null
          ? SupabaseBillingRepository(Supabase.instance.client)
          : null);

  late final SchoolReportsRepository? _relatorios =
      widget.relatorios ??
      (widget.repositorio == null
          ? SupabaseSchoolReportsRepository(Supabase.instance.client)
          : null);

  ContextoPerfil? _ctx;
  bool _carregado = false;
  String? _chaveAtiva;
  bool _consentimentoDispensado = false;

  /// Tela inicial do seletor (lista de perfis): aparece a cada abertura do
  /// app quando a conta tem dois perfis ou mais.
  late bool _naInicial = widget.onVoltarAoInicio == null;

  /// Perfil pedido no "Já tenho conta: entrar" antes deste login.
  PerfilCadastro? _pedido;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  Future<void> _iniciar() async {
    final salvo = await widget.preferencias.contexto(widget.usuarioId);
    final chave = await widget.preferencias.perfilAtivo(widget.usuarioId);
    _pedido = await widget.preferencias.perfilPedidoNoLogin();
    if (!mounted) return;
    setState(() {
      _chaveAtiva = chave;
      if (salvo != null) {
        _ctx = salvo;
        _carregado = true;
        // O contexto salvo veio do servidor no login: já abre no perfil
        // pedido em "Já tenho conta: entrar", sem passar pelo último usado.
        _aplicarPedido(salvo);
      }
    });
    await _atualizar();
  }

  /// Abre o perfil pedido no login, se esta conta o tiver. O pedido é usado
  /// uma vez só; sem o perfil, a conta abre como sempre.
  void _aplicarPedido(ContextoPerfil ctx) {
    final pedido = _pedido;
    if (pedido == null) return;
    _pedido = null;
    unawaited(widget.preferencias.pedirPerfilNoLogin(null));
    final papel = switch (pedido) {
      PerfilCadastro.estudante || PerfilCadastro.estudanteEquipe => 'student',
      _ => pedido.codigo,
    };
    for (final p in ctx.perfis) {
      if (p.papel == papel) {
        _chaveAtiva = p.chave;
        _naInicial = false;
        unawaited(
          widget.preferencias.guardarPerfilAtivo(widget.usuarioId, p.chave),
        );
        return;
      }
    }
  }

  Future<void> _entrarComOutraConta(PerfilCadastro perfil) async {
    await widget.preferencias.pedirPerfilNoLogin(perfil);
    final sair = widget.sair ?? () => Supabase.instance.client.auth.signOut();
    await sair();
  }

  Future<void> _atualizar() async {
    try {
      final ctx = await _repo.contexto();
      if (!mounted) return;
      setState(() {
        _ctx = ctx;
        _carregado = true;
        _aplicarPedido(ctx);
      });
      unawaited(widget.preferencias.guardarContexto(widget.usuarioId, ctx));
    } catch (_) {
      // Sem rede ou sem a migration ainda: segue com o que tem (ou o app de
      // estudante) e tenta de novo na próxima abertura.
      if (mounted) setState(() => _carregado = true);
    }
  }

  void _concluiuCadastro(ContextoPerfil ctx) {
    setState(() {
      _ctx = ctx;
      _chaveAtiva = null;
    });
    unawaited(widget.preferencias.guardarContexto(widget.usuarioId, ctx));
    // Confere com o servidor (papéis recém-criados, consentimento).
    unawaited(_atualizar());
  }

  void _trocar(PerfilAtivo perfil) {
    setState(() {
      _chaveAtiva = perfil.chave;
      _naInicial = false;
    });
    unawaited(
      widget.preferencias.guardarPerfilAtivo(widget.usuarioId, perfil.chave),
    );
  }

  /// Sai para o login (no app da equipe, com os atalhos das contas).
  Future<void> _trocarConta() async {
    final sair = widget.sair ?? () => Supabase.instance.client.auth.signOut();
    await sair();
  }

  /// Sair pelo botão de conta: sai e volta ao início do app.
  Future<void> _sairDoBotao() async {
    final inicio = widget.onVoltarAoInicio;
    await _trocarConta();
    inicio?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (!_carregado) {
      return const AuroraBackground(child: Center(child: ProgressRing()));
    }
    final ctx = _ctx;
    if (ctx == null) return widget.estudante;
    if (ctx.precisaCadastro && !widget.modoEquipe) {
      return TelaQuemEVoce(
        repositorio: _repo,
        onConcluido: _concluiuCadastro,
        onEntrarComConta: _entrarComOutraConta,
        rodape: widget.rodapeCadastro,
      );
    }
    final perfis = ctx.perfis;
    final ativo = ctx.perfilInicial(_chaveAtiva);
    if (perfis.length >= 2 && _naInicial) {
      return TelaInicialPerfis(
        perfis: perfis,
        ativo: ativo,
        onEscolher: _trocar,
        onTrocarConta: _trocarConta,
      );
    }
    Widget conteudo;
    if (ativo.ehEstudante &&
        ctx.consentimentoPendente &&
        !_consentimentoDispensado) {
      conteudo = TelaConsentimentoPendente(
        repositorio: _repo,
        onConferir: _atualizar,
        onContinuar: () => setState(() => _consentimentoDispensado = true),
      );
    } else if (ativo.ehEstudante) {
      conteudo = widget.estudante;
    } else if (ativo.papel == 'guardian' && ativo.escolaId == null) {
      conteudo = TelaResponsavel(
        perfil: ativo,
        repositorio: _repo,
        onMudou: _atualizar,
      );
    } else {
      conteudo = TelaPainelEscola(
        key: ValueKey(ativo.chave),
        perfil: ativo,
        repositorio: _repo,
        cobranca: _cobranca,
        relatorios: _relatorios,
      );
    }
    final noEstudante = identical(conteudo, widget.estudante);
    // O voltar do sistema não troca de perfil: fecha o que estiver aberto e,
    // na primeira tela do perfil, fecha o app. Trocar de perfil é só pelo
    // botão de conta. O app de estudante fica vivo (IndexedStack) ao trocar
    // de perfil, para não perder abas, rascunhos e a fila de sincronização.
    // Escondido, o app de estudante não pode segurar o voltar do painel.
    final pilha = IndexedStack(
      index: noEstudante ? 0 : 1,
      children: [
        PerfilEmTela(visivel: noEstudante, child: widget.estudante),
        noEstudante ? const SizedBox() : conteudo,
      ],
    );
    // A troca de perfil, a aparência e o sair ficam no botão de conta do
    // topo de cada tela (sem pedir a senha de novo). Só o app da Equipe
    // (testes/suporte) pode trocar de perfil pelo botão: cada conta de
    // verdade (aluno, professor, financeiro...) tem o seu próprio perfil,
    // sem alternar para outro nem para o de outra unidade.
    return ContaAtual(
      perfis: perfis,
      ativo: ativo,
      onTrocar: _trocar,
      onSair: _sairDoBotao,
      podeTrocarPerfil: widget.modoEquipe,
      child: pilha,
    );
  }
}

/// Diz ao app de estudante se ele está na tela. Escondido atrás de outro
/// perfil (IndexedStack), ele continua vivo, mas não trata o voltar.
class PerfilEmTela extends InheritedWidget {
  const PerfilEmTela({super.key, required this.visivel, required super.child});

  final bool visivel;

  /// Fora da porta de perfil, está sempre na tela.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PerfilEmTela>()?.visivel ??
      true;

  @override
  bool updateShouldNotify(PerfilEmTela old) => old.visivel != visivel;
}

/// Tela inicial do seletor: todos os perfis da conta. O voltar daqui fecha o
/// app; cada perfil abre a tela dele sem outro login.
class TelaInicialPerfis extends StatelessWidget {
  const TelaInicialPerfis({
    super.key,
    required this.perfis,
    required this.ativo,
    required this.onEscolher,
    this.onTrocarConta,
  });

  final List<PerfilAtivo> perfis;
  final PerfilAtivo ativo;
  final ValueChanged<PerfilAtivo> onEscolher;

  /// Volta ao login para entrar com outra conta.
  final Future<void> Function()? onTrocarConta;

  @override
  Widget build(BuildContext context) => AuroraBackground(
    child: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 32, 16, 32),
            children: [
              CartaoEscola(
                titulo: 'Escolha o perfil',
                subtitulo:
                    'Toque num perfil para abrir. Depois, troque de perfil pelo '
                    'botão de conta, no topo.',
                children: [
                  for (final p in perfis) ...[
                    BotaoEscola(
                      p.chave == ativo.chave ? '${p.rotulo} (atual)' : p.rotulo,
                      key: ValueKey('perfil-${p.chave}'),
                      principal: p.chave == ativo.chave,
                      onPressed: () => onEscolher(p),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
              if (onTrocarConta != null)
                CartaoEscola(
                  titulo: 'Conta',
                  subtitulo: 'Para entrar com outra conta, volte ao login.',
                  children: [
                    BotaoEscola(
                      'Trocar de conta',
                      key: const ValueKey('trocar-conta'),
                      onPressed: () => onTrocarConta!(),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Menor de 18 anos sem escola: gera o código para o responsável aceitar na
/// conta dele. A IA fica bloqueada no servidor até o aceite.
class TelaConsentimentoPendente extends StatefulWidget {
  const TelaConsentimentoPendente({
    super.key,
    required this.repositorio,
    required this.onConferir,
    required this.onContinuar,
  });

  final RepositorioEscola repositorio;
  final Future<void> Function() onConferir;
  final VoidCallback onContinuar;

  @override
  State<TelaConsentimentoPendente> createState() =>
      _TelaConsentimentoPendenteState();
}

class _TelaConsentimentoPendenteState extends State<TelaConsentimentoPendente> {
  bool _enviando = false;
  String? _erro;

  Future<void> _gerar() async {
    setState(() {
      _enviando = true;
      _erro = null;
    });
    try {
      final r = await widget.repositorio.executar('request_guardian_consent');
      if (!mounted) return;
      await mostrarCodigo(
        context,
        titulo: 'Código para o seu responsável',
        codigo: '${r['code']}',
        explicacao:
            'Peça para ele criar a conta dele no MistakeMap, escolher "Pai ou '
            'responsável" e digitar este código. Vale por 7 dias.',
      );
    } on FalhaEscola catch (f) {
      if (mounted) setState(() => _erro = f.mensagem);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuroraBackground(
    child: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 32, 16, 32),
            children: [
              CartaoEscola(
                titulo: 'Falta o consentimento do seu responsável',
                subtitulo:
                    'Pela LGPD, quem tem menos de 18 anos e usa o app sem a '
                    'escola precisa da autorização do responsável para usar '
                    'a análise por IA. Sem anúncios, sempre.',
                children: [
                  if (_erro != null) AvisoEscola(_erro!),
                  BotaoEscola(
                    _enviando ? 'Gerando…' : 'Gerar código para o responsável',
                    principal: true,
                    onPressed: _enviando ? null : _gerar,
                  ),
                  const SizedBox(height: 12),
                  BotaoEscola(
                    'Ele já aceitou: conferir',
                    onPressed: _enviando ? null : widget.onConferir,
                  ),
                  const SizedBox(height: 12),
                  BotaoEscola(
                    'Continuar sem a IA por enquanto',
                    onPressed: widget.onContinuar,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Se você entrar numa turma da escola, a escola cuida do '
                    'consentimento e este passo some.',
                    style: TextStyle(color: MistakeMapDesign.steel),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
