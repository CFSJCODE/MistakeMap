import 'package:appmistakemap/theme/expandable_panel.dart';
import 'package:appmistakemap/theme/glass_surface.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => FluentApp(home: ScaffoldPage(content: child));

void main() {
  testWidgets('Começa fechado e some o corpo', (tester) async {
    await tester.pumpWidget(
      _app(
        const ExpandablePanel(title: Text('Pergunta'), body: Text('Resposta')),
      ),
    );
    expect(find.text('Pergunta'), findsOneWidget);
    expect(find.text('Resposta'), findsNothing);
  });

  testWidgets('Toque revela o corpo e gira a seta', (tester) async {
    await tester.pumpWidget(
      _app(
        const ExpandablePanel(title: Text('Pergunta'), body: Text('Resposta')),
      ),
    );
    final expandedFlag = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.expanded == true,
    );
    expect(expandedFlag, findsNothing);
    await tester.tap(find.text('Pergunta'));
    await tester.pumpAndSettle();
    expect(find.text('Resposta'), findsOneWidget);
    expect(expandedFlag, findsOneWidget);
  });

  testWidgets('initiallyExpanded começa aberto e onExpansionChanged avisa', (
    tester,
  ) async {
    final events = <bool>[];
    await tester.pumpWidget(
      _app(
        ExpandablePanel(
          title: const Text('Pergunta'),
          body: const Text('Resposta'),
          initiallyExpanded: true,
          onExpansionChanged: events.add,
        ),
      ),
    );
    expect(find.text('Resposta'), findsOneWidget);
    await tester.tap(find.text('Pergunta'));
    await tester.pumpAndSettle();
    expect(find.text('Resposta'), findsNothing);
    expect(events, [false]);
  });

  testWidgets('card usa GlassSurface; linha simples não', (tester) async {
    await tester.pumpWidget(
      _app(
        const Column(
          children: [
            ExpandablePanel(title: Text('Linha'), body: Text('Corpo')),
            ExpandablePanel(
              title: Text('Cartão'),
              body: Text('Corpo'),
              card: true,
            ),
          ],
        ),
      ),
    );
    expect(find.byType(GlassSurface), findsOneWidget);
  });

  testWidgets('Respeita movimento reduzido sem lançar exceção', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: _app(
          const ExpandablePanel(
            title: Text('Pergunta'),
            body: Text('Resposta'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pergunta'));
    await tester.pumpAndSettle();
    expect(find.text('Resposta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
