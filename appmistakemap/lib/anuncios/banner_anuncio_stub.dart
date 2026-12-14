import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Na Web não há AdMob: o banner não ocupa espaço.
class BannerAnuncio extends StatelessWidget {
  const BannerAnuncio({super.key, required this.client, this.geracao = 0});

  final SupabaseClient client;
  final int geracao;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
