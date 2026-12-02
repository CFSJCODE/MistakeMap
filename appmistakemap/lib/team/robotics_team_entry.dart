import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' as material;

import '../school/escola_repositorio.dart';
import '../school/escola_ui.dart';
import '../school/perfil_modelos.dart';
import '../theme/design_tokens.dart';
import 'robotics_team_page.dart';

class EquipesRoboticaScope extends InheritedWidget {
  const EquipesRoboticaScope({
    super.key,
    required this.equipes,
    required this.repositorio,
    required super.child,
  });

  final List<EquipeDoUsuario> equipes;
  final RepositorioEscola repositorio;

  static EquipesRoboticaScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EquipesRoboticaScope>();

  @override
  bool updateShouldNotify(EquipesRoboticaScope oldWidget) =>
      equipes != oldWidget.equipes || repositorio != oldWidget.repositorio;
}

/// Entrada única para o aluno: abre a equipe diretamente ou permite escolher
/// quando participa de mais de uma. A página da equipe contém as quatro áreas.
Future<void> abrirAreaRobotica(
  BuildContext context,
  EquipesRoboticaScope scope,
) {
  if (scope.equipes.isEmpty) return Future<void>.value();
  if (scope.equipes.length == 1) {
    final equipe = scope.equipes.single;
    return Navigator.of(context).push<void>(
      material.MaterialPageRoute<void>(
        builder: (_) => RoboticsTeamPage(
          teamId: equipe.id,
          teamName: equipe.nome,
          repository: scope.repositorio,
        ),
      ),
    );
  }
  return Navigator.of(context).push<void>(
    material.MaterialPageRoute<void>(
      builder: (_) => ScaffoldPage(
        header: const PageHeader(title: Text('Robótica')),
        content: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Espaco.larguraLeitura),
            child: ListView(
              padding: const EdgeInsets.all(Espaco.md),
              children: [AtalhoEquipesRobotica(scope: scope)],
            ),
          ),
        ),
      ),
    ),
  );
}

class AtalhoEquipesRobotica extends StatelessWidget {
  const AtalhoEquipesRobotica({super.key, required this.scope});

  final EquipesRoboticaScope scope;

  @override
  Widget build(BuildContext context) {
    if (scope.equipes.isEmpty) return const SizedBox.shrink();
    return CartaoEscola(
      titulo: scope.equipes.length == 1 ? 'Minha equipe' : 'Minhas equipes',
      subtitulo: 'Calendário, competições e treinos de robótica.',
      children: [
        for (final equipe in scope.equipes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                const Icon(WindowsIcons.robot, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${equipe.nome} · ${nomeFuncaoEquipe(equipe.funcao)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                BotaoEscola(
                  'Abrir',
                  principal: true,
                  onPressed: () => Navigator.of(context).push<void>(
                    material.MaterialPageRoute<void>(
                      builder: (_) => RoboticsTeamPage(
                        teamId: equipe.id,
                        teamName: equipe.nome,
                        repository: scope.repositorio,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

String nomeFuncaoEquipe(String funcao) =>
    funcoesEquipe[funcao] ?? 'Participante';
