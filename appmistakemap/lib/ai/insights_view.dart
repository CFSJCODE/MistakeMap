import '../theme/esqueleto.dart';

import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart' show WindowsIcons;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../layout/conta.dart' show BotaoConta;
import '../theme/aparencia_dialogo.dart' show BotaoAparencia;
import '../theme/botao_redondo.dart';
import '../theme/design_tokens.dart';
import '../theme/glass_surface.dart';
import '../theme/motion.dart';
import 'analysis_models.dart';
import 'analysis_repository.dart';
import 'material_control_styles.dart';
import 'exercise_submission_view.dart';
import 'force_layout.dart';
import 'study_material.dart';
import 'study_material_view.dart';

/// O que os atalhos de fora do Mapa podem pedir a ele.
enum ErrorMapRequest { analysis, study }

/// Liga a aba do Mapa aos atalhos da navegação (botão de analisar, Estudar,
/// passos do Início). Um pedido feito antes de o Mapa existir espera por ele.
class ErrorMapController {
  _ErrorMapViewState? _view;
  ErrorMapRequest? _pending;
  final ValueNotifier<bool> studyOpen = ValueNotifier(false);

  /// Volta à raiz do Mapa (fechando correções, Estudar e folhas abertas) e
  /// atende o pedido. Pedir Estudar com o Estudar já aberto só o mostra.
  void request(ErrorMapRequest request) {
    final view = _view;
    if (view == null || !view.mounted) {
      _pending = request;
      return;
    }
    view._handle(request);
  }

  /// Atualiza o mapa sem trocar o conteúdo pelo indicador de carregamento.
  void refresh() => _view?._reload();
}

class ErrorMapView extends StatefulWidget {
  final String userId;
  final AnalysisRepository repository;
  final VoidCallback? onClose;
  const ErrorMapView({
    super.key,
    required this.userId,
    required this.repository,
    this.onClose,
    this.startWithAnalysis = false,
    this.startWithStudy = false,
    this.studyRepository,
    this.controller,
    this.showAnalysisButton = true,
  });

  /// Nome da rota do Estudar, para os atalhos reconhecerem que ele já está
  /// aberto.
  static const studyRoute = 'mapa/estudar';

  /// Atalhos de fora da página (aba do Mapa na navegação principal).
  final ErrorMapController? controller;

  /// O botão flutuante de analisar. Na aba, a navegação já tem a ação
  /// principal, então ele sairia repetido na mesma tela.
  final bool showAnalysisButton;

  /// Abre direto o Estudar (atalho do Início e da navegação) assim que as
  /// matérias chegam; voltar dele leva ao mapa.
  final bool startWithStudy;

  /// Material de estudo (resumo, cartões e quiz). Sem ele, a página usa o
  /// cliente Supabase do repositório de análise, quando houver.
  final StudyMaterialRepository? studyRepository;

  /// Abre a página já com o formulário de análise expandido.
  final bool startWithAnalysis;

  @override
  State<ErrorMapView> createState() => _ErrorMapViewState();
}

class _ErrorMapViewState extends State<ErrorMapView> {
  late final StudyMaterialRepository? _study =
      widget.studyRepository ??
      switch (widget.repository) {
        final SupabaseAnalysisRepository supabase =>
          SupabaseStudyMaterialRepository(supabase.client),
        _ => null,
      };

  List<AttemptRecord> _attempts = [];
  bool _loading = true;
  String? _error;
  String? _subject;
  int _days = 0;
  int _view = 2;
  int _request = 0;
  final _analysis = ExpansibleController();
  final _analysisKey = GlobalKey();
  late bool _startAnalysis;
  late bool _analysisOpen;

  // Estudar pedido antes de as tentativas chegarem: abre quando chegarem.
  late bool _studyPending;

