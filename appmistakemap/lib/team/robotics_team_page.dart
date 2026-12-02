import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import '../school/escola_repositorio.dart';
import '../school/escola_ui.dart';
import '../school/perfil_modelos.dart';
import '../theme/control_styles.dart';
import '../theme/design_tokens.dart';
import '../theme/glass_surface.dart';
import 'robotics_fll_rubrics.dart';
import 'robotics_team_models.dart';

enum _AbaRobotica { equipe, calendario, competicoes, treinos }

class RoboticsTeamPage extends StatefulWidget {
  const RoboticsTeamPage({
    super.key,
    required this.teamId,
    required this.teamName,
    required this.repository,
  });

  final String teamId;
  final String teamName;
  final RepositorioEscola repository;

  @override
  State<RoboticsTeamPage> createState() => _RoboticsTeamPageState();
}

class _RoboticsTeamPageState extends State<RoboticsTeamPage> {
  RoboticsTeamDashboard? _dashboard;
  _AbaRobotica _aba = _AbaRobotica.equipe;
  bool _carregando = true;
  bool _salvando = false;
  String? _erro;
  String? _aviso;
  DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _diaSelecionado = DateTime.now();
  Timer? _timer;
  Stopwatch? _cronometro;
  int _segundosRestantes = duracaoTreinoRobotico.inSeconds;
  bool _treinoEmCurso = false;
  bool _treinoConcluido = false;
  final _notaTreino = TextEditingController();
  final _observacaoTreino = TextEditingController();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _cronometro?.stop();
    _notaTreino.dispose();
    _observacaoTreino.dispose();
    super.dispose();
  }

  Future<void> _carregar({bool silencioso = false}) async {
    if (!silencioso && mounted) {
      setState(() {
        _carregando = true;
        _erro = null;
      });
    }
    try {
      final dados = await widget.repository.executar('robotics_dashboard', {
        'team_id': widget.teamId,
      });
      if (!mounted) return;
      setState(() {
        _dashboard = RoboticsTeamDashboard.fromJson(dados);
        _erro = null;
      });
    } catch (erro) {
      if (!mounted) return;
      setState(() {
        _erro = erro is FalhaEscola
            ? erro.mensagem
            : 'Não foi possível carregar os dados da equipe.';
      });
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<bool> _executar(String acao, RoboticaJson dados) async {
    if (_salvando) return false;
    setState(() {
      _salvando = true;
      _erro = null;
      _aviso = null;
    });
    try {
      await widget.repository.executar(acao, dados);
      await _carregar(silencioso: true);
      if (mounted) setState(() => _aviso = 'Alteração salva.');
      return true;
    } catch (erro) {
      if (mounted) {
        setState(
          () => _erro = erro is FalhaEscola
              ? erro.mensagem
              : 'Não foi possível salvar. Tente novamente.',
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _editarPerfilEquipe() async {
    final perfil = _dashboard?.profile;
    if (perfil == null) return;
    final valores = await _mostrarFormulario(
      context,
      titulo: 'Informações da equipe',
      campos: [
        _CampoRobotica(
          'description',
          'Sobre a equipe',
          valor: perfil.description,
          maxLinhas: 4,
        ),
        _CampoRobotica('season', 'Temporada', valor: perfil.season),
        _CampoRobotica('robot_name', 'Nome do robô', valor: perfil.robotName),
        _CampoRobotica(
          'goals',
          'Objetivos da equipe',
          valor: perfil.goals,
          maxLinhas: 4,
        ),
        _CampoRobotica(
          'equipment',
          'Equipamentos e recursos',
          valor: perfil.equipment,
          maxLinhas: 4,
        ),
      ],
    );
    if (valores == null) return;
    await _executar('robotics_save_team_profile', {
      'team_id': widget.teamId,
      ...valores,
    });
  }

  Future<void> _editarMeuPerfil() async {
    final meu = _dashboard?.me;
    final valores = await _mostrarFormulario(
      context,
      titulo: 'Minha participação na equipe',
      aviso:
          'Essas informações ficam visíveis para as pessoas da equipe. '
          'Não inclua telefone, endereço ou dados pessoais sensíveis.',
      campos: [
        _CampoRobotica(
          'display_name',
          'Como quer ser chamado na equipe',
          valor: meu?.displayName ?? '',
        ),
        _CampoRobotica(
          'interests',
          'Áreas de interesse',
          valor: meu?.interests ?? '',
          maxLinhas: 3,
        ),
        _CampoRobotica(
          'skills',
          'Habilidades que quer compartilhar',
          valor: meu?.skills ?? '',
          maxLinhas: 3,
        ),
        _CampoRobotica(
          'learning_goal',
          'O que gostaria de aprender',
          valor: meu?.learningGoal ?? '',
          maxLinhas: 3,
        ),
      ],
    );
    if (valores == null) return;
    await _executar('robotics_save_competitor_profile', {
      'team_id': widget.teamId,
      ...valores,
    });
  }

  Future<void> _editarEvento([RoboticsEvent? evento]) async {
    final resultado = await showDialog<RoboticaJson>(
      context: context,
      builder: (context) => _EditorEvento(
        evento: evento,
        competicaoPadrao: _dashboard?.competition ?? 'projeto',
      ),
    );
    if (resultado == null) return;
    await _executar('robotics_save_event', {
      'team_id': widget.teamId,
      if (evento != null) 'event_id': evento.id,
      ...resultado,
    });
  }

  Future<void> _editarPontuacao(
    RoboticsEvent evento, {
    RoboticsScore? pontuacao,
    RoboticsFllRubricCriterion? rubrica,
  }) async {
    final valores = await _mostrarFormulario(
      context,
      titulo: pontuacao == null ? 'Registrar avaliação' : 'Editar avaliação',
      aviso: rubrica == null
          ? null
          : 'Níveis: 1 Fase inicial · 2 Em desenvolvimento · '
                '3 Finalizado · 4 Excedente. Confira a rubrica oficial '
                'da temporada; este atalho não calcula prêmios.',
      campos: [
        if (rubrica == null)
          _CampoRobotica(
            'criterion',
            'Critério de avaliação',
            valor: pontuacao?.criterion ?? '',
            obrigatorio: true,
          ),
        _CampoRobotica(
          'score',
          rubrica == null ? 'Pontuação obtida' : 'Nível da rubrica (1 a 4)',
          valor: pontuacao == null ? '' : _formatarNumero(pontuacao.score),
          teclado: TextInputType.numberWithOptions(decimal: rubrica == null),
          obrigatorio: true,
        ),
        if (rubrica == null)
          _CampoRobotica(
            'max_score',
            'Pontuação máxima',
            valor: pontuacao == null ? '' : _formatarNumero(pontuacao.maxScore),
            teclado: const TextInputType.numberWithOptions(decimal: true),
            obrigatorio: true,
          ),
        _CampoRobotica(
          'notes',
          'Observações',
          valor: pontuacao?.notes ?? '',
          maxLinhas: 3,
        ),
      ],
    );
    if (valores == null) return;
    final score = double.tryParse(valores['score']!.replaceAll(',', '.'));
    final maxScore = rubrica == null
        ? double.tryParse(valores['max_score']!.replaceAll(',', '.'))
        : 4.0;
    if (score == null) {
      setState(
        () => _erro = 'Informe uma pontuação válida para esta avaliação.',
      );
      return;
    }
    if (rubrica != null && !isValidRoboticsFllLevel(score)) {
      setState(() => _erro = 'Selecione um nível inteiro entre 1 e 4.');
      return;
    }
    final double maxScoreValido;
    if (rubrica == null) {
      if (maxScore == null ||
          !score.isFinite ||
          !maxScore.isFinite ||
          score < 0 ||
          maxScore <= 0 ||
          score > maxScore) {
        setState(
          () => _erro = 'Informe uma pontuação válida, entre zero e o máximo do critério.',
        );
        return;
      }
      maxScoreValido = maxScore;
    } else {
      maxScoreValido = 4;
    }
    await _executar('robotics_save_score', {
      'team_id': widget.teamId,
      'event_id': evento.id,
      'criterion': rubrica?.storageLabel ?? valores['criterion'],
      'score': score,
      'max_score': maxScoreValido,
      'notes': valores['notes'],
    });
  }

  Future<void> _adicionarAvaliacaoFll(RoboticsEvent evento) async {
    final rubrica = await showDialog<RoboticsFllRubricCriterion>(
      context: context,
      builder: (context) => ContentDialog(
        title: const Text('Modelo de avaliação FLL'),
        content: SizedBox(
          width: 440,
          height: 440,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Escolha uma área e um critério. Os nomes são um ponto '
                  'de partida baseado nas rubricas enviadas; confirme os '
                  'critérios da edição usada no evento.',
                ),
                const SizedBox(height: 12),
                for (final grupo in roboticsFllRubricGroups) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: Text(
                      grupo.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  for (final criterio in grupo.criteria)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Button(
                        onPressed: () => Navigator.of(context).pop(criterio),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(criterio.name),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          MistakeMapButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (rubrica == null) return;
    await _editarPontuacao(evento, rubrica: rubrica);
  }

  Future<void> _verDetalhesEvento(RoboticsEvent evento) async {
    final acao = await showDialog<String>(
      context: context,
      builder: (context) => ContentDialog(
        title: Text(evento.title),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${evento.tipo} · ${_dataHora(evento.startsAt)}'),
              if (evento.competicao.isNotEmpty)
                Text('Competição: ${evento.competicao}'),
              if (evento.location.isNotEmpty) Text('Local: ${evento.location}'),
              if (evento.cancelled)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('Este evento foi cancelado.'),
                ),
              if (evento.summary.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  evento.summary,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
              if (evento.details.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(evento.details),
              ],
            ],
          ),
        ),
        actions: [
          if (_dashboard?.manager == true)
            MistakeMapButton(
              onPressed: () => Navigator.pop(context, 'edit'),
              child: const Text('Editar'),
            ),
          MistakeMapFilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
    if (acao == 'edit') await _editarEvento(evento);
  }

  Future<void> _iniciarTreino() async {
    _timer?.cancel();
    _cronometro = Stopwatch()..start();
    setState(() {
      _segundosRestantes = duracaoTreinoRobotico.inSeconds;
      _treinoEmCurso = true;
      _treinoConcluido = false;
      _notaTreino.clear();
      _observacaoTreino.clear();
      _erro = null;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final decorrido = _cronometro?.elapsed ?? Duration.zero;
      final restantes = segundosRestantesTreinoRobotico(decorrido);
      if (restantes == 0) {
        timer.cancel();
        _cronometro?.stop();
        if (mounted) {
          setState(() {
            _segundosRestantes = 0;
            _treinoEmCurso = false;
            _treinoConcluido = true;
            _aviso = 'Tempo encerrado. Registre a pontuação do robô.';
          });
        }
      } else if (mounted) {
        setState(() => _segundosRestantes = restantes);
      }
    });
  }

  void _cancelarTreino() {
    _timer?.cancel();
    _cronometro?.stop();
    setState(() {
      _treinoEmCurso = false;
      _treinoConcluido = false;
      _segundosRestantes = duracaoTreinoRobotico.inSeconds;
    });
  }

  Future<void> _salvarTreino() async {
    final score = double.tryParse(_notaTreino.text.trim().replaceAll(',', '.'));
    if (score == null || !score.isFinite || score < 0) {
      setState(
        () => _erro = 'Informe uma pontuação válida, igual ou maior que zero.',
      );
      return;
    }
    final salvo = await _executar('robotics_save_run', {
      'team_id': widget.teamId,
      'score': score,
      'notes': _observacaoTreino.text.trim(),
    });
    if (salvo && mounted) {
      setState(() {
        _treinoConcluido = false;
        _segundosRestantes = duracaoTreinoRobotico.inSeconds;
        _notaTreino.clear();
        _observacaoTreino.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) => AuroraBackground(
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Button(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Icon(WindowsIcons.back, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _dashboard?.name ?? widget.teamName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Tipo.tituloSecao.copyWith(
                          color: MistakeMapDesign.primary,
                        ),
                      ),
                      Text(
                        'Equipe de robótica · ${competicoes[_dashboard?.competition] ?? 'Projeto'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Tipo.secundario,
                      ),
                    ],
                  ),
                ),
                Button(
                  onPressed: _carregando ? null : () => _carregar(),
                  child: const Icon(WindowsIcons.refresh, size: 18),
                ),
              ],
            ),
          ),
          if (_erro != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AvisoEscola(
                _erro!,
                textoTentarNovo: 'Atualizar',
                onTentarNovo: _carregar,
              ),
            ),
          if (_aviso != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AvisoEscola(_aviso!, sucesso: true),
            ),
          if (_carregando && _dashboard == null)
            const Expanded(child: Center(child: ProgressRing()))
          else if (_dashboard == null)
            const Expanded(
              child: Center(child: Text('Não foi possível abrir esta equipe.')),
            )
          else
            Expanded(
              child: Column(
                children: [
                  _seletorAbas(),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 920),
                          child: _conteudoAba(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  Widget _seletorAbas() {
    const abas = _AbaRobotica.values;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        spacing: 8,
        children: [
          for (final aba in abas)
            _aba == aba
                ? MistakeMapFilledButton(
                    onPressed: () => setState(() => _aba = aba),
                    child: Text(_rotuloAba(aba)),
                  )
                : MistakeMapButton(
                    onPressed: () => setState(() => _aba = aba),
                    child: Text(_rotuloAba(aba)),
                  ),
        ],
      ),
    );
  }

  String _rotuloAba(_AbaRobotica aba) => switch (aba) {
    _AbaRobotica.equipe => 'Equipe',
    _AbaRobotica.calendario => 'Calendário',
    _AbaRobotica.competicoes => 'Competições',
    _AbaRobotica.treinos => 'Treinos do robô',
  };

  Widget _conteudoAba() => switch (_aba) {
    _AbaRobotica.equipe => _abaEquipe(),
    _AbaRobotica.calendario => _abaCalendario(),
    _AbaRobotica.competicoes => _abaCompeticoes(),
    _AbaRobotica.treinos => _abaTreinos(),
  };

  Widget _abaEquipe() {
    final dados = _dashboard!;
    final perfil = dados.profile;
    final stats = dados.statistics;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _indicador('${stats.competitionEvents}', 'competições'),
            _indicador(
              stats.averageEventPercent == null
                  ? '—'
                  : '${_formatarNumero(stats.averageEventPercent!)}%',
              'média por avaliação',
            ),
            _indicador('${stats.runs}', 'treinos cronometrados'),
            _indicador(
              stats.bestRunScore == null
                  ? '—'
                  : _formatarNumero(stats.bestRunScore!),
              'melhor pontuação em treino',
            ),
          ],
        ),
        CartaoEscola(
          titulo: 'Informações da equipe',
          subtitulo: 'Dados compartilhados com os participantes.',
          children: [
            _linhaDado('Temporada', perfil.season),
            _linhaDado('Nome do robô', perfil.robotName),
            _linhaDado('Sobre a equipe', perfil.description),
            _linhaDado('Objetivos', perfil.goals),
            _linhaDado('Equipamentos e recursos', perfil.equipment),
            if (dados.manager)
              BotaoEscola(
                'Editar informações',
                principal: true,
                onPressed: _salvando ? null : _editarPerfilEquipe,
              ),
            if (dados.manager &&
                perfil.description.isEmpty &&
                perfil.season.isEmpty &&
                perfil.robotName.isEmpty &&
                perfil.goals.isEmpty &&
                perfil.equipment.isEmpty)
              const Text(
                'Complete o perfil para compartilhar os dados úteis da equipe.',
              ),
          ],
        ),
        if (dados.member)
          CartaoEscola(
            titulo: 'Minha participação',
            subtitulo: 'Compartilhe seus interesses, habilidades e o que deseja aprender.',
            children: [
              _linhaDado('Nome de exibição', dados.me?.displayName ?? ''),
              _linhaDado('Interesses', dados.me?.interests ?? ''),
              _linhaDado('Habilidades', dados.me?.skills ?? ''),
              _linhaDado(
                'Objetivo de aprendizado',
                dados.me?.learningGoal ?? '',
              ),
              BotaoEscola(
                'Editar meu perfil',
                onPressed: _salvando ? null : _editarMeuPerfil,
              ),
            ],
          ),
        if (dados.members.isNotEmpty)
          CartaoEscola(
            titulo: 'Participantes',
            subtitulo: 'Cada participante controla as informações que escolhe compartilhar.',
            children: [
              for (final member in dados.members) _cartaoParticipante(member),
            ],
          ),
        CartaoEscola(
          titulo: 'Resultados entre competições',
          subtitulo: 'Percentual normalizado pela pontuação máxima dos critérios registrados.',
          children: [
            _graficoCompeticoes(dados.events),
            if (dados.eventsTruncated)
              const Text(
                'Gráfico com os 200 eventos mais recentes; os indicadores '
                'consideram todo o histórico.',
              ),
            if (stats.scoredEvents > 0)
              Text(
                'Melhor resultado: ${_formatarNumero(stats.bestEventPercent!)}% '
                'em ${stats.scoredEvents} competição(ões) avaliadas.',
              )
            else
              const Text(
                'Registre avaliações para começar a comparar eventos.',
              ),
          ],
        ),
      ],
    );
  }

  Widget _indicador(String valor, String rotulo) => Container(
    constraints: const BoxConstraints(minWidth: 150, maxWidth: 220),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: MistakeMapDesign.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: MistakeMapDesign.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          valor,
          style: Tipo.numero.copyWith(color: MistakeMapDesign.primary),
        ),
        const SizedBox(height: 4),
        Text(rotulo, style: Tipo.secundario),
      ],
    ),
  );

  Widget _linhaDado(String rotulo, String valor) {
    if (valor.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(valor),
        ],
      ),
    );
  }

  Widget _cartaoParticipante(RoboticsCompetitor participante) {
    final funcao = funcoesEquipe[participante.teamRole] ?? 'Participante';
    final nome = participante.displayName.trim().isEmpty
        ? funcao
        : '${participante.displayName} · $funcao';
    final linhas = [
      if (participante.interests.isNotEmpty)
        'Interesses: ${participante.interests}',
      if (participante.skills.isNotEmpty) 'Habilidades: ${participante.skills}',
      if (participante.learningGoal.isNotEmpty)
        'Quer aprender: ${participante.learningGoal}',
    ];
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: MistakeMapDesign.well,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(nome, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (linhas.isNotEmpty) ...[
            const SizedBox(height: 4),
            for (final linha in linhas) Text(linha),
          ],
        ],
      ),
    );
  }

  Widget _graficoCompeticoes(List<RoboticsEvent> eventos) {
    final pontuados =
        eventos
            .where(
              (evento) =>
                  evento.kind == 'competition' && evento.scorePercent != null,
            )
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    if (pontuados.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text(
          'Ainda não há pontuações suficientes para montar o gráfico.',
        ),
      );
    }
    final descricao = pontuados
        .map(
          (evento) =>
              '${evento.title}: ${_formatarNumero(evento.scorePercent!)} por cento',
        )
        .join('; ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: 'Gráfico de resultados por competição. $descricao',
          child: SizedBox(
            height: 150,
            child: CustomPaint(
              painter: _GraficoBarras(
                valores: [for (final evento in pontuados) evento.scorePercent!],
                maximo: 100,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final evento in pontuados)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '${evento.title} · ${_formatarNumero(evento.scorePercent!)}% '
              '(${_formatarNumero(evento.scoreTotal)} de '
              '${_formatarNumero(evento.scoreMaximum)})',
            ),
          ),
      ],
    );
  }

  Widget _abaCalendario() {
    final dados = _dashboard!;
    final eventosDoMes = dados.events.where((evento) {
      final inicio = evento.startsAt.toLocal();
      return inicio.year == _mes.year && inicio.month == _mes.month;
    }).toList();
    final eventosDoDia = eventosDoMes.where((evento) {
      final inicio = evento.startsAt.toLocal();
      return _mesmoDia(inicio, _diaSelecionado);
    }).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final primeiroDia = DateTime(_mes.year, _mes.month, 1);
    final deslocamento = primeiroDia.weekday - 1;
    final diasNoMes = DateTime(_mes.year, _mes.month + 1, 0).day;
    final celulas = ((deslocamento + diasNoMes + 6) ~/ 7) * 7;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CartaoEscola(
          titulo: 'Calendário da equipe',
          subtitulo:
              'Encontros, mentorias, eventos e competições em visão mensal.',
          children: [
            if (dados.eventsTruncated)
              const Text(
                'O calendário mostra apenas os 200 eventos mais recentes; '
                'alguns meses podem não incluir eventos antigos.',
              ),
            Row(
              children: [
                Button(
                  onPressed: () => _mudarMes(-1),
                  child: const Icon(WindowsIcons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    _mesNome(_mes),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Button(
                  onPressed: () => _mudarMes(1),
                  child: const Icon(WindowsIcons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final dia in [
                  'Seg',
                  'Ter',
                  'Qua',
                  'Qui',
                  'Sex',
                  'Sáb',
                  'Dom',
                ])
                  Expanded(
                    child: Center(
                      child: Text(
                        dia,
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: celulas,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                crossAxisSpacing: 3,
                mainAxisSpacing: 3,
                childAspectRatio: 1.15,
              ),
              itemBuilder: (context, index) {
                final numero = index - deslocamento + 1;
                if (numero < 1 || numero > diasNoMes) {
                  return const SizedBox.shrink();
                }
                final dia = DateTime(_mes.year, _mes.month, numero);
                final temEvento = eventosDoMes.any(
                  (evento) => _mesmoDia(evento.startsAt.toLocal(), dia),
                );
                final selecionado = _mesmoDia(dia, _diaSelecionado);
                return Semantics(
                  button: true,
                  selected: selecionado,
                  label:
                      '$numero de ${_mesNome(_mes)}'
                      '${temEvento ? ', com atividade' : ''}',
                  child: Button(
                    onPressed: () => setState(() => _diaSelecionado = dia),
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                      backgroundColor: WidgetStatePropertyAll(
                        selecionado
                            ? MistakeMapDesign.aqua.withValues(alpha: .3)
                            : Colors.transparent,
                      ),
                      shape: WidgetStatePropertyAll(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: selecionado
                                ? MistakeMapDesign.aquaInk
                                : MistakeMapDesign.border,
                          ),
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('$numero'),
                        if (temEvento)
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: MistakeMapDesign.azureInk,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            if (dados.manager)
              BotaoEscola(
                'Cadastrar atividade',
                principal: true,
                onPressed: _salvando ? null : () => _editarEvento(),
              ),
          ],
        ),
        CartaoEscola(
          titulo:
              'Atividades de ${_diaSelecionado.day} de ${_mesNome(_diaSelecionado)}',
          children: eventosDoDia.isEmpty
              ? [const Text('Não há atividades programadas para este dia.')]
              : [for (final evento in eventosDoDia) _cartaoEvento(evento)],
        ),
      ],
    );
  }

  void _mudarMes(int delta) {
    setState(() {
      _mes = DateTime(_mes.year, _mes.month + delta);
      _diaSelecionado = DateTime(_mes.year, _mes.month, 1);
    });
  }

  Widget _cartaoEvento(RoboticsEvent evento) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: MistakeMapDesign.well,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: MistakeMapDesign.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              evento.tipo,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (evento.cancelled)
              Text('Cancelado', style: TextStyle(color: MistakeMapDesign.bad)),
            if (evento.competicao.isNotEmpty) Text(evento.competicao),
          ],
        ),
        const SizedBox(height: 4),
        Text(evento.title, style: Tipo.tituloSecao),
        Text('${_dataHora(evento.startsAt)} – ${_hora(evento.endsAt)}'),
        if (evento.location.isNotEmpty) Text('Local: ${evento.location}'),
        if (evento.summary.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(evento.summary),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            BotaoEscola(
              'Ver detalhes',
              onPressed: () => _verDetalhesEvento(evento),
            ),
            if (_dashboard?.manager == true)
              BotaoEscola(
                'Editar',
                onPressed: _salvando ? null : () => _editarEvento(evento),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _abaCompeticoes() {
    final eventos =
        _dashboard!.events
            .where((evento) => evento.kind == 'competition')
            .toList()
          ..sort((a, b) => b.startsAt.compareTo(a.startsAt));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_dashboard!.manager)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: BotaoEscola(
              'Cadastrar competição',
              principal: true,
              onPressed: _salvando ? null : () => _editarEvento(),
            ),
          ),
        if (eventos.isEmpty)
          const CartaoEscola(
            titulo: 'Competições',
            children: [Text('Ainda não há competições no calendário.')],
          )
        else
          for (final evento in eventos)
            CartaoEscola(
              titulo: evento.title,
              subtitulo:
                  '${evento.competicao} · ${_dataHora(evento.startsAt)}'
                  '${evento.cancelled ? ' · Cancelada' : ''}',
              children: [
                if (evento.scorePercent != null)
                  Text(
                    'Resultado normalizado: '
                    '${_formatarNumero(evento.scorePercent!)}% '
                    '(${_formatarNumero(evento.scoreTotal)} de '
                    '${_formatarNumero(evento.scoreMaximum)})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                if (evento.scores.isEmpty)
                  const Text('Nenhuma avaliação registrada ainda.'),
                for (final score in evento.scores)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${score.criterion}: ${_formatarNumero(score.score)}'
                            ' / ${_formatarNumero(score.maxScore)}'
                            '${score.notes.isEmpty ? '' : ' · ${score.notes}'}',
                          ),
                        ),
                        if (_dashboard!.manager)
                          Button(
                            onPressed: _salvando
                                ? null
                                : () => _editarPontuacao(
                                    evento,
                                    pontuacao: score,
                                  ),
                            child: const Text('Editar'),
                          ),
                      ],
                    ),
                  ),
                if (_dashboard!.manager)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      BotaoEscola(
                        'Adicionar critério',
                        onPressed: _salvando
                            ? null
                            : () => _editarPontuacao(evento),
                      ),
                      if (evento.competition == 'fll')
                        BotaoEscola(
                          'Modelo de rubrica FLL',
                          onPressed: _salvando
                              ? null
                              : () => _adicionarAvaliacaoFll(evento),
                        ),
                    ],
                  ),
                if (evento.scores.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _graficoCompeticoes([evento]),
                  ),
              ],
            ),
      ],
    );
  }

  Widget _abaTreinos() {
    final dados = _dashboard!;
    final minuto = (_segundosRestantes ~/ 60).toString().padLeft(2, '0');
    final segundo = (_segundosRestantes % 60).toString().padLeft(2, '0');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CartaoEscola(
          titulo: 'Treino cronometrado do robô',
          subtitulo:
              'Cada tentativa tem duração fixa de 2min30s. A pontuação só é '
              'salva quando o cronômetro terminar.',
          children: [
            Semantics(
              liveRegion: _treinoEmCurso,
              label: 'Tempo restante: $minuto minutos e $segundo segundos',
              child: Text(
                '$minuto:$segundo',
                textAlign: TextAlign.center,
                style: Tipo.numero.copyWith(
                  fontSize: 56,
                  color: MistakeMapDesign.primary,
                ),
              ),
            ),
            if (_treinoEmCurso) ...[
              const Text(
                'O cronômetro continua rodando. Se cancelar, esta tentativa '
                'não será registrada.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              BotaoEscola('Cancelar treino', onPressed: _cancelarTreino),
            ] else if (_treinoConcluido) ...[
              const SizedBox(height: 8),
              InfoLabel(
                label: 'Pontuação obtida',
                child: TextBox(
                  controller: _notaTreino,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  placeholder: 'Ex.: 265',
                  enabled: !_salvando,
                ),
              ),
              const SizedBox(height: 12),
              InfoLabel(
                label: 'Observações do treino',
                child: TextBox(
                  controller: _observacaoTreino,
                  minLines: 2,
                  maxLines: 4,
                  placeholder: 'O que funcionou ou precisa de ajuste?',
                  enabled: !_salvando,
                ),
              ),
              const SizedBox(height: 12),
              BotaoEscola(
                _salvando ? 'Salvando…' : 'Salvar resultado do treino',
                principal: true,
                onPressed: _salvando ? null : _salvarTreino,
              ),
            ] else
              BotaoEscola(
                'Iniciar treino de 2min30s',
                principal: true,
                onPressed: _iniciarTreino,
              ),
          ],
        ),
        CartaoEscola(
          titulo: 'Histórico de treinos',
          subtitulo:
              'Média: ${_valorOuTraco(dados.statistics.averageRunScore)} · '
              'Melhor: ${_valorOuTraco(dados.statistics.bestRunScore)}',
          children: [
            if (dados.runsTruncated)
              const Text(
                'Exibindo os 100 treinos mais recentes; os indicadores '
                'consideram todo o histórico.',
              ),
            if (dados.runs.isEmpty)
              const Text('Nenhum treino registrado ainda.')
            else
              for (final run in dados.runs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '${_dataHora(run.createdAt)} · '
                    '${_formatarNumero(run.score)} pontos · '
                    '${run.durationSeconds ~/ 60}min '
                    '${run.durationSeconds % 60}s'
                    '${run.notes.isEmpty ? '' : ' · ${run.notes}'}',
                  ),
                ),
          ],
        ),
      ],
    );
  }
}

