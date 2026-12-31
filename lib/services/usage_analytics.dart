import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io' show Platform;

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Quién recibe realmente los eventos (Firebase en el teléfono, un falso en los
/// tests)
abstract class AnalyticsBackend {
  Future<void> setCollectionEnabled(bool enabled);
  Future<void> setUserId(String? id);
  Future<void> logEvent(String name, Map<String, Object> parameters);
  Future<void> logScreen(String name);
}

class NoopAnalyticsBackend implements AnalyticsBackend {
  const NoopAnalyticsBackend();
  @override
  Future<void> setCollectionEnabled(bool enabled) async {}
  @override
  Future<void> setUserId(String? id) async {}
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {}
  @override
  Future<void> logScreen(String name) async {}
}

/// Firebase Analytics (eventos) + Crashlytics (cierres inesperados).
///
/// Solo Android: en iOS y web Firebase no está configurado para esto.
class FirebaseAnalyticsBackend implements AnalyticsBackend {
  FirebaseAnalytics get _analytics => FirebaseAnalytics.instance;

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    await _analytics.setAnalyticsCollectionEnabled(enabled);
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(enabled);
  }

  @override
  Future<void> setUserId(String? id) async {
    await _analytics.setUserId(id: id);
    await FirebaseCrashlytics.instance.setUserIdentifier(id ?? '');
  }

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) =>
      _analytics.logEvent(name: name, parameters: parameters);

  @override
  Future<void> logScreen(String name) =>
      _analytics.logScreenView(screenName: name);
}

/// Cómo se usa la app: qué pantallas se ven, qué botones se pulsan, qué
/// funciones fallan y en qué estado está el teléfono.
///
/// **Sin contenido personal:** nunca se envía lo que se dijo, nombres de
/// contactos, mensajes ni lo que se lee. Solo nombres de pantallas y de
/// comandos, resultados y códigos de error.
///
/// **Apagado por defecto.** Lo enciende el mismo interruptor del registro de
/// uso (Estado del teléfono): [setEnabled]. Mientras esté apagado, ningún
/// método envía nada.
class UsageAnalytics {
  UsageAnalytics._();

  static UsageAnalytics instance = UsageAnalytics._();

  /// Para los tests: un objeto propio con un [AnalyticsBackend] falso
  @visibleForTesting
  UsageAnalytics.forTesting(AnalyticsBackend backend, {bool enabled = false})
      : _backend = backend,
        _enabled = enabled;

  AnalyticsBackend _backend = const NoopAnalyticsBackend();
  bool _enabled = false;
  bool _phoneHealthSent = false;

  bool get enabled => _enabled;

  /// Usa Firebase (solo en Android). Se llama una vez al arrancar, tras
  /// `Firebase.initializeApp`.
  void useFirebase() {
    if (kIsWeb || !Platform.isAndroid) return;
    _backend = FirebaseAnalyticsBackend();
  }

  /// Enciende o apaga el envío. [installId] identifica a la instalación (un
  /// código al azar, no a la persona).
  Future<void> setEnabled(bool enabled, {String? installId}) async {
    _enabled = enabled;
    if (!enabled) _phoneHealthSent = false;
    try {
      await _backend.setCollectionEnabled(enabled);
      if (enabled) await _backend.setUserId(installId);
    } catch (e) {
      developer.log('Could not change analytics', name: 'UsageAnalytics', error: e);
    }
  }

  /// Una pantalla se muestra
  void screen(String name) {
    if (!_enabled) return;
    _send(() => _backend.logScreen(name));
  }

  /// Se usó una función de la app, por botón o por voz. Es el evento para contestar
  /// "¿se usa esto?": [area] (telefono, salud, whatsapp, informacion, asistencia,
  /// actualizar), [feature] (volumen_subir, salud_medicina...) y [source] (button / voice).
  void featureUsed({required String area, required String feature, required String source}) =>
      _event('feature_used', {'area': area, 'feature': feature, 'source': source});

