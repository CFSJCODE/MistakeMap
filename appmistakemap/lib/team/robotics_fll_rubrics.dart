class RoboticsFllRubricCriterion {
  const RoboticsFllRubricCriterion({required this.area, required this.name});

  final String area;
  final String name;

  String get storageLabel => '$area · $name';
}

class RoboticsFllRubricGroup {
  const RoboticsFllRubricGroup({required this.name, required this.criteria});

  final String name;
  final List<RoboticsFllRubricCriterion> criteria;
}

const roboticsFllRubricGroups = <RoboticsFllRubricGroup>[
  RoboticsFllRubricGroup(
    name: 'Desafio do Robô',
    criteria: [
      RoboticsFllRubricCriterion(
        area: 'Desafio do Robô',
        name: 'Execução das missões',
      ),
      RoboticsFllRubricCriterion(
        area: 'Desafio do Robô',
        name: 'Estratégia e confiabilidade',
      ),
    ],
  ),
  RoboticsFllRubricGroup(
    name: 'Core Values',
    criteria: [
      RoboticsFllRubricCriterion(area: 'Core Values', name: 'Descoberta'),
      RoboticsFllRubricCriterion(area: 'Core Values', name: 'Inovação'),
      RoboticsFllRubricCriterion(area: 'Core Values', name: 'Impacto'),
      RoboticsFllRubricCriterion(area: 'Core Values', name: 'Inclusão'),
      RoboticsFllRubricCriterion(
        area: 'Core Values',
        name: 'Trabalho em equipe',
      ),
      RoboticsFllRubricCriterion(area: 'Core Values', name: 'Diversão'),
    ],
  ),
  RoboticsFllRubricGroup(
    name: 'Projeto de Inovação',
    criteria: [
      RoboticsFllRubricCriterion(
        area: 'Projeto de Inovação',
        name: 'Identificação',
      ),
      RoboticsFllRubricCriterion(area: 'Projeto de Inovação', name: 'Projeto'),
      RoboticsFllRubricCriterion(area: 'Projeto de Inovação', name: 'Criação'),
      RoboticsFllRubricCriterion(area: 'Projeto de Inovação', name: 'Iteração'),
      RoboticsFllRubricCriterion(
        area: 'Projeto de Inovação',
        name: 'Comunicação',
      ),
    ],
  ),
  RoboticsFllRubricGroup(
    name: 'Design do Robô',
    criteria: [
      RoboticsFllRubricCriterion(area: 'Design do Robô', name: 'Identificação'),
      RoboticsFllRubricCriterion(area: 'Design do Robô', name: 'Projeto'),
      RoboticsFllRubricCriterion(area: 'Design do Robô', name: 'Criação'),
      RoboticsFllRubricCriterion(area: 'Design do Robô', name: 'Iteração'),
      RoboticsFllRubricCriterion(area: 'Design do Robô', name: 'Comunicação'),
    ],
  ),
];

bool isValidRoboticsFllLevel(double? score) =>
    score != null &&
    score.isFinite &&
    score >= 1 &&
    score <= 4 &&
    score == score.roundToDouble();
