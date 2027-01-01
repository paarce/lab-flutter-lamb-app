import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Avisos del asistente digital de Android: el usuario mantuvo pulsado el botón de
/// encendido (o hizo el gesto de la esquina) y lamb debe ponerse a escuchar.
///
/// La parte nativa (`LambVoiceInteractionSession`) abre la app y deja una petición
/// pendiente; aquí se recoge **una sola vez** por petición.
abstract class AssistantService {
  /// Avisa cuando llega una petición con la app ya abierta
  Stream<void> get requests;

  /// `true` si hay una petición pendiente (y la marca como atendida)
  Future<bool> consumeListenRequest();
}

/// Implementación real (solo Android; en iOS y web nunca hay peticiones)
class PlatformAssistantService implements AssistantService {
  PlatformAssistantService() {
    if (!_supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'listenRequested') _requests.add(null);
      return null;
    });
  }

  static const _channel = MethodChannel('com.accessibilityapp/assistant');

  final _requests = StreamController<void>.broadcast();

  bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Stream<void> get requests => _requests.stream;

  @override
  Future<bool> consumeListenRequest() async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>('consumeListenRequest') ?? false;
    } catch (e) {
      developer.log('Could not read the assistant request', name: 'AssistantService', error: e);
      return false;
    }
  }
}
