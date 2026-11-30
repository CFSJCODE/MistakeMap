import 'package:appmistakemap/platform/platform_hub.dart';
import 'package:appmistakemap/platform/platform_repository.dart';
import 'package:appmistakemap/theme/esqueleto.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Repositório falso que carrega uma vez e, a partir da 2ª chamada de
/// 'overview', pode falhar sob comando — para exercer erro e nova tentativa
/// sem rede real.
class _FakePlatform extends PlatformRepository {
  bool overviewFails = false;
  PlatformData overview = {
    'goals': <PlatformData>[],
    'sessions': <PlatformData>[],
    'classes': <PlatformData>[],
    'materials': <PlatformData>[],
    'notes': <PlatformData>[],
    'assignments': <PlatformData>[],
    'entitlements': {
      'plan': 'free',
      'sessions_per_day': 10,
      'sessions_used_today': 0,
    },
  };
  List<PlatformData> catalog = const [];

  @override
  Future<PlatformData> execute(
    String action, [
    PlatformData input = const {},
  ]) async {
    if (action == 'overview') {
      if (overviewFails) {
        throw const PlatformFailure('falha de rede simulada');
      }
      return overview;
    }
    if (action == 'catalog') return {'exercises': catalog};
    return {'saved': true};
  }
}

Future<void> _render(WidgetTester tester, Widget page) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(800, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(FluentApp(home: page));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('erro ao carregar mostra aviso com nova tentativa, sem InfoBar '
      'solta', (tester) async {
    final repo = _FakePlatform()..overviewFails = true;
    await _render(tester, PlatformHubPage(userId: 'user', repository: repo));

    expect(find.text('Vamos tentar de novo'), findsOneWidget);
    expect(find.text('falha de rede simulada'), findsOneWidget);
    expect(find.widgetWithText(Button, 'Atualizar'), findsOneWidget);

    repo.overviewFails = false;
    await tester.tap(find.widgetWithText(Button, 'Atualizar'));
    await tester.pumpAndSettle();

    expect(find.text('Vamos tentar de novo'), findsNothing);
    expect(find.text('falha de rede simulada'), findsNothing);
  });

  testWidgets('carregando mostra o esqueleto da lista, não um texto solto', (
    tester,
  ) async {
    final repo = _FakePlatform();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      FluentApp(
        home: PlatformHubPage(userId: 'user', repository: repo),
      ),
    );

    expect(find.byType(EsqueletoLista), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('catálogo vazio mostra o estado vazio compartilhado', (
    tester,
  ) async {
    final repo = _FakePlatform()..catalog = const [];
    await _render(tester, PlatformHubPage(userId: 'user', repository: repo));

    expect(
      find.text('Nenhum exercício encontrado. Experimente outro termo.'),
      findsOneWidget,
    );
  });
}