class _CampoRobotica {
  const _CampoRobotica(
    this.chave,
    this.rotulo, {
    this.valor = '',
    this.maxLinhas = 1,
    this.obrigatorio = false,
    this.teclado,
  });

  final String chave;
  final String rotulo;
  final String valor;
  final int maxLinhas;
  final bool obrigatorio;
  final TextInputType? teclado;
}

Future<Map<String, String>?> _mostrarFormulario(
  BuildContext context, {
  required String titulo,
  required List<_CampoRobotica> campos,
  String? aviso,
}) => showDialog<Map<String, String>>(
  context: context,
  builder: (context) =>
      _FormularioRobotica(titulo: titulo, campos: campos, aviso: aviso),
);

class _FormularioRobotica extends StatefulWidget {
  const _FormularioRobotica({
    required this.titulo,
    required this.campos,
    this.aviso,
  });

  final String titulo;
  final List<_CampoRobotica> campos;
  final String? aviso;

  @override
  State<_FormularioRobotica> createState() => _FormularioRoboticaState();
}

class _FormularioRoboticaState extends State<_FormularioRobotica> {
  late final _controllers = {
    for (final campo in widget.campos)
      campo.chave: TextEditingController(text: campo.valor),
  };
  String? _erro;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _salvar() {
    final valores = {
      for (final campo in widget.campos)
        campo.chave: _controllers[campo.chave]!.text.trim(),
    };
    if (widget.campos.any(
      (campo) => campo.obrigatorio && valores[campo.chave]!.isEmpty,
    )) {
      setState(() => _erro = 'Preencha os campos obrigatórios.');
      return;
    }
    Navigator.of(context).pop(valores);
  }

