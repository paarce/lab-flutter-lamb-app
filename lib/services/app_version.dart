import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Versión instalada de la app ("1.0.0+12"), para saber con qué versión pasó cada cosa
/// al revisar los registros de voz.
class AppVersion {
  AppVersion._();

  static const _channel = MethodChannel('com.accessibilityapp/app_update');
  static String? _cached;

  /// `null` si no se puede saber (iOS, web, tests)
  static Future<String?> label() async {
    if (_cached != null) return _cached;
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final map = await _channel.invokeMapMethod<String, Object?>('currentVersion');
      final name = map?['name'] as String?;
      final code = (map?['code'] as num?)?.toInt();
      if (name == null || name.isEmpty || code == null) return null;
      return _cached = '$name+$code';
    } catch (_) {
      return null;
    }
  }
}
