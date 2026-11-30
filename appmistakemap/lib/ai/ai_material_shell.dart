import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'analysis_repository.dart';
import 'exercise_submission_view.dart';
import 'insights_view.dart';
import '../theme/design_tokens.dart';
import 'material_control_styles.dart';

/// O Mapa de erros como aba da navegação principal: a barra e o trilho
/// continuam à vista, e correções e Estudar abrem dentro da aba, com estado
/// preservado ao trocar de aba.
///
/// Usa um [Navigator] simples em vez de um MaterialApp: um segundo
/// WidgetsApp também recebe o Voltar do sistema e desempilharia a aba
/// escondida quando o aluno está no Início. O Voltar chega aqui pela
/// navegação principal, por [navigatorKey].
class ErrorMapTab extends StatefulWidget {
  const ErrorMapTab({
    super.key,
    required this.userId,
    required this.repository,
    required this.controller,
    required this.navigatorKey,
  });

  final String userId;
  final AnalysisRepository repository;
  final ErrorMapController controller;
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  State<ErrorMapTab> createState() => _ErrorMapTabState();
}

class _ErrorMapTabState extends State<ErrorMapTab> {
  final _heroes = MaterialApp.createMaterialHeroController();

  @override
  void dispose() {
    _heroes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: AiMaterialShell._theme(context),
    child: ScrollConfiguration(
      behavior: const MaterialScrollBehavior(),
      child: ScaffoldMessenger(
        child: HeroControllerScope(
          controller: _heroes,
          // Quem informa ao sistema se o app trata o Voltar é a navegação
          // principal; a pilha da aba não pode desmentir.
          child: NotificationListener<NavigationNotification>(
            onNotification: (_) => true,
            child: Navigator(
              key: widget.navigatorKey,
              onGenerateRoute: (settings) => MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => ErrorMapView(
                  userId: widget.userId,
                  repository: widget.repository,
                  controller: widget.controller,
                  // A ação principal está na barra e nos trilhos em toda
                  // largura; o botão flutuante sairia repetido.
                  showAnalysisButton: false,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Hosts the new analysis flow within the existing Fluent navigation.
class AiMaterialShell extends StatefulWidget {
  final String userId;
  final AnalysisRepository repository;
  final bool showMap;
  final VoidCallback onClose;

  const AiMaterialShell({
    super.key,
    required this.userId,
    required this.repository,
    required this.showMap,
    required this.onClose,
    this.attemptId,
    this.startWithAnalysis = false,
    this.startWithStudy = false,
  });

  /// Abre o Mapa e, por cima dele, o Estudar.
  final bool startWithStudy;

  /// Abre o Mapa com o painel de análise expandido (atalho do Início).
  final bool startWithAnalysis;

  /// Opens straight on the correction of this attempt (from the exercise list).
  final String? attemptId;

  @override
  State<AiMaterialShell> createState() => _AiMaterialShellState();

  static ThemeData _theme(BuildContext context) {
    // Glifo sobre a tinta de um acento: branco no claro, escuro no escuro
    // (lá as tintas são claras).
    final sobreTinta = MistakeMapDesign.escuro
        ? MistakeMapDesign.onAccent
        : MistakeMapDesign.white;
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: MistakeMapDesign.fieldBorder),
    );
    final inputTheme = InputDecorationTheme(
      filled: true,
      fillColor: MistakeMapDesign.raised,
      hoverColor: MistakeMapDesign.deep.withValues(alpha: .02),
      contentPadding: const EdgeInsets.all(16),
      border: inputBorder,
      enabledBorder: inputBorder,
      disabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: MistakeMapDesign.aquaInk, width: 2),
      ),
      errorBorder: inputBorder.copyWith(
        borderSide: BorderSide(color: MistakeMapDesign.bad),
      ),
      labelStyle: TextStyle(color: MistakeMapDesign.steel),
      floatingLabelStyle: TextStyle(color: MistakeMapDesign.aquaInk),
      hintStyle: TextStyle(color: MistakeMapDesign.disabledInk),
      errorStyle: TextStyle(color: MistakeMapDesign.bad),
    );
    final menuShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: MistakeMapDesign.border),
    );
    final menuStyle = MenuStyle(
      backgroundColor: WidgetStatePropertyAll(MistakeMapDesign.raised),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      shadowColor: WidgetStatePropertyAll(
        MistakeMapDesign.deep.withValues(alpha: .16),
      ),
      elevation: const WidgetStatePropertyAll(3),
      padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
      shape: WidgetStatePropertyAll(menuShape),
    );

    // Mesma família de letra em todos os textos da casca (barra, cápsulas e
    // segmentos), em vez de estilos soltos sem família.
    final letra = Typography.blackMountainView.labelLarge!;
    return ThemeData(
      useMaterial3: true,
      // Sem a onda do Material: como no Fluent, o toque só muda a cor.
      splashFactory: NoSplash.splashFactory,
      // Mesma barra de rolagem do resto do app: colada na borda direita,
      // sempre visível, mais grossa sob o ponteiro.
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: const WidgetStatePropertyAll(true),
        thickness: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.hovered) ? 10 : 6,
        ),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.dragged) ||
                  states.contains(WidgetState.hovered)
              ? MistakeMapDesign.steel
              : MistakeMapDesign.steel.withAlpha(0x8C),
        ),
        radius: const Radius.circular(100),
        crossAxisMargin: 1,
        mainAxisMargin: 4,
      ),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      colorScheme:
          (MistakeMapDesign.escuro ? ColorScheme.dark : ColorScheme.light)(
            primary: MistakeMapDesign.aquaInk,
            onPrimary: sobreTinta,
            // Mesmo tom de MistakeMapDesign.tint(aqua): acento a 20% sobre a
            // superfície, mas como Color sólida (ColorScheme não aceita
            // gradiente). raised já muda com o tema, então a mesma conta
            // serve nas duas aparências.
            primaryContainer: Color.alphaBlend(
              MistakeMapDesign.aqua.withAlpha(0x33),
              MistakeMapDesign.raised,
            ),
            onPrimaryContainer: MistakeMapDesign.abyss,
            secondary: MistakeMapDesign.violetInk,
            onSecondary: sobreTinta,
            // Mesmo tom de MistakeMapDesign.tint(violet) (ver nota acima).
            secondaryContainer: Color.alphaBlend(
              MistakeMapDesign.violet.withAlpha(0x33),
              MistakeMapDesign.raised,
            ),
            onSecondaryContainer: MistakeMapDesign.abyss,
            tertiary: MistakeMapDesign.azureInk,
            onTertiary: sobreTinta,
            error: MistakeMapDesign.bad,
            onError: sobreTinta,
            surface: MistakeMapDesign.raised,
            onSurface: MistakeMapDesign.deep,
            onSurfaceVariant: MistakeMapDesign.steel,
            surfaceContainerLowest: MistakeMapDesign.raised,
            surfaceContainerLow: MistakeMapDesign.well,
            surfaceContainer: MistakeMapDesign.well,
            surfaceContainerHigh: MistakeMapDesign.disabledFill,
            surfaceContainerHighest: MistakeMapDesign.pressed,
            outline: MistakeMapDesign.mist,
            outlineVariant: MistakeMapDesign.border,
            shadow: MistakeMapDesign.deep,
          ),
      scaffoldBackgroundColor: MistakeMapDesign.background,
      canvasColor: MistakeMapDesign.raised,
      cardColor: MistakeMapDesign.raised,
      dividerColor: MistakeMapDesign.hairline,
      hoverColor: MistakeMapDesign.deep.withValues(alpha: .03),
      focusColor: MistakeMapDesign.aqua.withValues(alpha: .2),
      textTheme: Typography.blackMountainView.apply(
        bodyColor: MistakeMapDesign.content,
        displayColor: MistakeMapDesign.strong,
      ),
      iconTheme: IconThemeData(color: MistakeMapDesign.steel),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: MistakeMapDesign.aquaInk,
        linearTrackColor: MistakeMapDesign.disabledFill,
        circularTrackColor: MistakeMapDesign.disabledFill,
      ),
      // Cartões em acrílico: branco quase opaco, borda clara e sombra suave.
      cardTheme: CardThemeData(
        color: MistakeMapDesign.pelicula(0xEB),
        surfaceTintColor: Colors.transparent,
        shadowColor: MistakeMapDesign.deep.withValues(alpha: .22),
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MistakeMapDesign.cardRadius),
          side: BorderSide(color: MistakeMapDesign.brilho(0xE6)),
        ),
      ),
      // Segmentos com a aparência do GlassSegmented do Fluent: cápsula
      // branca, borda clara e o escolhido no acento da IA.
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 44)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12),
          ),
          visualDensity: VisualDensity.standard,
          textStyle: WidgetStatePropertyAll(
            letra.copyWith(
              fontSize: Tipo.controle,
              fontWeight: FontWeight.w600,
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Color.alphaBlend(
                    MistakeMapDesign.violet.withValues(alpha: .22),
                    MistakeMapDesign.raised,
                  )
                : MistakeMapDesign.pelicula(0xD9),
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? MistakeMapDesign.disabledInk
                : states.contains(WidgetState.selected)
                ? MistakeMapDesign.violetInk
                : MistakeMapDesign.deep,
          ),
          side: WidgetStatePropertyAll(
            BorderSide(color: MistakeMapDesign.border),
          ),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
        ),
      ),
      // Abas de seção em cápsula: a selecionada acende no acento da IA.
      chipTheme: ChipThemeData(
        backgroundColor: MistakeMapDesign.pelicula(0xD9),
        selectedColor: Color.alphaBlend(
          MistakeMapDesign.violet.withValues(alpha: .22),
          MistakeMapDesign.raised,
        ),
        side: BorderSide(color: MistakeMapDesign.border),
        shape: const StadiumBorder(),
        labelStyle: letra.copyWith(
          color: MistakeMapDesign.deep,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: IconThemeData(color: MistakeMapDesign.violetInk),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        // As cápsulas do Fluent marcam a escolhida só pela cor.
        showCheckmark: false,
      ),
      appBarTheme: AppBarTheme(
        // Título no tamanho e no peso das barras Fluent.
        titleTextStyle: letra.copyWith(
          fontSize: Tipo.tituloBarra,
          fontWeight: FontWeight.w600,
          color: mapTitleBlue,
        ),
        backgroundColor: Colors.transparent,
        foregroundColor: MistakeMapDesign.strong,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        // Ícones escuros na barra de status, como nas páginas Fluent: a barra
        // transparente seria lida como fundo escuro e deixaria o relógio
        // branco sobre a luz Aurora e o trilho claro.
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        // Mesmo recuo de 12 px das barras Fluent: os botões não encostam na
        // borda da tela.
        actionsPadding: EdgeInsets.only(right: 12),
        leadingWidth: 68,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: _controlStyle(context, primary: true),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: _controlStyle(context, primary: true),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: _controlStyle(context),
      ),
      textButtonTheme: TextButtonThemeData(
        style: _controlStyle(context, quiet: true),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: _controlStyle(context).copyWith(
          padding: const WidgetStatePropertyAll(EdgeInsets.all(10)),
          minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        ),
      ),
      inputDecorationTheme: inputTheme,
      dropdownMenuTheme: DropdownMenuThemeData(
        inputDecorationTheme: inputTheme,
        menuStyle: menuStyle,
        textStyle: letra.copyWith(
          color: MistakeMapDesign.deep,
          fontSize: Tipo.controle,
        ),
        disabledColor: MistakeMapDesign.disabledInk,
      ),
      menuTheme: MenuThemeData(style: menuStyle),
      menuButtonTheme: MenuButtonThemeData(
        style: _controlStyle(context, quiet: true),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: MistakeMapDesign.raised,
        surfaceTintColor: Colors.transparent,
        shadowColor: MistakeMapDesign.deep.withValues(alpha: .16),
        elevation: 3,
        shape: menuShape,
        menuPadding: const EdgeInsets.all(8),
        position: PopupMenuPosition.under,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            color: states.contains(WidgetState.disabled)
                ? MistakeMapDesign.disabledInk
                : MistakeMapDesign.deep,
            fontSize: Tipo.controle,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  /// White raised controls with a visible aqua keyboard focus outline.
  /// Opaque fills keep the labels clear above the surrounding page content.
  static ButtonStyle _controlStyle(
    BuildContext context, {
    bool primary = false,
    bool quiet = false,
  }) => MistakeMapMaterialControls.button(
    context,
    background: primary
        ? MistakeMapDesign.accent
        : quiet
        ? Colors.transparent
        : MistakeMapDesign.raised,
    foreground: primary ? MistakeMapDesign.abyss : MistakeMapDesign.content,
    quiet: quiet,
  );
}

class _AiMaterialShellState extends State<AiMaterialShell> {
  // O MaterialApp interno tem Navigator próprio; a chave deixa o Voltar do
  // sistema desempilhar primeiro as telas internas em vez da rota do shell.
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final _closeAtBase = _CloseAtBase(() => widget.onClose());

  // Uma base invisível fica sempre por baixo da primeira tela. Assim o
  // Navigator interno sempre "pode voltar" e o Android entrega o Voltar ao
  // Flutter: sem ela, o MaterialApp interno avisava que não tratava o gesto e
  // o sistema fechava o aplicativo inteiro. Voltar até a base fecha o shell.
  List<Route<dynamic>> _initialRoutes(String _) => [
    _baseRoute(),
    MaterialPageRoute<void>(builder: (_) => _firstPage()),
  ];

  Route<void> _baseRoute() =>
      MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink());

  Widget _firstPage() {
    final attemptId = widget.attemptId;
    if (attemptId != null) {
      return AttemptDetailView(
        userId: widget.userId,
        attemptId: attemptId,
        repository: widget.repository,
      );
    }
    return widget.showMap
        ? ErrorMapView(
            userId: widget.userId,
            repository: widget.repository,
            onClose: widget.onClose,
            startWithAnalysis: widget.startWithAnalysis,
            startWithStudy: widget.startWithStudy,
          )
        : ExerciseSubmissionView(
            userId: widget.userId,
            repository: widget.repository,
            onClose: widget.onClose,
          );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // O WidgetsApp externo recebe o Voltar antes do interno; bloquear aqui
    // evita que o fluxo de IA inteiro seja fechado de uma vez.
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) return;
      // Desempilha uma tela interna; ao chegar à base o observer fecha o shell.
      _navigatorKey.currentState?.maybePop();
    },
    child: MaterialApp(
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AiMaterialShell._theme(context),
      navigatorObservers: [_closeAtBase],
      onGenerateInitialRoutes: _initialRoutes,
      onGenerateRoute: (_) => _baseRoute(),
    ),
  );
}

/// Closes the shell once only the invisible base route is left.
class _CloseAtBase extends NavigatorObserver {
  _CloseAtBase(this.onBase);

  final VoidCallback onBase;
  int _depth = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _depth++;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _depth--;
    if (_depth == 1) onBase();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _depth--;
}