  // Botão flutuante e atalho do Início: abre o painel e rola até ele.
  void _openAnalysis() {
    if (!_analysis.isExpanded) _analysis.expand();
    // Rola depois da animação de abrir: antes dela a página ainda não tem a
    // altura do formulário e o painel ficaria cortado no rodapé.
    Future<void>.delayed(const Duration(milliseconds: 250), () {
      final target = _analysisKey.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        duration: MediaQuery.disableAnimationsOf(target)
            ? Duration.zero
            : const Duration(milliseconds: 300),
      );
    });
  }

  void _handle(ErrorMapRequest request) {
    final page = ModalRoute.of(context);
    var studyOpen = false;
    Navigator.of(context).popUntil((route) {
      if (request == ErrorMapRequest.study &&
          route.settings.name == ErrorMapView.studyRoute) {
        studyOpen = true;
        return true;
      }
      return route == page || route.isFirst;
    });
    if (studyOpen) return;
    // Um pedido novo substitui o anterior: só um deles pode abrir algo depois.
    _studyPending = false;
    switch (request) {
      case ErrorMapRequest.analysis:
        _openAnalysis();
      case ErrorMapRequest.study:
        if (_loading && _attempts.isEmpty) {
          _studyPending = true;
        } else {
          _openStudy({for (final a in _attempts) a.subjectId: a.subjectName});
        }
    }
  }

  @override
  void initState() {
    super.initState();
    final controller = widget.controller;
    final pending = controller?._pending;
    controller?._pending = null;
    controller?._view = this;
    _startAnalysis =
        widget.startWithAnalysis || pending == ErrorMapRequest.analysis;
    _analysisOpen = _startAnalysis;
    _studyPending = false;
    analysisChanges.addListener(_reload);
    _reload();
    if (widget.startWithStudy || pending == ErrorMapRequest.study) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handle(ErrorMapRequest.study);
      });
    }
  }

  @override
  void dispose() {
    if (widget.controller?._view == this) widget.controller!._view = null;
    analysisChanges.removeListener(_reload);
    _analysis.dispose();
    super.dispose();
  }

  // Mapa e análise na mesma página: o formulário de envio fica num painel
  // recolhível acima do mapa, aberto quando ainda não há tentativas.
  Widget _analysisSection() => Card(
    key: _analysisKey,
    margin: EdgeInsets.zero,
    color: mapSurface,
    elevation: 0,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: MistakeMapDesign.border),
    ),
    child: ExpansionTile(
      controller: _analysis,
      initiallyExpanded: _startAnalysis,
      onExpansionChanged: (open) => setState(() => _analysisOpen = open),
      // O formulário guarda o que já foi digitado ao recolher o painel.
      maintainState: true,
      leading: Icon(WindowsIcons.lightbulb, color: mapTitleBlue),
      title: Text(
        'Analisar com a IA',
        style: TextStyle(color: mapTitleBlue, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        'Registre uma tentativa; a correção entra neste mapa.',
        style: TextStyle(color: mapContentBlue),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        ExerciseSubmissionView(
          userId: widget.userId,
          repository: widget.repository,
          embedded: true,
        ),
      ],
    ),
  );

  Future<void> _reload() async {
    final request = ++_request;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final result = await widget.repository.loadAttempts(widget.userId);
      if (mounted && request == _request) {
        setState(() {
          _attempts = result;
          _loading = false;
        });
        // Sem tentativas o mapa não tem o que mostrar: começa pela análise.
        if (result.isEmpty && !_analysis.isExpanded) _analysis.expand();
        if (_startAnalysis && request == 1) _openAnalysis();
        if (_studyPending) {
          _studyPending = false;
          _openStudy({for (final a in result) a.subjectId: a.subjectName});
        }
      }
    } catch (error) {
      if (mounted && request == _request) {
        final openStudy = _studyPending;
        _studyPending = false;
        setState(() {
          _error = friendlyFailure(error);
          _loading = false;
        });
        if (openStudy) {
          _openStudy({for (final a in _attempts) a.subjectId: a.subjectName});
        }
      }
    }
  }

  Future<void> _detail(AttemptRecord attempt) async {
    await Navigator.push(
      context,
      MistakeMapPageRoute<void>(
        context: context,
        builder: (_) => AttemptDetailView(
          userId: widget.userId,
          attemptId: attempt.id,
          repository: widget.repository,
          initialAttempt: attempt,
        ),
      ),
    );
    if (mounted) await _reload();
  }

  void _evidence(String label, List<AttemptRecord> attempts) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .7,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '$label · ${_qtd(attempts.length, 'tentativa', 'tentativas')}',
                  style: Tipo.tituloSecao.copyWith(color: mapTitleBlue),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: attempts.length,
                  itemBuilder: (_, index) => AttemptTile(
                    attempt: attempts[index],
                    onTap: () {
                      Navigator.pop(ctx);
                      _detail(attempts[index]);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Estudar reúne resumo, cartões, quiz e a rodada de exercícios corrigidos
  /// pela IA; abre na matéria filtrada no mapa.
  Future<void> _openStudy(Map<String, String> subjects) async {
    final study = _study;
    widget.controller?.studyOpen.value = true;
    await Navigator.push(
      context,
      MistakeMapPageRoute<void>(
        context: context,
        settings: const RouteSettings(name: ErrorMapView.studyRoute),
        builder: (_) => study == null
            ? PracticeView(
                userId: widget.userId,
                repository: widget.repository,
                subjects: subjects,
              )
            : StudyMaterialView(
                repository: study,
                subjects: subjects,
                initialSubjectId: _subject,
                practiceBuilder: (subject) => PracticeView(
                  userId: widget.userId,
                  repository: widget.repository,
                  subjects: subjects,
                  initialSubjectId: subject,
                ),
              ),
      ),
    );
    widget.controller?.studyOpen.value = false;
  }

  @override
  Widget build(BuildContext context) {
    final subjectNames = <String, String>{
      for (final a in _attempts) a.subjectId: a.subjectName,
    };
    final cutoff = DateTime.now().subtract(Duration(days: _days));
    final filtered = _attempts.where(
      (a) =>
          (_subject == null || a.subjectId == _subject) &&
          (_days == 0 || !a.attemptedAt.isBefore(cutoff)),
    );
    final insights = ErrorInsights.fromAttempts(filtered);
    return AuroraScaffold(
      appBar: AppBar(
        title: const Text('Mapa de erros'),
        foregroundColor: mapTitleBlue,
        leading: widget.onClose == null
            ? null
            : voltarDaBarra(context, onPressed: widget.onClose),
        actions: [
          BotaoRedondo(
            icone: WindowsIcons.refresh,
            dica: 'Atualizar mapa',
            tamanho: 40,
            onPressed: _loading ? null : _reload,
          ),
          // Claro/escuro na mesma posição das outras abas.
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 4),
            child: BotaoAparencia(tamanho: 40),
          ),
          // Troca de perfil, aparência e sair, como nas outras abas.
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 4, end: 8),
            child: BotaoConta(tamanho: 40),
          ),
        ],
      ),
      floatingActionButton: _analysisOpen || !widget.showAnalysisButton
          ? null
          : FloatingActionButton.extended(
              onPressed: _openAnalysis,
              backgroundColor: MistakeMapDesign.accent,
              foregroundColor: MistakeMapDesign.abyss,
              icon: const Icon(WindowsIcons.lightbulb),
              label: const Text('Analisar exercício'),
            ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _reload,
          // Coluna, não ListView: uma lista preguiçosa descartaria o
          // formulário de análise ao rolar para o mapa.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Ao atualizar, o mapa já carregado fica na tela: filtros e
                // rolagem não se perdem ao voltar à aba.
                if (_loading && _attempts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: EsqueletoLista(),
                  )
                else if (_error != null)
                  RetryMessage(message: _error!, retry: _reload)
                else if (_attempts.isEmpty) ...[
                  const SizedBox(height: 48),
                  Icon(
                    WindowsIcons.relationship,
                    size: 64,
                    color: MistakeMapDesign.violetInk,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Seu mapa ainda está vazio',
                    textAlign: TextAlign.center,
                    style: Tipo.tituloPagina.copyWith(color: mapTitleBlue),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Analise um exercício abaixo para identificar suas fragilidades conceituais.',
                    textAlign: TextAlign.center,
                    style: Tipo.corpo.copyWith(color: mapContentBlue),
                  ),
                ] else ...[
                  // O Mapa é o diagnóstico; treinar fica no Estudar e as
                  // regras do aluno, no Caderno. O convite para estudar vem
                  // depois do diagnóstico, como próximo passo.
                  Text(
                    'Diagnóstico dos seus erros: o que se repete, em quais '
                    'matérias e em quais conceitos.',
                    key: Key('map-role'),
                    style: Tipo.corpo,
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _subject ?? '',
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(12),
                    dropdownColor: mapSurface,
                    menuMaxHeight: (MediaQuery.sizeOf(context).height * .5)
                        .clamp(160.0, 360.0),
                    decoration: const InputDecoration(labelText: 'Matéria'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Todas as matérias'),
                      ),
                      ...subjectNames.entries.map(
                        (s) => DropdownMenuItem(
                          value: s.key,
                          child: Text(s.value, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => _subject = value == '' ? null : value),
                  ),
                  const SizedBox(height: 16),
                  _Segmentos<int>(
                    key: const Key('map-period'),
                    rotulo: 'Período',
                    valor: _days,
                    opcoes: const [(0, 'Tudo'), (30, '30 dias'), (7, '7 dias')],
                    onChanged: (v) => setState(() => _days = v),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${_qtd(insights.analyzedCount, 'análise', 'análises')} · '
                    '${_qtd(insights.errorsCount, 'tentativa', 'tentativas')} '
                    'com erros sugeridos pela IA',
                    style: Tipo.tituloComponente,
                  ),
                  const SizedBox(height: Espaco.xxs),
                  Text(
                    'As frequências contam tentativas distintas. As classificações são sugestões da IA; toque para conferir os exercícios.',
                    style: Tipo.secundario,
                  ),
                  const SizedBox(height: Espaco.md),
                  _Segmentos<int>(
                    key: const Key('map-view'),
                    rotulo: 'Visualização',
                    valor: _view,
                    opcoes: const [
                      (2, 'Conexões'),
                      (0, 'Gráficos'),
                      (1, 'Nuvem'),
                      (3, 'Tentativas'),
                    ],
                    onChanged: (v) => setState(() => _view = v),
                  ),
                  const SizedBox(height: 24),
                  if (insights.attempts.isEmpty)
                    const Text('Nenhuma tentativa neste período.')
                  else if (_view == 3)
                    ...insights.attempts.map(
                      (a) => AttemptTile(attempt: a, onTap: () => _detail(a)),
                    )
                  else if (insights.categories.isEmpty) ...[
                    Text(
                      insights.analyzedCount == 0
                          ? 'As análises ainda não estão disponíveis. Abra uma tentativa para analisar ou tentar novamente.'
                          : 'Nenhum erro foi identificado nas análises deste período.',
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: () => setState(() => _view = 3),
                      child: const Text('Ver tentativas'),
                    ),
                  ] else if (_view == 0) ...[
                    const SectionLabel('Tipos de erro'),
                    FrequencyBars(
                      values: insights.categories,
                      onTap: (count) => _evidence(
                        count.label,
                        insights.evidence(count.attemptIds),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const SectionLabel('Matérias'),
                    FrequencyBars(
                      values: insights.subjects,
                      onTap: (count) => _evidence(
                        count.label,
                        insights.evidence(count.attemptIds),
                      ),
                    ),
                  ] else if (_view == 1) ...[
                    const SectionLabel('Conceitos com erros'),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: insights.concepts
                          .map(
                            (count) => TextButton(
                              onPressed: () => _evidence(
                                count.label,
                                insights.evidence(count.attemptIds),
                              ),
                              child: Text(
                                '${count.label} (${count.count})',
                                style: TextStyle(
                                  fontSize: insights.cloudFontSize(count.count),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ] else ...[
                    const SectionLabel('Grafo de erros'),
                    const Text(
                      'Nós maiores representam mais tentativas com erros. As linhas ligam ocorrências na mesma tentativa; toque em um nó para ver os exercícios.',
                    ),
                    const SizedBox(height: 16),
                    ConceptGraph(
                      insights: insights,
                      onNode: (node) => _evidence(
                        node.label,
                        insights.evidence(node.attemptIds),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Arraste e amplie para explorar. As conexões não indicam pré-requisitos.',
                    ),
                  ],
                  const SizedBox(height: 24),
                  _StudyCallout(
                    onStudy: () => _openStudy(subjectNames),
                    subjectName: subjectNames[_subject],
                    topConcept: insights.concepts.firstOrNull?.label,
                  ),
                ],
                const SizedBox(height: 24),
                // A análise fica fora do carregamento do mapa: recarregar
                // depois de uma correção não descarta o formulário.
                _analysisSection(),
                // Espaço para o botão flutuante não cobrir o fim da página.
                const SizedBox(height: 72),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fim do diagnóstico: o próximo passo é treinar no Estudar o que o mapa
/// apontou.
class _StudyCallout extends StatelessWidget {
  final VoidCallback onStudy;
  final String? subjectName;
  final String? topConcept;
  const _StudyCallout({
    required this.onStudy,
    this.subjectName,
    this.topConcept,
  });

  @override
  Widget build(BuildContext context) {
    final texto = [
      if (topConcept != null) 'O que mais se repete: $topConcept.',
      subjectName == null
          ? 'No Estudar você treina isso com resumo, cartões, '
                'quiz e exercícios novos.'
          : 'No Estudar você treina $subjectName com resumo, '
                'cartões, quiz e exercícios novos.',
    ].join(' ');
    final botao = FilledButton(
      key: const Key('open-study-material'),
      onPressed: onStudy,
      child: const Text('Estudar'),
    );
    return Card(
      key: const Key('map-study-callout'),
      color: mapSurface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        // Em tela estreita o botão desce para baixo do texto: lado a lado,
        // o texto ficava espremido numa coluna de uma palavra por linha.
        child: LayoutBuilder(
          builder: (context, limites) {
            final largo =
                limites.maxWidth / MediaQuery.textScalerOf(context).scale(1) >=
                480;
            final cabecalho = Row(
              spacing: 12,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  WindowsIcons.library,
                  size: 28,
                  color: MistakeMapDesign.violetInk,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        'Próximo passo: treinar',
                        style: Tipo.tituloComponente.copyWith(
                          color: mapTitleBlue,
                        ),
                      ),
                      Text(texto),
                    ],
                  ),
                ),
              ],
            );
            if (largo) {
              return Row(
                spacing: 16,
                children: [
                  Expanded(child: cabecalho),
                  botao,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [cabecalho, botao],
            );
          },
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(text, style: Tipo.tituloSecao.copyWith(color: mapTitleBlue)),
  );
}

class FrequencyBars extends StatelessWidget {
  final List<InsightCount> values;
  final ValueChanged<InsightCount> onTap;
  const FrequencyBars({super.key, required this.values, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final highest = values.fold<int>(1, (n, e) => math.max(n, e.count));
    return Column(
      children: values
          .map(
            (value) => TextButton(
              style:
                  MistakeMapMaterialControls.button(
                    context,
                    background: Colors.transparent,
                    quiet: true,
                  ).copyWith(
                    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                    textStyle: const WidgetStatePropertyAll(
                      TextStyle(fontSize: 14),
                    ),
                  ),
              onPressed: () => onTap(value),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Semantics(
                  button: true,
                  label:
                      '${value.label}: ${value.count} tentativas. Ver evidências.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(value.label)),
                          Text('${value.count}'),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Barra no violeta da IA: a frequência é uma leitura
                      // do Mapa, e o rótulo ao lado já traz o número.
                      GradientBar(
                        value: value.count / highest,
                        height: 12,
                        semanticsLabel: value.label,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

class ConceptGraph extends StatefulWidget {
  final ErrorInsights insights;
  final ValueChanged<GraphNode> onNode;
  const ConceptGraph({super.key, required this.insights, required this.onNode});

  @override
  State<ConceptGraph> createState() => _ConceptGraphState();
}

class _ConceptGraphState extends State<ConceptGraph> {
  final _transform = TransformationController();
  Size? _viewport;
  double? _canvasSize;
  double? _nodeHeight;
  ForceLayout? _fittedLayout;

  /// Enquadra os nós (não o quadro inteiro, que sobra em volta do grafo) e
  /// não encolhe abaixo de [_escalaLegivel]: num grafo grande os rótulos
  /// viravam pontos ilegíveis num canto. O restante se vê arrastando.
  static const _escalaLegivel = .45;

  void _fit(Size viewport, double canvasSize) {
    final points = _layout?.points.values ?? const <Offset>[];
    var area = Offset.zero & Size(canvasSize, canvasSize);
    if (points.isNotEmpty) {
      var minX = double.infinity, minY = double.infinity;
      var maxX = -double.infinity, maxY = -double.infinity;
      for (final p in points) {
        minX = math.min(minX, p.dx);
        minY = math.min(minY, p.dy);
        maxX = math.max(maxX, p.dx);
        maxY = math.max(maxY, p.dy);
      }
      // Caixa do nó: 120 de largura, círculo acima e rótulo abaixo do centro.
      area = Rect.fromLTRB(
        minX - 72,
        minY - 42,
        maxX + 72,
        maxY + (_nodeHeight ?? 88) - 18,
      );
    }
    final scale = math
        .min(viewport.width / area.width, viewport.height / area.height)
        .clamp(_escalaLegivel, 1.0);
    final x = viewport.width / 2 - area.center.dx * scale;
    final y = viewport.height / 2 - area.center.dy * scale;
    _transform.value = Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(scale, scale, scale, 1);
  }

  // O layout de força custa O(n²) por passo e o Mapa recria ErrorInsights a
  // cada build: o cache usa uma assinatura dos nós e arestas, não a
  // identidade do objeto, e só recalcula quando o grafo ou a altura do
  // rótulo (texto ampliado) mudam.
  String? _layoutKey;
  ForceLayout? _layout;

  ForceLayout _layoutFor(ErrorInsights insights, double nodeHeight) {
    final key = StringBuffer('$nodeHeight');
    for (final node in insights.nodes) {
      key.write('\u0001${node.id}\u0002${node.kind}\u0002${node.label}');
    }
    for (final edge in insights.edges) {
      key.write(
        '\u0003${edge.from}\u0002${edge.to}\u0002${edge.attemptIds.length}',
      );
    }
    final signature = key.toString();
    if (_layout == null || _layoutKey != signature) {
      _layoutKey = signature;
      _layout = computeForceLayout(
        insights.nodes,
        insights.edges,
        nodeBox: Size(120, nodeHeight),
      );
    }
    return _layout!;
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insights = widget.insights;
    final maxCount = insights.nodes.fold<int>(
      1,
      (m, n) => math.max(m, n.attemptIds.length),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, 420);
        final labelScale = MediaQuery.textScalerOf(context).scale(12) / 12;
        final nodeHeight = 56.0 + 32.0 * math.max(1.0, labelScale);
        final layout = _layoutFor(insights, nodeHeight);
        _nodeHeight = nodeHeight;
        final points = layout.points;
        final canvasSize = layout.canvasSize;
        if (_viewport != viewport ||
            _canvasSize != canvasSize ||
            !identical(_fittedLayout, layout)) {
          _viewport = viewport;
          _canvasSize = canvasSize;
          _fittedLayout = layout;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                _viewport == viewport &&
                _canvasSize == canvasSize &&
                identical(_fittedLayout, layout)) {
              _fit(viewport, canvasSize);
            }
          });
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final entry in [
                  ('Matéria', MistakeMapDesign.aquaInk),
                  ('Conceito', MistakeMapDesign.violetInk),
                  ('Tipo de erro', MistakeMapDesign.azureInk),
                ])
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(WindowsIcons.circle_fill, size: 12, color: entry.$2),
                      const SizedBox(width: 6),
                      Text(
                        entry.$1,
                        style: Tipo.legenda.copyWith(color: mapContentBlue),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: viewport.height,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ColoredBox(
                  color: MistakeMapDesign.raised.withValues(alpha: .72),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: InteractiveViewer(
                          transformationController: _transform,
                          constrained: false,
                          minScale: .0001,
                          maxScale: 4,
                          boundaryMargin: EdgeInsets.all(canvasSize),
                          child: SizedBox(
                            width: canvasSize,
                            height: canvasSize,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _GraphPainter(
                                      points,
                                      insights.edges,
                                    ),
                                  ),
                                ),
                                for (final node in insights.nodes)
                                  Positioned(
                                    left: points[node.id]!.dx - 60,
                                    top: points[node.id]!.dy - 30,
                                    width: 120,
                                    height: nodeHeight,
                                    child: _GraphNodeButton(
                                      node: node,
                                      maxCount: maxCount,
                                      onTap: () => widget.onNode(node),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 8,
                        top: 8,
                        child: IconButton.filledTonal(
                          tooltip: 'Reajustar grafo',
                          onPressed: () => _fit(viewport, canvasSize),
                          icon: const Icon(WindowsIcons.fit_page),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GraphNodeButton extends StatelessWidget {
  const _GraphNodeButton({
    required this.node,
    required this.maxCount,
    required this.onTap,
  });
  final GraphNode node;
  final int maxCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = switch (node.kind) {
      'Matéria' => MistakeMapDesign.aquaInk,
      'Conceito' => MistakeMapDesign.violetInk,
      _ => MistakeMapDesign.azureInk,
    };
    final diameter = 16.0 + 32 * math.sqrt(node.attemptIds.length / maxCount);
    return Tooltip(
      message:
          '${node.kind}: ${node.label}. ${node.attemptIds.length} tentativa(s)',
      child: Semantics(
        button: true,
        label:
            '${node.kind}: ${node.label}, ${node.attemptIds.length} tentativa(s) com erros',
        child: InkWell(
          key: ValueKey('graph-node-${node.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: Center(
                  child: Container(
                    key: ValueKey('graph-marker-${node.id}'),
                    width: diameter,
                    height: diameter,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color.withValues(alpha: .85),
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: .25),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Text(
                node.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Tipo.legenda.copyWith(
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  color: mapTitleBlue,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  final Map<String, Offset> points;
  final List<GraphEdge> edges;
  _GraphPainter(this.points, this.edges);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = mapContentBlue.withValues(alpha: .35);
    for (final edge in edges) {
      final from = points[edge.from];
      final to = points[edge.to];
      if (from != null && to != null) {
        paint.strokeWidth = 1 + math.min(4, edge.attemptIds.length).toDouble();
        canvas.drawLine(from, to, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) =>
      old.points != points || old.edges != edges;
}

class AttemptTile extends StatelessWidget {
  final AttemptRecord attempt;
  final VoidCallback onTap;
  const AttemptTile({super.key, required this.attempt, required this.onTap});
  @override
  Widget build(BuildContext context) => Card(
    color: MistakeMapDesign.raised,
    child: TextButton(
      style: MistakeMapMaterialControls.button(
        context,
        background: MistakeMapDesign.raised,
        radius: 12,
        border: BorderSide.none,
      ).copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.zero)),
      onPressed: onTap,
      child: ListTile(
        title: Text(
          attempt.prompt,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text('${attempt.subjectName} · ${attempt.statusLabel}'),
        trailing: const Icon(WindowsIcons.chevron_right),
      ),
    ),
  );
}

class RetryMessage extends StatelessWidget {
  final String message;
  final VoidCallback retry;
  const RetryMessage({super.key, required this.message, required this.retry});
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(message, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: retry,
            icon: const Icon(WindowsIcons.refresh),
            label: const Text('Tentar novamente'),
          ),
        ],
      ),
    ),
  );
}

class AttemptDetailView extends StatefulWidget {
  final String userId;
  final String attemptId;
  final AnalysisRepository repository;
  final AttemptRecord? initialAttempt;
  const AttemptDetailView({
    super.key,
    required this.userId,
    required this.attemptId,
    required this.repository,
    this.initialAttempt,
  });
  @override
  State<AttemptDetailView> createState() => _AttemptDetailViewState();
}

class _AttemptDetailViewState extends State<AttemptDetailView> {
  AttemptRecord? _attempt;
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _attempt = widget.initialAttempt;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final attempts = await widget.repository.loadAttempts(widget.userId);
      final matches = attempts.where((a) => a.id == widget.attemptId);
      if (!mounted) return;
      setState(() {
        _attempt = matches.isEmpty ? null : matches.first;
        if (_attempt == null) _error = 'Esta tentativa não está disponível.';
      });
    } catch (error) {
      if (mounted) setState(() => _error = friendlyFailure(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _analyze() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.analyze(widget.attemptId);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _error = friendlyFailure(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resumeUpload() async {
    if (_busy) return;
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 2048,
      );
      if (image == null || !mounted) return;
      setState(() {
        _busy = true;
        _error = null;
      });
      await widget.repository.uploadImage(
        widget.attemptId,
        image.name,
        await image.readAsBytes(),
      );
      await widget.repository.analyze(widget.attemptId);
      if (mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _error = friendlyFailure(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final attempt = _attempt;
    final analysis = attempt?.analysis;
    return AuroraScaffold(
      appBar: AppBar(
        title: const Text('Correção e evidências'),
        foregroundColor: mapTitleBlue,
        leading: voltarDaBarra(context),
        actions: [
          BotaoRedondo(
            icone: WindowsIcons.refresh,
            dica: 'Atualizar tentativa',
            tamanho: 40,
            onPressed: _busy ? null : _load,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) ...[
              const SizedBox(height: 16),
              ErrorNotice(_error!),
              const SizedBox(height: 16),
            ],
            if (attempt != null) ...[
              Text(
                '${attempt.subjectName} · ${attempt.statusLabel}',
                style: TextStyle(color: mapContentBlue),
              ),
              const SizedBox(height: 24),
              const SectionLabel('Enunciado'),
              SelectableText(attempt.prompt),
              const SizedBox(height: 24),
              const SectionLabel('Sua resposta'),
              SelectableText(attempt.answer),
              const SizedBox(height: 24),
              if (analysis == null) ...[
                const Text('A correção ainda não está disponível.'),
                const SizedBox(height: 16),
                if (attempt.status == 'uploading') ...[
                  const Text(
                    'O envio da foto ainda não terminou. Selecione novamente a foto desta tentativa.',
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _resumeUpload,
                    icon: const Icon(WindowsIcons.photo_collection),
                    label: const Text('Reenviar foto e analisar'),
                  ),
                ] else if (attempt.status == 'dead_letter' ||
                    attempt.status == 'cancelled')
                  const Text(
                    'Esta tentativa foi encerrada. Registre uma nova tentativa para continuar.',
                  )
                else
                  ElevatedButton.icon(
                    onPressed: _busy ? null : _analyze,
                    icon: const Icon(WindowsIcons.processing),
                    label: const Text('Analisar tentativa'),
                  ),
              ] else ...[
                Text(
                  analysis.isCorrect == null
                      ? 'A IA precisa de revisão dos dados fornecidos.'
                      : analysis.isCorrect!
                      ? 'A IA considerou sua resposta correta.'
                      : 'A IA identificou pontos a corrigir.',
                  style: Tipo.tituloSecao.copyWith(color: mapTitleBlue),
                ),
                const SizedBox(height: 16),
                if (analysis.correctAnswer.isNotEmpty) ...[
                  const SectionLabel('Resposta sugerida'),
                  SelectableText(analysis.correctAnswer),
                  const SizedBox(height: 24),
                ],
                const SectionLabel('Explicação'),
                SelectableText(analysis.explanation),
                if (analysis.transcribedPrompt.isNotEmpty ||
                    analysis.transcribedAnswer.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  ExpansionTile(
                    title: const Text('Conferir transcrição da foto'),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SelectableText(
                          'Enunciado: ${analysis.transcribedPrompt}\n\nResposta: ${analysis.transcribedAnswer}',
                        ),
                      ),
                    ],
                  ),
                ],
                for (final error in analysis.errors) ...[
                  const SizedBox(height: 16),
                  Card(
                    color: MistakeMapDesign.raised,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${error.label} · ${error.concept}',
                            style: Tipo.tituloSecao.copyWith(
                              color: mapContentBlue,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SelectableText(error.evidence),
                          const SizedBox(height: 8),
                          Text(
                            'Confiança declarada pela IA: ${(error.confidence * 100).round()}%',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                const Text(
                  'Esta análise é uma sugestão da IA. Ela pode conter erros; confira os passos e o enunciado.',
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => Navigator.push(
                          context,
                          MistakeMapPageRoute<void>(
                            context: context,
                            builder: (_) => PracticeView(
                              userId: widget.userId,
                              repository: widget.repository,
                              subjects: {
                                attempt.subjectId: attempt.subjectName,
                              },
                            ),
                          ),
                        ),
                  icon: const Icon(WindowsIcons.education),
                  label: const Text('Gerar exercícios para praticar'),
                ),
              ],
            ] else if (!_busy)
              OutlinedButton(onPressed: _load, child: const Text('Atualizar')),
          ],
        ),
      ),
    );
  }
}

class PracticeView extends StatefulWidget {
  final String userId;
  final AnalysisRepository repository;
  final Map<String, String> subjects;
  const PracticeView({
    super.key,
    required this.userId,
    required this.repository,
    required this.subjects,
    this.initialSubjectId,
  });

  /// Matéria já escolhida ao abrir (por exemplo, a filtrada no mapa).
  final String? initialSubjectId;
  @override
  State<PracticeView> createState() => _PracticeViewState();
}

class _PracticeViewState extends State<PracticeView> {
  String? _subject;
  String? _category;
  int _count = 5;
  bool _busy = false;
  String? _error;
  List<PracticeExercise> _exercises = [];

  /// The last generated batch, answered one question at a time.
  List<PracticeExercise> _roundExercises = [];
  List<PracticeRoundEntry> _roundEntries = [];
  bool _roundStarted = false;
  bool _roundBusy = false;

  bool get _roundActive =>
      _roundStarted && _roundEntries.length < _roundExercises.length;
  bool get _roundComplete =>
      _roundExercises.isNotEmpty &&
      _roundEntries.length == _roundExercises.length;

  @override
  void initState() {
    super.initState();
    _subject = widget.subjects.containsKey(widget.initialSubjectId)
        ? widget.initialSubjectId
        : widget.subjects.keys.firstOrNull;
    _loadExisting();
  }

  Future<void> _loadExisting() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final existing = await widget.repository.loadPractice(widget.userId);
      if (mounted) setState(() => _exercises = existing);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyFailure(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generate() async {
    if (_subject == null || _busy || _roundBusy || _roundActive) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.repository.generatePractice(
        _subject!,
        widget.subjects[_subject]!,
        _count,
        category: _category,
      );
      if (!mounted) return;
      if (result.isEmpty) {
        setState(
          () => _error = 'Nenhum exercício foi gerado. Tente novamente.',
        );
        return;
      }
      setState(() {
        _exercises = [...result, ..._exercises];
        _roundExercises = result;
        _roundEntries = [];
        _roundStarted = false;
      });
    } catch (error) {
      if (mounted) setState(() => _error = friendlyFailure(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Opens the answer form; resolves to the analysed attempt's ID, or null
  /// when the student left without an analysis (back button, offline queue).
  Future<String?> _openExercise(PracticeExercise exercise) =>
      Navigator.of(context).push<String>(
        MistakeMapPageRoute<String>(
          context: context,
          builder: (_) => ExerciseSubmissionView(
            userId: widget.userId,
            repository: widget.repository,
            practice: exercise,
          ),
        ),
      );

  Future<void> _answerRoundQuestion() async {
    if (_roundBusy || !_roundActive) return;
    final exercise = _roundExercises[_roundEntries.length];
    setState(() {
      _roundBusy = true;
      _error = null;
    });
    try {
      final attemptId = await _openExercise(exercise);
      if (attemptId == null || !mounted) return;
      final attempts = await widget.repository.loadAttempts(widget.userId);
      final attempt = attempts
          .where((item) => item.id == attemptId && item.analysis != null)
          .firstOrNull;
      if (!mounted) return;
      setState(() {
        if (attempt == null) {
          _error =
              'Não foi possível confirmar a análise desta resposta. '
              'A rodada continua nesta questão.';
        } else {
          _roundEntries = [
            ..._roundEntries,
            PracticeRoundEntry(exercise: exercise, attempt: attempt),
          ];
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = friendlyFailure(error));
    } finally {
      if (mounted) setState(() => _roundBusy = false);
    }
  }

  Widget _roundMetric(String label, int count, double? percentage) =>
      MaterialMetric(
        label: label,
        value: '$count',
        detail: percentage == null ? '—' : '${percentage.toStringAsFixed(0)}%',
      );

  Widget _roundCard({
    required Key key,
    required String title,
    required List<Widget> children,
  }) => Card(
    key: key,
    color: mapSurface,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(title, style: Tipo.tituloSecao.copyWith(color: mapTitleBlue)),
          ...children,
        ],
      ),
    ),
  );

  Widget _roundSetupCard() => _roundCard(
    key: const Key('practice-round-setup'),
    title: 'Rodada pronta',
    children: [
      Text(
        '${_roundExercises.length} exercícios. As métricas serão calculadas '
        'depois da análise de cada resposta.',
      ),
      ElevatedButton.icon(
        key: const Key('practice-round-start'),
        onPressed: _busy ? null : () => setState(() => _roundStarted = true),
        icon: const Icon(WindowsIcons.play),
        label: const Text('Iniciar rodada'),
      ),
    ],
  );

  Widget _roundProgressCard() {
    final answered = _roundEntries.length;
    final exercise = _roundExercises[answered];
    return _roundCard(
      key: const Key('practice-round-progress'),
      title: 'Questão ${answered + 1} de ${_roundExercises.length}',
      children: [
        LinearProgressIndicator(value: answered / _roundExercises.length),
        Text(
          exercise.focusConcept.isEmpty
              ? exercise.prompt
              : '${exercise.focusConcept}\n\n${exercise.prompt}',
          style: Tipo.corpo,
        ),
        ElevatedButton.icon(
          key: const Key('practice-round-resolve'),
          onPressed: _roundBusy ? null : _answerRoundQuestion,
          icon: const Icon(WindowsIcons.edit),
          label: Text(_roundBusy ? 'Analisando resposta…' : 'Responder'),
        ),
      ],
    );
  }

  Widget _roundSummaryCard() {
    final summary = PracticeRoundSummary(_roundEntries);
    final missed = summary.mostMissedConcepts;
    return _roundCard(
      key: const Key('practice-round-summary'),
      title: 'Resumo da rodada',
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 12,
          children: [
            _roundMetric(
              'Acertos',
              summary.correctCount,
              summary.correctPercentage,
            ),
            _roundMetric(
              'Erros',
              summary.incorrectCount,
              summary.incorrectPercentage,
            ),
            _roundMetric('Inconclusivas', summary.inconclusiveCount, null),
          ],
        ),
        Text(
          summary.assessedCount == 0
              ? 'A IA não conseguiu classificar respostas nesta rodada; '
                    'não há percentual de acerto calculável.'
              : 'Percentuais calculados sobre ${summary.assessedCount} '
                    'resposta(s) classificadas. Inconclusivas ficam fora do cálculo.',
        ),
        Text(
          'Assuntos mais errados',
          style: TextStyle(fontWeight: FontWeight.w600, color: mapTitleBlue),
        ),
        if (missed.isEmpty)
          const Text('Nenhum assunto incorreto foi identificado nesta rodada.')
        else
          for (final concept in missed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(WindowsIcons.cloud),
              title: Text(concept.label),
              trailing: Text('${concept.count} questão(ões)'),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final controlsDisabled = _busy || _roundBusy || _roundActive;

    return AuroraScaffold(
      appBar: AppBar(
        title: const Text('Praticar meus erros'),
        foregroundColor: mapTitleBlue,
        leading: voltarDaBarra(context),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'A IA cria exercícios a partir dos conceitos que você mais errou, '
              'e mais recentemente, nesta matéria. Sem histórico, ela começa '
              'com questões diagnósticas.',
              style: Tipo.corpo,
            ),
            const SizedBox(height: Espaco.xxs),
            Text(
              'Conceitos que você voltou a acertar perdem prioridade, e '
              'respostas antigas ainda sem análise são avaliadas antes.',
              style: Tipo.secundario,
            ),
            const SizedBox(height: Espaco.md),
            DropdownButtonFormField<String>(
              initialValue: _subject,
              isExpanded: true,
              borderRadius: BorderRadius.circular(12),
              dropdownColor: mapSurface,
              menuMaxHeight: (MediaQuery.sizeOf(context).height * .5).clamp(
                160.0,
                360.0,
              ),
              decoration: const InputDecoration(labelText: 'Matéria'),
              items: widget.subjects.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: controlsDisabled
                  ? null
                  : (value) => setState(() => _subject = value),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const Key('practice-category'),
              initialValue: _category ?? '',
              isExpanded: true,
              borderRadius: BorderRadius.circular(12),
              dropdownColor: mapSurface,
              decoration: const InputDecoration(
                labelText: 'Tipo de erro para reforçar',
              ),
              items: [
                const DropdownMenuItem(
                  key: Key('practice-category-all'),
                  value: '',
                  child: Text('Todos os tipos'),
                ),
                for (final entry in categoryLabels.entries)
                  DropdownMenuItem(
                    key: Key('practice-category-${entry.key}'),
                    value: entry.key,
                    child: Text(entry.value, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: controlsDisabled
                  ? null
                  : (value) => setState(
                      () => _category = value == null || value.isEmpty
                          ? null
                          : value,
                    ),
            ),
            const SizedBox(height: Espaco.md),
            _Segmentos<int>(
              key: const Key('practice-count'),
              rotulo: 'Quantos exercícios',
              valor: _count,
              opcoes: const [(3, '3'), (4, '4'), (5, '5')],
              onChanged: controlsDisabled
                  ? null
                  : (v) => setState(() => _count = v),
            ),
            const SizedBox(height: Espaco.md),
            ElevatedButton.icon(
              onPressed: controlsDisabled || _subject == null
                  ? null
                  : _generate,
              icon: const Icon(WindowsIcons.lightbulb),
              label: Text(
                _busy
                    ? 'Preparando exercícios…'
                    : _roundComplete
                    ? 'Gerar nova rodada'
                    : 'Gerar exercícios',
              ),
            ),
            if (_busy || _roundBusy) const LinearProgressIndicator(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: ErrorNotice(_error!),
              ),
            if (_roundExercises.firstOrNull?.subjectId == _subject)
              if (!_roundStarted)
                _roundSetupCard()
              else if (_roundActive)
                _roundProgressCard()
              else
                _roundSummaryCard(),
            for (var index = 0; index < _exercises.length; index++)
              if (_exercises[index].subjectId == _subject)
                Card(
                  color: MistakeMapDesign.raised,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Exercício ${index + 1}${_exercises[index].focusConcept.isEmpty ? '' : ' · ${_exercises[index].focusConcept}'}',
                          style: Tipo.tituloSecao.copyWith(color: mapTitleBlue),
                        ),
                        const SizedBox(height: 8),
                        Text(_exercises[index].prompt),
                        const SizedBox(height: 16),
                        OutlinedButton(
                          onPressed: controlsDisabled
                              ? null
                              : () => _openExercise(_exercises[index]),
                          child: const Text('Resolver'),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// "1 análise", "3 análises": sem o "(s)" nos textos para o aluno.
String _qtd(int n, String um, String varios) => '$n ${n == 1 ? um : varios}';

/// Escolha única em segmentos (a versão Material do `GlassSegmented`):
/// uma linha só, de largura inteira, rótulo acima e o escolhido no acento da
/// IA. Quando os segmentos não cabem (tela estreita ou fonte ampliada), volta
/// às pílulas que quebram linha, para nenhum rótulo ser cortado.
class _Segmentos<T> extends StatelessWidget {
  const _Segmentos({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.opcoes,
    required this.onChanged,
  });

  final String rotulo;
  final T valor;
  final List<(T, String)> opcoes;
  final ValueChanged<T>? onChanged;

  static const _estilo = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final mudar = onChanged;
    final escala = MediaQuery.textScalerOf(context);
    double largura(String texto) {
      final pintor = TextPainter(
        text: TextSpan(text: texto, style: _estilo),
        textDirection: TextDirection.ltr,
        textScaler: escala,
        maxLines: 1,
      )..layout();
      final w = pintor.width;
      pintor.dispose();
      return w;
    }

    final maior = opcoes.map((o) => largura(o.$2)).fold(0.0, math.max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(rotulo, style: Tipo.legenda),
        const SizedBox(height: Espaco.xxs),
        LayoutBuilder(
          builder: (context, limites) {
            // Segmentos têm a mesma largura; o respiro (padding e borda) não
            // encolhe, só o rótulo. Um só fator para todos, até 90%; abaixo
            // disso, pílulas.
            final porSegmento = limites.maxWidth / opcoes.length - 28;
            final fator = maior == 0 ? 1.0 : math.min(1.0, porSegmento / maior);
            final cabe = fator >= .9;
            if (!cabe) {
              return Wrap(
                spacing: Espaco.xs,
                runSpacing: Espaco.xs,
                children: [
                  for (final (v, texto) in opcoes)
                    ChoiceChip(
                      label: Text(texto),
                      selected: v == valor,
                      onSelected: mudar == null ? null : (_) => mudar(v),
                    ),
                ],
              );
            }
            return SizedBox(
              width: double.infinity,
              child: SegmentedButton<T>(
                showSelectedIcon: false,
                segments: [
                  for (final (v, texto) in opcoes)
                    ButtonSegment<T>(
                      value: v,
                      label: Text(
                        texto,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(fontSize: 14 * fator),
                      ),
                    ),
                ],
                selected: {valor},
                onSelectionChanged: mudar == null
                    ? null
                    : (escolha) => mudar(escolha.first),
              ),
            );
          },
        ),
      ],
    );
  }
}
