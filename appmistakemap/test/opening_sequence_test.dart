import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:appmistakemap/theme/opening_sequence.dart';

void main() {
  testWidgets('mounts the app immediately, but blocks input until handoff', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      FluentApp(
        home: OpeningSequence(
          child: Center(
            child: Button(
              onPressed: () => taps++,
              child: const Text('Ação do app'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Ação do app'), findsOneWidget);
    expect(find.text('Pular abertura'), findsOneWidget);
    await tester.tap(find.text('Ação do app'), warnIfMissed: false);
    expect(taps, 0);

    await tester.pump(const Duration(milliseconds: 1250));
    expect(find.byType(ClipPath), findsWidgets);
    await tester.tap(find.text('Ação do app'), warnIfMissed: false);
    expect(taps, 0);

    await tester.tap(find.text('Pular abertura'));
    await tester.pump();
    expect(find.text('Pular abertura'), findsNothing);
    await tester.tap(find.text('Ação do app'));
    expect(taps, 1);
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('finishes once and does not replay on a parent rebuild', (
    tester,
  ) async {
    await tester.pumpWidget(
      const FluentApp(
        home: OpeningSequence(
          title: 'MistakeMap Equipe',
          child: Center(child: Text('Primeira tela')),
        ),
      ),
    );

    expect(find.text('MistakeMap Equipe'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1700));
    await tester.pump();
    expect(find.text('Pular abertura'), findsNothing);
    expect(find.text('Primeira tela'), findsOneWidget);

    await tester.pumpWidget(
      const FluentApp(
        home: OpeningSequence(child: Center(child: Text('Outra tela'))),
      ),
    );
    expect(find.text('Outra tela'), findsOneWidget);
    expect(find.text('Pular abertura'), findsNothing);
  });

  testWidgets('skips motion when the system disables animations', (
    tester,
  ) async {
    await tester.pumpWidget(
      const FluentApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: OpeningSequence(child: Center(child: Text('Pronto'))),
        ),
      ),
    );

    expect(find.text('Pronto'), findsOneWidget);
    expect(find.text('Pular abertura'), findsNothing);
  });
}