  /// Resultado de una lectura de Salud. [subject]: medicine / document. [result]: ok,
  /// unreadable, basic_no_internet, basic_ai_failed, no_text, failed. **Sin el texto leído.**
  void healthRead({required String subject, required String result, String? detail}) =>
      _event('health_read', {'subject': subject, 'result': result, if (detail != null) 'detail': detail});

  /// Algo que se hace tras una lectura: save, question, read_online
  void healthAction({required String subject, required String action, required bool ok}) =>
      _event('health_action', {'subject': subject, 'action': action, 'ok': ok ? 1 : 0});

  /// Resultado de una petición de voz. **Sin la transcripción.**
  void voiceResult({
    required String command,
    required String outcome,
    String? reason,
    required String parsedBy,
    required bool online,
    required String engine,
  }) =>
      _event('voice_result', {
        'command': command,
        'outcome': outcome,
        if (reason != null) 'reason': reason,
        'parsed_by': parsedBy,
        'online': online ? 1 : 0,
        'engine': engine,
      });

  /// Una llamada a la IA (Gemini): cuántos tokens gastó, para ver el consumo en la
  /// consola de Firebase sin entrar en otra plataforma. **Sin el contenido.**
  void llmCall({
    required String use,
    required String model,
    required int inputTokens,
    required int outputTokens,
    required bool ok,
    String? error,
  }) =>
      _event('llm_call', {
        'use': use,
        'model': model,
        'input_tokens': inputTokens,
        'output_tokens': outputTokens,
        'ok': ok ? 1 : 0,
        if (error != null) 'error': error,
      });

  /// Se le mostró un error al usuario
  void appError({
    required String category,
    required String code,
    required String service,
  }) =>
      _event('app_error', {'category': category, 'code': code, 'service': service});

  /// Estado de los permisos al abrir la app (una vez por arranque):
  /// `1` = concedido, `0` = falta. Así se ve si la accesibilidad se apagó.
  void phoneHealth(Map<String, bool> checks) {
    if (!_enabled || _phoneHealthSent) return;
    _phoneHealthSent = true;
    _event('phone_health', {for (final e in checks.entries) e.key: e.value ? 1 : 0});
  }

  void _event(String name, Map<String, Object> parameters) {
    if (!_enabled) return;
    // Firebase: máximo 25 parámetros, valores de texto de hasta 100 caracteres
    final safe = {
      for (final e in parameters.entries)
        e.key: e.value is String && (e.value as String).length > 100
            ? (e.value as String).substring(0, 100)
            : e.value,
    };
    _send(() => _backend.logEvent(name, safe));
  }

  void _send(Future<void> Function() action) {
    unawaited(action().catchError((Object e) {
      developer.log('Could not log analytics', name: 'UsageAnalytics', error: e);
    }));
  }
}

/// Anota cada pantalla que se abre (por su nombre de clase, que acaba en
/// `Screen`; los diálogos y menús no cuentan).
class UsageScreenObserver extends NavigatorObserver {
  UsageScreenObserver({UsageAnalytics? analytics}) : _analytics = analytics;

  final UsageAnalytics? _analytics;
  UsageAnalytics get analytics => _analytics ?? UsageAnalytics.instance;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _log(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) _log(newRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) _log(previousRoute);
  }

  void _log(Route<dynamic> route) {
    if (route is! PageRoute) return;
    final name = route.settings.name;
    if (name != null && name != '/') {
      analytics.screen(name);
      return;
    }
    // Las rutas sin nombre: se mira el widget que dibujan, ya con la pantalla
    // construida
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final found = screenNameOf(route.subtreeContext);
      if (found != null) analytics.screen(found);
    });
  }

  /// El nombre de la primera pantalla (clase acabada en `Screen`) bajo [context]
  @visibleForTesting
  static String? screenNameOf(BuildContext? context) {
    if (context == null) return null;
    String? found;
    void visit(Element element, int depth) {
      if (found != null || depth > 14) return;
      final type = element.widget.runtimeType.toString();
      if (type.endsWith('Screen') && !type.startsWith('_')) {
        found = type;
        return;
      }
      element.visitChildElements((child) => visit(child, depth + 1));
    }

    (context as Element).visitChildElements((child) => visit(child, 0));
    return found;
  }
}