  @override
  Widget build(BuildContext context) => ContentDialog(
    title: Text(widget.titulo),
    content: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 520,
        maxHeight: MediaQuery.sizeOf(context).height * .65,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.aviso != null) ...[
              Text(widget.aviso!),
              const SizedBox(height: 16),
            ],
            for (final campo in widget.campos)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: InfoLabel(
                  label: '${campo.rotulo}${campo.obrigatorio ? ' *' : ''}',
                  child: TextBox(
                    controller: _controllers[campo.chave],
                    minLines: campo.maxLinhas > 1 ? campo.maxLinhas : 1,
                    maxLines: campo.maxLinhas,
                    keyboardType: campo.teclado,
                  ),
                ),
              ),
            if (_erro != null) AvisoEscola(_erro!),
          ],
        ),
      ),
    ),
    actions: [
      MistakeMapButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      MistakeMapFilledButton(onPressed: _salvar, child: const Text('Salvar')),
    ],
  );
}

class _EditorEvento extends StatefulWidget {
  const _EditorEvento({required this.evento, required this.competicaoPadrao});

  final RoboticsEvent? evento;
  final String competicaoPadrao;

  @override
  State<_EditorEvento> createState() => _EditorEventoState();
}

class _EditorEventoState extends State<_EditorEvento> {
  late final _titulo = TextEditingController(text: widget.evento?.title ?? '');
  late final _resumo = TextEditingController(
    text: widget.evento?.summary ?? '',
  );
  late final _detalhes = TextEditingController(
    text: widget.evento?.details ?? '',
  );
  late final _inicio = TextEditingController(
    text: formatarDataHoraRobotica(
      widget.evento?.startsAt.toLocal() ?? DateTime.now(),
    ),
  );
  late final _fim = TextEditingController(
    text: formatarDataHoraRobotica(
      widget.evento?.endsAt.toLocal() ??
          DateTime.now().add(const Duration(hours: 1)),
    ),
  );
  late final _local = TextEditingController(
    text: widget.evento?.location ?? '',
  );
  late String _tipo = widget.evento?.kind ?? 'meeting';
  late String _competicao =
      widget.evento?.competition ?? widget.competicaoPadrao;
  late bool _cancelado = widget.evento?.cancelled ?? false;
  String? _erro;

