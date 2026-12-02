import '../school/perfil_modelos.dart' show competicoes;

typedef RoboticaJson = Map<String, dynamic>;

RoboticaJson _mapa(Object? valor) =>
    valor is Map ? Map<String, dynamic>.from(valor) : <String, dynamic>{};

List<RoboticaJson> _lista(Object? valor) => valor is List
    ? [
        for (final item in valor)
          if (item is Map) Map<String, dynamic>.from(item),
      ]
    : const [];

String _texto(Object? valor, [String padrao = '']) =>
    valor is String ? valor : padrao;

double _numero(Object? valor) => switch (valor) {
  num n => n.toDouble(),
  String s => double.tryParse(s) ?? 0,
  _ => 0,
};

double? _numeroOpcional(Object? valor) => valor == null ? null : _numero(valor);

DateTime _data(Object? valor) {
  final texto = _texto(valor);
  return DateTime.tryParse(texto) ?? DateTime.fromMillisecondsSinceEpoch(0);
}

class RoboticsTeamProfile {
  const RoboticsTeamProfile({
    this.description = '',
    this.robotName = '',
    this.season = '',
    this.goals = '',
    this.equipment = '',
  });

  final String description;
  final String robotName;
  final String season;
  final String goals;
  final String equipment;

  factory RoboticsTeamProfile.fromJson(Object? value) {
    final json = _mapa(value);
    return RoboticsTeamProfile(
      description: _texto(json['description']),
      robotName: _texto(json['robot_name']),
      season: _texto(json['season']),
      goals: _texto(json['goals']),
      equipment: _texto(json['equipment']),
    );
  }
}

class RoboticsCompetitor {
  const RoboticsCompetitor({
    required this.teamRole,
    required this.displayName,
    required this.interests,
    required this.skills,
    required this.learningGoal,
    required this.isMe,
  });

  final String teamRole;
  final String displayName;
  final String interests;
  final String skills;
  final String learningGoal;
  final bool isMe;

  factory RoboticsCompetitor.fromJson(RoboticaJson json) => RoboticsCompetitor(
    teamRole: _texto(json['team_role']),
    displayName: _texto(json['display_name']),
    interests: _texto(json['interests']),
    skills: _texto(json['skills']),
    learningGoal: _texto(json['learning_goal']),
    isMe: json['is_me'] == true,
  );
}

class RoboticsScore {
  const RoboticsScore({
    required this.criterion,
    required this.score,
    required this.maxScore,
    required this.notes,
  });

  final String criterion;
  final double score;
  final double maxScore;
  final String notes;

  factory RoboticsScore.fromJson(RoboticaJson json) => RoboticsScore(
    criterion: _texto(json['criterion']),
    score: _numero(json['score']),
    maxScore: _numero(json['max_score']),
    notes: _texto(json['notes']),
  );
}

class RoboticsEvent {
  const RoboticsEvent({
    required this.id,
    required this.kind,
    required this.title,
    required this.summary,
    required this.details,
    required this.startsAt,
    required this.endsAt,
    required this.location,
    required this.competition,
    required this.cancelled,
    required this.scores,
    required this.scoreTotal,
    required this.scoreMaximum,
    required this.scorePercent,
  });

  final String id;
  final String kind;
  final String title;
  final String summary;
  final String details;
  final DateTime startsAt;
  final DateTime endsAt;
  final String location;
  final String? competition;
  final bool cancelled;
  final List<RoboticsScore> scores;
  final double scoreTotal;
  final double scoreMaximum;
  final double? scorePercent;

  factory RoboticsEvent.fromJson(RoboticaJson json) => RoboticsEvent(
    id: _texto(json['id']),
    kind: _texto(json['kind'], 'other'),
    title: _texto(json['title']),
    summary: _texto(json['summary']),
    details: _texto(json['details']),
    startsAt: _data(json['starts_at']),
    endsAt: _data(json['ends_at']),
    location: _texto(json['location']),
    competition: json['competition'] is String
        ? json['competition'] as String
        : null,
    cancelled: json['cancelled'] == true,
    scores: [
      for (final score in _lista(json['scores'])) RoboticsScore.fromJson(score),
    ],
    scoreTotal: _numero(json['score_total']),
    scoreMaximum: _numero(json['score_maximum']),
    scorePercent: _numeroOpcional(json['score_percent']),
  );

  String get tipo => switch (kind) {
    'meeting' => 'Encontro',
    'mentoring' => 'Mentoria',
    'event' => 'Evento',
    'competition' => 'Competição',
    _ => 'Outro',
  };

  String get competicao =>
      competition == null ? '' : competicoes[competition] ?? competition!;
}

class RoboticsRun {
  const RoboticsRun({
    required this.id,
    required this.durationSeconds,
    required this.score,
    required this.notes,
    required this.createdAt,
  });

