import 'package:appmistakemap/team/robotics_team_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'o treino é sempre de 150 segundos e o contador não sai do intervalo',
    () {
      expect(duracaoTreinoRobotico, const Duration(minutes: 2, seconds: 30));
      expect(segundosRestantesTreinoRobotico(Duration.zero), 150);
      expect(segundosRestantesTreinoRobotico(const Duration(seconds: 89)), 61);
      expect(segundosRestantesTreinoRobotico(const Duration(seconds: 150)), 0);
      expect(segundosRestantesTreinoRobotico(const Duration(minutes: 3)), 0);
    },
  );

  test('data e hora do calendário rejeitam datas inválidas', () {
    expect(
      lerDataHoraRobotica('15/03/2027 09:30'),
      DateTime(2027, 3, 15, 9, 30),
    );
    expect(lerDataHoraRobotica('31/02/2027 09:30'), isNull);
    expect(lerDataHoraRobotica('15/03/2027 24:00'), isNull);
    expect(lerDataHoraRobotica('2027-03-15T09:30'), isNull);
  });

  test('dashboard lê pontuações normalizadas e perfis sem dados pessoais', () {
    final dashboard = RoboticsTeamDashboard.fromJson({
      'team': {'id': 'team-1', 'name': 'Aurora', 'competition': 'fll'},
      'manager': true,
      'member': false,
      'profile': {'robot_name': 'Lumi', 'season': '2027'},
      'members': [
        {
          'team_role': 'programacao',
          'display_name': 'Ari',
          'interests': 'Sensores',
          'skills': 'Python',
          'learning_goal': 'Visão computacional',
          'is_me': false,
        },
      ],
      'events': [
        {
          'id': 'event-1',
          'kind': 'competition',
          'title': 'Regional',
          'starts_at': '2027-03-15T12:00:00Z',
          'ends_at': '2027-03-15T14:00:00Z',
          'scores': [
            {'criterion': 'Design', 'score': 18, 'max_score': 20, 'notes': ''},
          ],
          'score_total': 18,
          'score_maximum': 20,
          'score_percent': 90,
        },
      ],
      'runs': [],
      'statistics': {
        'competition_events': 1,
        'scored_events': 1,
        'average_event_percent': 90,
        'best_event_percent': 90,
        'runs': 0,
      },
    });

    expect(dashboard.name, 'Aurora');
    expect(dashboard.profile.robotName, 'Lumi');
    expect(dashboard.members.single.displayName, 'Ari');
    expect(dashboard.events.single.scorePercent, 90);
    expect(dashboard.statistics.averageEventPercent, 90);
  });
}