  @override
  void dispose() {
    _titulo.dispose();
    _resumo.dispose();
    _detalhes.dispose();
    _inicio.dispose();
    _fim.dispose();
    _local.dispose();
    super.dispose();
  }

  void _salvar() {
    final inicio = lerDataHoraRobotica(_inicio.text);
    final fim = lerDataHoraRobotica(_fim.text);
    if (_titulo.text.trim().isEmpty || inicio == null || fim == null) {
      setState(
        () => _erro =
            'Informe o título e horários válidos no formato DD/MM/AAAA HH:MM.',
      );
      return;
    }
    if (!fim.isAfter(inicio)) {
      setState(() => _erro = 'O término deve ocorrer depois do início.');
      return;
    }
    if (_tipo == 'competition' && _competicao.isEmpty) {
      setState(() => _erro = 'Escolha a competição.');
      return;
    }
    Navigator.of(context).pop<RoboticaJson>({
      'kind': _tipo,
      'title': _titulo.text.trim(),
      'summary': _resumo.text.trim(),
      'details': _detalhes.text.trim(),
      'starts_at': inicio.toUtc().toIso8601String(),
      'ends_at': fim.toUtc().toIso8601String(),
      'location': _local.text.trim(),
      'competition': _tipo == 'competition' ? _competicao : null,
      'cancelled': _cancelado,
    });
  }

