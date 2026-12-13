import 'dart:developer' as developer;

import 'package:url_launcher/url_launcher.dart';

/// Abre el enlace de búsqueda de otra app (YouTube...)
///
/// El sistema entrega el enlace a la aplicación si está instalada y lo permite;
/// si no, lo abre el navegador.
abstract class AppSearchService {
  /// `true` si se pudo abrir
  Future<bool> open(Uri url);
}

class UrlLauncherAppSearchService implements AppSearchService {
  @override
  Future<bool> open(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e, stackTrace) {
      developer.log(
        'Could not open $url',
        name: 'AppSearchService',
        error: e,
        stackTrace: stackTrace,
      );
      return false;
    }
  }
}
