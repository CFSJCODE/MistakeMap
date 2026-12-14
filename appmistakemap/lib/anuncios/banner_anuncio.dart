// Banner AdMob do Início. Só existe no Android: na Web e no Windows o
// widget não desenha nada e o SDK de anúncios nem é carregado.
export 'banner_anuncio_stub.dart' if (dart.library.io) 'banner_anuncio_io.dart';
