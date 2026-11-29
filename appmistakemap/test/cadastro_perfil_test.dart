import 'package:appmistakemap/layout/conta.dart';
import 'package:appmistakemap/main.dart' show temaFluent, temaVidro;
import 'package:appmistakemap/school/escola_repositorio.dart';
import 'package:appmistakemap/school/painel_escola.dart';
import 'package:appmistakemap/school/perfil_modelos.dart';
import 'package:appmistakemap/school/porta_perfil.dart';
import 'package:appmistakemap/school/quem_e_voce.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _uid = '11111111-1111-4111-8111-111111111111';
const _escola = '22222222-2222-4222-8222-222222222222';

class _RepoFalso implements RepositorioEscola {
  _RepoFalso({this.ctx = const ContextoPerfil(), this.falhas = const {}});

  ContextoPerfil ctx;
  final Map<String, String> falhas;
  final chamadas = <(String, DadosEscola)>[];

  @override
  Future<ContextoPerfil> contexto() async => ctx;

  @override
  Future<DadosEscola> executar(
    String acao, [
    DadosEscola dados = const {},
  ]) async {
    chamadas.add((acao, dados));
    final falha = falhas[acao];
    if (falha != null) throw FalhaEscola(falha);
    switch (acao) {
      case 'save_profile':
        return {
          'signup': {
            'persona': dados['persona'],
            'birth_date': dados['birth_date'],
          },
          'roles': [
            if (dados['persona'] == 'coordinator')
              {
                'school_id': _escola,
                'school_name': 'Escola de Robótica',
                'role': 'coordinator',
                'status': 'active',
              },
          ],
        };
      case 'school_overview':
        return {
          'school': {
            'id': _escola,
            'name': 'Escola de Robótica',
            'plan': 'free',
          },
          'members': [
            {'role': 'owner', 'total': 1},
            {'role': 'student', 'total': 12},
          ],
          'invites': [],
          'teams': [],
          'staff': [
            {
              'user_id': _uid,
              'full_name': 'Helena Vasconcelos',
              'email': 'diretoria@exemplo.dev',
              'roles': ['owner'],
              'job_title': 'Diretora Regional',
              'department': 'Sede — Diretoria Regional',
            },
            {
              'user_id': _escola,
              'full_name': null,
              'email': 'secretaria@exemplo.dev',
              'roles': ['it_admin'],
              'job_title': null,
              'department': null,
            },
          ],
        };
      case 'create_invite':
        return {'code': 'K7P2M9QRT4WX', 'role': dados['role']};
      case 'request_guardian_consent':
        return {'code': 'ABCDEFGH2345'};
    }
    return {};
  }
}

