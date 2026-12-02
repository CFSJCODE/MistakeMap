import 'package:appmistakemap/team/robotics_fll_rubrics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('o atalho FLL separa áreas e mantém o nome completo do critério', () {
    expect(roboticsFllRubricGroups.map((group) => group.name), [
      'Desafio do Robô',
      'Core Values',
      'Projeto de Inovação',
      'Design do Robô',
    ]);
    expect(
      roboticsFllRubricGroups.last.criteria.first.storageLabel,
      'Design do Robô · Identificação',
    );
  });

  test('a rubrica FLL aceita apenas os níveis inteiros de 1 a 4', () {
    expect(isValidRoboticsFllLevel(1), isTrue);
    expect(isValidRoboticsFllLevel(4), isTrue);
    expect(isValidRoboticsFllLevel(0), isFalse);
    expect(isValidRoboticsFllLevel(4.1), isFalse);
    expect(isValidRoboticsFllLevel(2.5), isFalse);
    expect(isValidRoboticsFllLevel(double.nan), isFalse);
  });
}
