import 'package:appmistakemap/study/study_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sugestão aceita importância numeric vinda como texto do banco', () {
    final d = StudyDiagnostic.fromJson({
      'id': '4948abe4-7a66-7dbc-c0f2-b3bb91269bdb',
      'importance': '1.50',
    });
    expect(d.importance, 1.5);
    expect(
      StudyDiagnostic.fromJson({'id': 'x', 'importance': 2}).importance,
      2,
    );
    expect(StudyDiagnostic.fromJson({'id': 'x'}).importance, 1);
  });

  test('taxa de lembrança aceita número ou texto', () {
    expect(StudyProgress.fromJson({'recall_rate': '0.75'}).recallRate, .75);
    expect(StudyProgress.fromJson({'recall_rate': .5}).recallRate, .5);
    expect(StudyProgress.fromJson({}).recallRate, isNull);
  });
}