Future<void> _render(WidgetTester tester, Widget corpo) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(900, 1400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    LiquidGlassWidgets.wrap(
      theme: temaVidro,
      child: FluentApp(theme: temaFluent, home: corpo),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle(
  const Duration(milliseconds: 100),
  EnginePhase.sendSemanticsUpdate,
  const Duration(seconds: 5),
);

Future<void> _tocar(WidgetTester tester, Finder alvo) async {
  await tester.ensureVisible(alvo);
  await _settle(tester);
  await tester.tap(alvo);
  await _settle(tester);
}

Future<void> _digitar(WidgetTester tester, String rotulo, String texto) async {
  final campo = find.descendant(
    of: find.widgetWithText(InfoLabel, rotulo),
    matching: find.byType(TextBox),
  );
  await tester.ensureVisible(campo);
  await tester.enterText(campo, texto);
  await _settle(tester);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('regras do cadastro', () {
    final hoje = DateTime(2026, 11, 11);

    test('data de nascimento DD/MM/AAAA', () {
      expect(
        lerDataNascimento('10/05/2013', hoje: hoje),
        DateTime(2013, 5, 10),
      );
      expect(lerDataNascimento('31/02/2013', hoje: hoje), isNull);
      expect(lerDataNascimento('12/11/2026', hoje: hoje), isNull);
      expect(lerDataNascimento('01/01/1900', hoje: hoje), isNull);
      expect(lerDataNascimento('2013-05-10', hoje: hoje), isNull);
      expect(idadeEm(DateTime(2008, 11, 12), hoje), 17);
      expect(idadeEm(DateTime(2008, 11, 11), hoje), 18);
      expect(dataIso(DateTime(2013, 5, 1)), '2013-05-01');
    });

    test('conta sem perfil e sem papel vê o cadastro; com papel, pula', () {
      expect(const ContextoPerfil().precisaCadastro, isTrue);
      const comConvite = ContextoPerfil(
        papeis: [
          PapelEscola(escolaId: _escola, escolaNome: 'E', papel: 'student'),
        ],
      );
      expect(comConvite.precisaCadastro, isFalse);
      expect(comConvite.perfis.map((p) => p.chave), ['student']);
    });

    test('vários papéis viram perfis do seletor; abre no do cadastro', () {
      const ctx = ContextoPerfil(
        perfil: PerfilCadastro.dono,
        papeis: [
          PapelEscola(
            escolaId: _escola,
            escolaNome: 'Escola A',
            papel: 'owner',
          ),
          PapelEscola(
            escolaId: _escola,
            escolaNome: 'Escola A',
            papel: 'teacher',
          ),
          PapelEscola(
            escolaId: 'x',
            escolaNome: 'B',
            papel: 'it_admin',
            ativo: false,
          ),
        ],
        temFilhos: true,
      );
      expect(ctx.perfis.map((p) => p.chave), [
        'student',
        'owner:$_escola',
        'teacher:$_escola',
        'guardian',
      ]);
      expect(ctx.perfilInicial(null).chave, 'owner:$_escola');
      expect(ctx.perfilInicial('teacher:$_escola').papel, 'teacher');
      expect(ctx.perfilInicial('sumiu').papel, 'owner');
      final volta = ContextoPerfil.deJson(ctx.paraJson());
      expect(volta.perfis.map((p) => p.chave), ctx.perfis.map((p) => p.chave));
      expect(volta.perfil, PerfilCadastro.dono);
    });
  });

  testWidgets('Quem é você? mostra os 8 perfis e marca os só com convite', (
    tester,
  ) async {
    await _render(
      tester,
      TelaQuemEVoce(repositorio: _RepoFalso(), onConcluido: (_) {}),
    );
    expect(find.text('Quem é você?'), findsOneWidget);
    for (final p in PerfilCadastro.values) {
      expect(find.text(p.titulo), findsOneWidget);
    }
    expect(find.text('Só com convite'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'coordenador sem código não avança; com código resgata o convite',
    (tester) async {
      final repo = _RepoFalso();
      ContextoPerfil? concluido;
      await _render(
        tester,
        TelaQuemEVoce(repositorio: repo, onConcluido: (c) => concluido = c),
      );
      await _tocar(tester, find.text('Coordenador'));
      await _tocar(tester, find.text('Continuar'));
      expect(
        find.text('Informe o código do convite enviado pelo dono da escola.'),
        findsOneWidget,
      );
      expect(repo.chamadas, isEmpty);

      await _digitar(tester, 'Código do convite', 'k7p2m9qrt4wx');
      await _tocar(tester, find.text('Continuar'));
      expect(repo.chamadas.map((c) => c.$1), ['redeem_invite', 'save_profile']);
      expect(repo.chamadas.first.$2['persona'], 'coordinator');
      expect(concluido?.perfis.last.papel, 'coordinator');
    },
  );

  testWidgets('convite recusado pelo servidor mostra a mensagem e não grava', (
    tester,
  ) async {
    final repo = _RepoFalso(
      falhas: {'redeem_invite': 'Este convite é para estudante.'},
    );
    await _render(
      tester,
      TelaQuemEVoce(repositorio: repo, onConcluido: (_) {}),
    );
    await _tocar(tester, find.text('TI da escola'));
    await _digitar(tester, 'Código do convite', 'ABCDEFGH2345');
    await _tocar(tester, find.text('Continuar'));
    expect(find.text('Este convite é para estudante.'), findsOneWidget);
    expect(repo.chamadas.map((c) => c.$1), ['redeem_invite']);
  });

  testWidgets('estudante informa o nascimento; sem código estuda sozinho', (
    tester,
  ) async {
    final repo = _RepoFalso();
    await _render(
      tester,
      TelaQuemEVoce(
        repositorio: repo,
        onConcluido: (_) {},
        hoje: DateTime(2026, 11, 11),
      ),
    );
    await _tocar(tester, find.text('Estudante'));
    await _tocar(tester, find.text('Continuar'));
    expect(
      find.text('Informe a data de nascimento (DD/MM/AAAA).'),
      findsOneWidget,
    );
    await _digitar(tester, 'Data de nascimento', '10052013');
    await _tocar(tester, find.text('Continuar'));
    expect(repo.chamadas.single.$1, 'save_profile');
    expect(repo.chamadas.single.$2, {
      'persona': 'student',
      'birth_date': '2013-05-10',
    });
  });

  testWidgets('responsável precisa confirmar o termo antes de enviar', (
    tester,
  ) async {
    final repo = _RepoFalso();
    await _render(
      tester,
      TelaQuemEVoce(repositorio: repo, onConcluido: (_) {}),
    );
    await _tocar(tester, find.text('Pai ou responsável'));
    await _digitar(tester, 'Código', 'ABCDEFGH2345');
    await _tocar(tester, find.text('Continuar'));
    expect(
      find.text('Confirme o termo do responsável para continuar.'),
      findsOneWidget,
    );
    expect(repo.chamadas, isEmpty);
  });

  group('aceite de contrato/LGPD ao criar escola (dono)', () {
    testWidgets('sem marcar o aceite, não cria a escola', (tester) async {
      final repo = _RepoFalso();
      await _render(
        tester,
        TelaQuemEVoce(
          repositorio: repo,
          onConcluido: (_) {},
          termosVersao: 'placeholder-2026-11-29',
        ),
      );
      await _tocar(tester, find.text('Dono da escola'));
      await _digitar(tester, 'Nome da escola, curso ou equipe', 'Escola Nova');
      await _tocar(tester, find.text('Continuar'));
      expect(
        find.text(
          'Confirme a leitura e o aceite dos Termos de Uso e da Política de '
          'Privacidade para criar a escola.',
        ),
        findsOneWidget,
      );
      expect(repo.chamadas, isEmpty);
    });

    testWidgets(
      'marcando o aceite, registra a versão vigente antes de criar a escola',
      (tester) async {
        final repo = _RepoFalso();
        await _render(
          tester,
          TelaQuemEVoce(
            repositorio: repo,
            onConcluido: (_) {},
            termosVersao: 'placeholder-2026-11-29',
          ),
        );
        await _tocar(tester, find.text('Dono da escola'));
        await _digitar(
          tester,
          'Nome da escola, curso ou equipe',
          'Escola Nova',
        );
        await _tocar(tester, find.byType(Checkbox));
        await _tocar(tester, find.text('Continuar'));
        expect(repo.chamadas.map((c) => c.$1), [
          'accept_terms',
          'create_school',
          'save_profile',
        ]);
        expect(repo.chamadas.first.$2, {
          'version': 'placeholder-2026-11-29',
          'accepted': true,
        });
      },
    );

    testWidgets(
      'quem já aceitou a versão vigente não registra aceite de novo',
      (tester) async {
        final repo = _RepoFalso();
        await _render(
          tester,
          TelaQuemEVoce(
            repositorio: repo,
            onConcluido: (_) {},
            termosVersao: 'placeholder-2026-11-29',
            termosAceitos: true,
          ),
        );
        await _tocar(tester, find.text('Dono da escola'));
        await _digitar(
          tester,
          'Nome da escola, curso ou equipe',
          'Escola Nova',
        );
        expect(find.text('Termos já aceitos nesta conta.'), findsOneWidget);
        await _tocar(tester, find.text('Continuar'));
        expect(repo.chamadas.map((c) => c.$1), [
          'create_school',
          'save_profile',
        ]);
      },
    );

    testWidgets(
      'troca da versão vigente exige novo aceite de quem já tinha aceitado',
      (tester) async {
        // O servidor já devolveu a versão nova (terms_accepted=false para
        // ela), mesmo que esta conta tenha aceitado uma versão anterior.
        final repo = _RepoFalso();
        await _render(
          tester,
          TelaQuemEVoce(
            repositorio: repo,
            onConcluido: (_) {},
            termosVersao: 'placeholder-2026-12-10',
            termosAceitos: false,
          ),
        );
        await _tocar(tester, find.text('Dono da escola'));
        await _digitar(
          tester,
          'Nome da escola, curso ou equipe',
          'Escola Nova',
        );
        await _tocar(tester, find.text('Continuar'));
        expect(
          find.text(
            'Confirme a leitura e o aceite dos Termos de Uso e da Política de '
            'Privacidade para criar a escola.',
          ),
          findsOneWidget,
        );
        expect(repo.chamadas, isEmpty);
        await _tocar(tester, find.byType(Checkbox));
        await _tocar(tester, find.text('Continuar'));
        expect(repo.chamadas.map((c) => c.$1), [
          'accept_terms',
          'create_school',
          'save_profile',
        ]);
        expect(repo.chamadas.first.$2['version'], 'placeholder-2026-12-10');
      },
    );
  });

  testWidgets('porta: conta nova vê o cadastro antes do app', (tester) async {
    await _render(
      tester,
      PortaDePerfil(
        usuarioId: _uid,
        repositorio: _RepoFalso(),
        estudante: const Text('APP DO ESTUDANTE'),
      ),
    );
    expect(find.text('Quem é você?'), findsOneWidget);
    expect(find.text('APP DO ESTUDANTE'), findsNothing);
  });

  testWidgets('porta: no app da equipe, conta sem perfil abre direto', (
    tester,
  ) async {
    await _render(
      tester,
      PortaDePerfil(
        usuarioId: _uid,
        repositorio: _RepoFalso(),
        estudante: const Text('APP DO ESTUDANTE'),
        modoEquipe: true,
      ),
    );
    expect(find.text('Quem é você?'), findsNothing);
    expect(find.text('APP DO ESTUDANTE'), findsOneWidget);
  });

  testWidgets('porta: dono abre no painel e troca para estudante no seletor', (
    tester,
  ) async {
    final repo = _RepoFalso(
      ctx: const ContextoPerfil(
        perfil: PerfilCadastro.dono,
        papeis: [
          PapelEscola(
            escolaId: _escola,
            escolaNome: 'Escola de Robótica',
            papel: 'owner',
          ),
        ],
      ),
    );
    await _render(
      tester,
      PortaDePerfil(
        usuarioId: _uid,
        repositorio: repo,
        estudante: const Text('APP DO ESTUDANTE'),
      ),
    );
    // Cada abertura começa na tela de perfis.
    expect(find.byType(TelaInicialPerfis), findsOneWidget);
    await _tocar(tester, find.byKey(const ValueKey('perfil-owner:$_escola')));
    expect(find.byType(TelaPainelEscola), findsOneWidget);
    expect(find.text('Painel do dono'), findsOneWidget);
    expect(find.text('Estudante: 12'), findsOneWidget);

    // A troca fica no botão de conta do topo, sem pedir login de novo.
    await _tocar(tester, find.byKey(const Key('botao-conta')));
    expect(find.text('Perfis desta conta'), findsOneWidget);
    await _tocar(tester, find.byKey(const Key('conta-perfil-student')));
    expect(find.text('APP DO ESTUDANTE'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('perfil_ativo_$_uid'), 'student');
  });

  testWidgets(
    'porta: "Já tenho conta: entrar" guarda o perfil e sai; rodapé no fim',
    (tester) async {
      var saiu = 0;
      await _render(
        tester,
        PortaDePerfil(
          usuarioId: _uid,
          repositorio: _RepoFalso(),
          estudante: const Text('APP DO ESTUDANTE'),
          sair: () async => saiu++,
          rodapeCadastro: const Text('ATUALIZAÇÕES'),
        ),
      );
      expect(find.text('Já tenho conta: entrar'), findsNWidgets(8));
      expect(find.text('ATUALIZAÇÕES'), findsOneWidget);

      await _tocar(tester, find.byKey(const ValueKey('entrar-teacher')));
      expect(saiu, 1);
      expect(
        await const PreferenciasPerfil().perfilPedidoNoLogin(),
        PerfilCadastro.professor,
      );
    },
  );

  testWidgets('porta: no formulário do perfil também dá para entrar', (
    tester,
  ) async {
    var saiu = 0;
    await _render(
      tester,
      PortaDePerfil(
        usuarioId: _uid,
        repositorio: _RepoFalso(),
        estudante: const Text('APP DO ESTUDANTE'),
        sair: () async => saiu++,
      ),
    );
    await _tocar(tester, find.text('Dono da escola'));
    await _tocar(tester, find.text('Já tenho conta de dono da escola: entrar'));
    expect(saiu, 1);
    expect(
      await const PreferenciasPerfil().perfilPedidoNoLogin(),
      PerfilCadastro.dono,
    );
  });

  testWidgets('porta: perfil pedido no login abre direto e é usado uma vez', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'perfil_pedido_login': 'student'});
    final repo = _RepoFalso(
      ctx: const ContextoPerfil(
        perfil: PerfilCadastro.dono,
        papeis: [
          PapelEscola(
            escolaId: _escola,
            escolaNome: 'Escola de Robótica',
            papel: 'owner',
          ),
        ],
      ),
    );
    await _render(
      tester,
      PortaDePerfil(
        usuarioId: _uid,
        repositorio: repo,
        estudante: const Text('APP DO ESTUDANTE'),
      ),
    );
    // Sem o pedido, o dono abriria no painel da escola.
    expect(find.text('APP DO ESTUDANTE'), findsOneWidget);
    expect(find.text('Painel do dono'), findsNothing);
    expect(await const PreferenciasPerfil().perfilPedidoNoLogin(), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('perfil_ativo_$_uid'), 'student');
  });

  testWidgets(
    'porta: menor sem consentimento vê o pedido e pode seguir sem IA',
    (tester) async {
      final repo = _RepoFalso(
        ctx: ContextoPerfil(
          perfil: PerfilCadastro.estudante,
          nascimento: DateTime(2013, 5, 10),
          consentimentoPendente: true,
        ),
      );
      await _render(
        tester,
        PortaDePerfil(
          usuarioId: _uid,
          repositorio: repo,
          estudante: const Text('APP DO ESTUDANTE'),
        ),
      );
      expect(
        find.text('Falta o consentimento do seu responsável'),
        findsOneWidget,
      );
      await _tocar(tester, find.text('Gerar código para o responsável'));
      expect(find.text('ABCDEFGH2345'), findsOneWidget);
      await _tocar(tester, find.text('Fechar'));
      await _tocar(tester, find.text('Continuar sem a IA por enquanto'));
      expect(find.text('APP DO ESTUDANTE'), findsOneWidget);
    },
  );

  testWidgets('porta: voltar não troca de perfil; a troca é pelo botão', (
    tester,
  ) async {
    final repo = _RepoFalso(
      ctx: const ContextoPerfil(
        perfil: PerfilCadastro.dono,
        papeis: [
          PapelEscola(
            escolaId: _escola,
            escolaNome: 'Escola de Robótica',
            papel: 'owner',
          ),
        ],
      ),
    );
    await _render(
      tester,
      PortaDePerfil(
        usuarioId: _uid,
        repositorio: repo,
        estudante: const Column(
          children: [Text('APP DO ESTUDANTE'), BotaoConta()],
        ),
      ),
    );
    await _tocar(tester, find.byKey(const ValueKey('perfil-owner:$_escola')));
    expect(find.text('Painel do dono'), findsOneWidget);

    // Voltar do aparelho na primeira tela do painel: o app fecha (ninguém
    // segura o voltar) e o perfil não muda.
    final segurou = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(segurou, isFalse);
    expect(find.text('Painel do dono'), findsOneWidget);
    expect(find.byType(TelaInicialPerfis), findsNothing);

    await _tocar(tester, find.byKey(const Key('botao-conta')));
    await _tocar(tester, find.byKey(const Key('conta-perfil-student')));
    expect(find.text('APP DO ESTUDANTE'), findsOneWidget);
    expect(find.byType(TelaInicialPerfis), findsNothing);

    // O botão de conta troca de perfil sem passar pela lista.
    await _tocar(tester, find.byKey(const Key('botao-conta')));
    await _tocar(tester, find.byKey(Key('conta-perfil-owner:$_escola')));
    expect(find.text('Painel do dono'), findsOneWidget);
    expect(find.byType(TelaInicialPerfis), findsNothing);
  });

  testWidgets('porta: estudante escondido não segura o voltar do painel', (
    tester,
  ) async {
    var voltasNoEstudante = 0;
    await _render(
      tester,
      PortaDePerfil(
        usuarioId: _uid,
        repositorio: _RepoFalso(
          ctx: const ContextoPerfil(
            papeis: [
              PapelEscola(
                escolaId: _escola,
                escolaNome: 'Escola de Robótica',
                papel: 'owner',
              ),
            ],
          ),
        ),
        // Como o app de estudante numa aba que não é o Início: segura o
        // voltar enquanto está na tela.
        estudante: Builder(
          builder: (context) => PopScope(
            canPop: !PerfilEmTela.of(context),
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) voltasNoEstudante++;
            },
            child: const Column(
              children: [Text('APP DO ESTUDANTE'), BotaoConta()],
            ),
          ),
        ),
      ),
    );
    await _tocar(tester, find.byKey(const ValueKey('perfil-student')));
    expect(await tester.binding.handlePopRoute(), isTrue);
    expect(voltasNoEstudante, 1);

    await _tocar(tester, find.byKey(const Key('botao-conta')));
    await _tocar(tester, find.byKey(Key('conta-perfil-owner:$_escola')));
    expect(find.text('Painel do dono'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isFalse);
    expect(voltasNoEstudante, 1);
  });

  testWidgets('porta: app da equipe abre nos perfis e troca de conta', (
    tester,
  ) async {
    var saiu = 0;
    await _render(
      tester,
      PortaDePerfil(
        usuarioId: _uid,
        repositorio: _RepoFalso(
          ctx: const ContextoPerfil(
            papeis: [
              PapelEscola(
                escolaId: _escola,
                escolaNome: 'Escola Demo',
                papel: 'teacher',
              ),
            ],
          ),
        ),
        estudante: const Text('APP DO ESTUDANTE'),
        modoEquipe: true,
        sair: () async => saiu++,
      ),
    );
    expect(find.byType(TelaInicialPerfis), findsOneWidget);
    expect(find.text('APP DO ESTUDANTE'), findsNothing);
    await _tocar(tester, find.byKey(const ValueKey('trocar-conta')));
    expect(saiu, 1);
  });

  testWidgets('Quem é você?: voltar do aparelho no formulário volta à lista', (
    tester,
  ) async {
    await _render(
      tester,
      TelaQuemEVoce(repositorio: _RepoFalso(), onConcluido: (_) {}),
    );
    await _tocar(tester, find.text('Coordenador'));
    expect(find.text('Continuar'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Continuar'), findsNothing);
    expect(find.text('Coordenador'), findsOneWidget);
  });

  testWidgets('painel do dono: seções próprias e voltar à visão geral', (
    tester,
  ) async {
    await _render(
      tester,
      TelaPainelEscola(
        perfil: const PerfilAtivo(
          'owner',
          escolaId: _escola,
          escolaNome: 'Escola de Robótica',
        ),
        repositorio: _RepoFalso(),
      ),
    );
    for (final chave in ['inicio', 'pessoas', 'equipes', 'ti']) {
      expect(find.byKey(Key('secao-$chave')), findsOneWidget, reason: chave);
    }
    expect(find.text('Painel do dono'), findsOneWidget);
    expect(find.text('Convites'), findsNothing);

    await _tocar(tester, find.byKey(const Key('secao-pessoas')));
    expect(find.text('Convites'), findsOneWidget);
    expect(find.text('Painel do dono'), findsNothing);

    // Voltar numa seção que não é a primeira leva à visão geral; nela, o
    // app fecha (ninguém segura o voltar).
    expect(await tester.binding.handlePopRoute(), isTrue);
    await _settle(tester);
    expect(find.text('Painel do dono'), findsOneWidget);
    expect(await tester.binding.handlePopRoute(), isFalse);
  });

  testWidgets('painel no celular: barra de seções embaixo; professor', (
    tester,
  ) async {
    await _render(
      tester,
      TelaPainelEscola(
        perfil: const PerfilAtivo('teacher', escolaId: _escola),
        repositorio: _RepoFalso(),
      ),
    );
    tester.view.physicalSize = const Size(390, 844);
    await _settle(tester);
    final inicio = find.byKey(const Key('secao-inicio'));
    final equipes = find.byKey(const Key('secao-equipes'));
    expect(inicio, findsOneWidget);
    expect(equipes, findsOneWidget);
    expect(find.byKey(const Key('secao-cobranca')), findsNothing);
    // A barra fica na base da tela.
    expect(tester.getBottomLeft(equipes).dy, greaterThan(844 - 80));
    await _tocar(tester, equipes);
    expect(find.text('Equipes de robótica'), findsOneWidget);
  });

  testWidgets('dono gera convite de coordenação de uso único', (tester) async {
    final repo = _RepoFalso();
    await _render(
      tester,
      TelaPainelEscola(
        perfil: const PerfilAtivo(
          'owner',
          escolaId: _escola,
          escolaNome: 'Escola de Robótica',
        ),
        repositorio: repo,
      ),
    );
    await _tocar(tester, find.byKey(const Key('secao-pessoas')));
    expect(find.text('Convites'), findsOneWidget);
    await _tocar(tester, find.text('Gerar convite'));
    final convite = repo.chamadas.firstWhere((c) => c.$1 == 'create_invite');
    expect(convite.$2['role'], 'coordinator');
    expect(convite.$2['max_uses'], 1);
    expect(find.text('K7P2M9QRT4WX'), findsOneWidget);
  });

  test('cargo vem do servidor e aparece só nos papéis de gestão', () {
    final ctx = ContextoPerfil.deJson({
      'roles': [
        {
          'school_id': _escola,
          'school_name': 'Unidade Centro',
          'role': 'owner',
          'status': 'active',
          'job_title': ' Gerente da Unidade ',
          'department': 'Direção da Unidade',
        },
        {
          'school_id': _escola,
          'school_name': 'Unidade Centro',
          'role': 'teacher',
          'status': 'active',
          'job_title': 'Gerente da Unidade',
        },
        {
          'school_id': _escola,
          'school_name': 'Unidade Centro',
          'role': 'coordinator',
          'status': 'active',
          'job_title': '',
        },
      ],
    });
    final dono = ctx.perfis.firstWhere((p) => p.papel == 'owner');
    expect(dono.rotulo, 'Dono da escola (Gerente da Unidade) · Unidade Centro');
    expect(
      ctx.perfis.firstWhere((p) => p.papel == 'teacher').rotulo,
      'Professor · Unidade Centro',
    );
    expect(
      ctx.perfis.firstWhere((p) => p.papel == 'coordinator').rotulo,
      'Coordenação · Unidade Centro',
    );
    final salvo = ContextoPerfil.deJson(ctx.paraJson());
    expect(salvo.papeis.first.cargo, 'Gerente da Unidade');
    expect(salvo.papeis.first.area, 'Direção da Unidade');
  });

  testWidgets('painel mostra a equipe por área com cargo', (tester) async {
    await _render(
      tester,
      TelaPainelEscola(
        perfil: const PerfilAtivo(
          'owner',
          escolaId: _escola,
          escolaNome: 'Escola de Robótica',
          cargo: 'Diretora Regional',
        ),
        repositorio: _RepoFalso(),
      ),
    );
    await _tocar(tester, find.byKey(const Key('secao-pessoas')));
    expect(find.text('Equipe e cargos'), findsOneWidget);
    expect(find.text('Sede — Diretoria Regional'), findsOneWidget);
    expect(find.text('Helena Vasconcelos'), findsOneWidget);
    expect(find.text('Diretora Regional · Dono da escola'), findsOneWidget);
    expect(find.text('Sem área definida'), findsOneWidget);
    expect(find.text('secretaria@exemplo.dev'), findsOneWidget);
    expect(find.text('TI da escola'), findsOneWidget);
  });
}