  @override
  Widget build(BuildContext context) => ContentDialog(
    title: Text(widget.evento == null ? 'Nova atividade' : 'Editar atividade'),
    content: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 540,
        maxHeight: MediaQuery.sizeOf(context).height * .72,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InfoLabel(
              label: 'Tipo de atividade',
              child: ComboBox<String>(
                isExpanded: true,
                value: _tipo,
                items: const [
                  ComboBoxItem(value: 'meeting', child: Text('Encontro')),
                  ComboBoxItem(value: 'mentoring', child: Text('Mentoria')),
                  ComboBoxItem(value: 'event', child: Text('Evento')),
                  ComboBoxItem(value: 'competition', child: Text('Competição')),
                  ComboBoxItem(value: 'other', child: Text('Outro')),
                ],
                onChanged: (value) =>
                    setState(() => _tipo = value ?? 'meeting'),
              ),
            ),
            if (_tipo == 'competition') ...[
              const SizedBox(height: 12),
              InfoLabel(
                label: 'Competição',
                child: ComboBox<String>(
                  isExpanded: true,
                  value: competicoes.containsKey(_competicao)
                      ? _competicao
                      : 'outra',
                  items: [
                    for (final competicao in competicoes.entries)
                      ComboBoxItem(
                        value: competicao.key,
                        child: Text(competicao.value),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _competicao = value ?? 'outra'),
                ),
              ),
            ],
            const SizedBox(height: 12),
            _campo('Título *', _titulo),
            _campo('Resumo', _resumo, maxLinhas: 2),
            _campo('Detalhes', _detalhes, maxLinhas: 4),
            _campo(
              'Início (DD/MM/AAAA HH:MM) *',
              _inicio,
              hint: '15/03/2027 09:00',
            ),
            _campo(
              'Término (DD/MM/AAAA HH:MM) *',
              _fim,
              hint: '15/03/2027 11:00',
            ),
            _campo('Local', _local),
            if (widget.evento != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Checkbox(
                  checked: _cancelado,
                  onChanged: (value) =>
                      setState(() => _cancelado = value == true),
                  content: const Text('Marcar atividade como cancelada'),
                ),
              ),
            if (_erro != null) AvisoEscola(_erro!),
          ],
        ),
      ),
    ),
    actions: [
      MistakeMapButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      MistakeMapFilledButton(onPressed: _salvar, child: const Text('Salvar')),
    ],
  );

  Widget _campo(
    String rotulo,
    TextEditingController controller, {
    int maxLinhas = 1,
    String? hint,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: InfoLabel(
      label: rotulo,
      child: TextBox(
        controller: controller,
        placeholder: hint,
        minLines: maxLinhas > 1 ? maxLinhas : 1,
        maxLines: maxLinhas,
      ),
    ),
  );
}

