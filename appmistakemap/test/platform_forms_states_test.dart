import 'package:appmistakemap/platform/platform_forms.dart';
import 'package:appmistakemap/platform/platform_repository.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _render(WidgetTester tester, Widget page) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(800, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(FluentApp(home: page));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'material sem autorização mostra o aviso compartilhado, não um texto '
    'solto',
    (tester) async {
      await _render(
        tester,
        Builder(
          builder: (context) => Button(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => PlatformFormDialog(
                title: 'Material',
                fields: const [PlatformField('title', 'Título')],
                requireRights: true,
                onSave: (_) async {},
              ),
            ),
            child: const Text('Abrir'),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextBox), 'Minha apostila');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();

      expect(find.text('Vamos tentar de novo'), findsOneWidget);
      expect(
        find.text('Confirme que você pode usar este material.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'lista para a turma sem questões no catálogo mostra o estado vazio',
    (tester) async {
      await _render(
        tester,
        PlatformAssignmentDialog(
          repository: _NoopRepository(),
          classId: 'class-1',
          catalog: const [],
        ),
      );

      expect(
        find.text(
          'Nenhuma questão encontrada. Volte à Biblioteca e ajuste a busca.',
        ),
        findsOneWidget,
      );
    },
  );
}

class _NoopRepository extends PlatformRepository {
  @override
  Future<PlatformData> execute(
    String action, [
    PlatformData input = const {},
  ]) async => {};
}