  final String id;
  final int durationSeconds;
  final double score;
  final String notes;
  final DateTime createdAt;

  factory RoboticsRun.fromJson(RoboticaJson json) => RoboticsRun(
    id: _texto(json['id']),
    durationSeconds: (json['duration_seconds'] as num?)?.toInt() ?? 150,
    score: _numero(json['score']),
    notes: _texto(json['notes']),
    createdAt: _data(json['created_at']),
  );
}

class RoboticsStatistics {
  const RoboticsStatistics({
    required this.competitionEvents,
    required this.scoredEvents,
    required this.averageEventPercent,
    required this.bestEventPercent,
    required this.runs,
    required this.averageRunScore,
    required this.bestRunScore,
  });

  final int competitionEvents;
  final int scoredEvents;
  final double? averageEventPercent;
  final double? bestEventPercent;
  final int runs;
  final double? averageRunScore;
  final double? bestRunScore;

  factory RoboticsStatistics.fromJson(Object? value) {
    final json = _mapa(value);
    return RoboticsStatistics(
      competitionEvents: (json['competition_events'] as num?)?.toInt() ?? 0,
      scoredEvents: (json['scored_events'] as num?)?.toInt() ?? 0,
      averageEventPercent: _numeroOpcional(json['average_event_percent']),
      bestEventPercent: _numeroOpcional(json['best_event_percent']),
      runs: (json['runs'] as num?)?.toInt() ?? 0,
      averageRunScore: _numeroOpcional(json['average_run_score']),
      bestRunScore: _numeroOpcional(json['best_run_score']),
    );
  }
}

class RoboticsTeamDashboard {
  const RoboticsTeamDashboard({
    required this.id,
    required this.name,
    required this.competition,
    required this.manager,
    required this.member,
    required this.profile,
    required this.me,
    required this.members,
    required this.events,
    required this.eventsTruncated,
    required this.runs,
    required this.runsTruncated,
    required this.statistics,
  });

  final String id;
  final String name;
  final String competition;
  final bool manager;
  final bool member;
  final RoboticsTeamProfile profile;
  final RoboticsCompetitor? me;
  final List<RoboticsCompetitor> members;
  final List<RoboticsEvent> events;
  final bool eventsTruncated;
  final List<RoboticsRun> runs;
  final bool runsTruncated;
  final RoboticsStatistics statistics;

  factory RoboticsTeamDashboard.fromJson(Object? value) {
    final json = _mapa(value);
    final team = _mapa(json['team']);
    final memberJson = _mapa(json['me']);
    return RoboticsTeamDashboard(
      id: _texto(team['id']),
      name: _texto(team['name'], 'Equipe de robótica'),
      competition: _texto(team['competition'], 'projeto'),
      manager: json['manager'] == true,
      member: json['member'] == true,
      profile: RoboticsTeamProfile.fromJson(json['profile']),
      me: memberJson.isEmpty ? null : RoboticsCompetitor.fromJson(memberJson),
      members: [
        for (final member in _lista(json['members']))
          RoboticsCompetitor.fromJson(member),
      ],
      events: [
        for (final event in _lista(json['events']))
          RoboticsEvent.fromJson(event),
      ],
      eventsTruncated: json['events_truncated'] == true,
      runs: [for (final run in _lista(json['runs'])) RoboticsRun.fromJson(run)],
      runsTruncated: json['runs_truncated'] == true,
      statistics: RoboticsStatistics.fromJson(json['statistics']),
    );
  }
}

const duracaoTreinoRobotico = Duration(seconds: 150);

int segundosRestantesTreinoRobotico(Duration decorrido) =>
    (duracaoTreinoRobotico.inSeconds - decorrido.inSeconds)
        .clamp(0, duracaoTreinoRobotico.inSeconds)
        .toInt();

DateTime? lerDataHoraRobotica(String texto) {
  final match = RegExp(r'^(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2})$')
      .firstMatch(texto.trim());
  if (match == null) return null;
  final dia = int.parse(match[1]!);
  final mes = int.parse(match[2]!);
  final ano = int.parse(match[3]!);
  final hora = int.parse(match[4]!);
  final minuto = int.parse(match[5]!);
  final data = DateTime(ano, mes, dia, hora, minuto);
  if (data.year != ano ||
      data.month != mes ||
      data.day != dia ||
      hora > 23 ||
      minuto > 59) {
    return null;
  }
  return data;
}

String formatarDataHoraRobotica(DateTime data) {
  String dois(int valor) => valor.toString().padLeft(2, '0');
  return '${dois(data.day)}/${dois(data.month)}/${data.year} '
      '${dois(data.hour)}:${dois(data.minute)}';
}