class _GraficoBarras extends CustomPainter {
  const _GraficoBarras({required this.valores, required this.maximo});

  final List<double> valores;
  final double maximo;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()
      ..color = MistakeMapDesign.border
      ..strokeWidth = 1;
    for (var linha = 0; linha <= 4; linha++) {
      final y = size.height * linha / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), base);
    }
    final largura = size.width / (valores.length * 1.7);
    final espacamento =
        (size.width - largura * valores.length) / (valores.length + 1);
    final tinta = Paint()..color = MistakeMapDesign.azureInk;
    for (var i = 0; i < valores.length; i++) {
      final altura = size.height * (valores[i].clamp(0, maximo) / maximo);
      final esquerda = espacamento + i * (largura + espacamento);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(esquerda, size.height - altura, largura, altura),
          const Radius.circular(5),
        ),
        tinta,
      );
    }
  }

  @override
  bool shouldRepaint(_GraficoBarras oldDelegate) =>
      oldDelegate.valores != valores || oldDelegate.maximo != maximo;
}

bool _mesmoDia(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _mesNome(DateTime data) {
  const meses = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];
  return '${meses[data.month - 1]} ${data.year}';
}

String _dataHora(DateTime data) {
  final local = data.toLocal();
  return '${local.day.toString().padLeft(2, '0')}/'
      '${local.month.toString().padLeft(2, '0')}/${local.year} '
      '${_hora(local)}';
}

String _hora(DateTime data) =>
    '${data.hour.toString().padLeft(2, '0')}:'
    '${data.minute.toString().padLeft(2, '0')}';

String _formatarNumero(double valor) => valor == valor.roundToDouble()
    ? valor.toStringAsFixed(0)
    : valor.toStringAsFixed(1);

String _valorOuTraco(double? valor) =>
    valor == null ? '—' : _formatarNumero(valor);
