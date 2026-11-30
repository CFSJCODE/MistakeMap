import 'dart:async';

import 'package:appmistakemap/admin/metrics_panel.dart';
import 'package:appmistakemap/admin/metrics_policy.dart';
import 'package:appmistakemap/theme/esqueleto.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late SupabaseClient client;
  setUpAll(() {
    client = SupabaseClient(
      'https://metrics.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });
  tearDownAll(() => client.dispose());

  testWidgets(
    'antes da primeira leitura mostra o esqueleto, não os cartões com "—"',
    (tester) async {
      final completer = Completer<Map<String, dynamic>>();
      await tester.pumpWidget(
        FluentApp(
          home: SingleChildScrollView(
            child: AdminMetricsPanel(
              client: client,
              network: () => NetworkKind.mobile,
              loadSnapshot: () => completer.future,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(EsqueletoCartoes), findsOneWidget);
      expect(find.text('Total Usuários'), findsNothing);

      completer.complete({
        'scope': 'global',
        'profiles': 2,
        'exercises': 4,
        'attempts': 4,
        'processing': 0,
      });
      await tester.pumpAndSettle();

      expect(find.byType(EsqueletoCartoes), findsNothing);
      expect(find.text('Total Usuários'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
