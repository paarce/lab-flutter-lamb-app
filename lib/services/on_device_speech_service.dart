import 'dart:async';
import 'dart:developer' as developer;

import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'elevenlabs_service.dart';

/// Reconocimiento de voz del propio teléfono, para cuando no hay internet.
///
/// Menos preciso que ElevenLabs, pero suficiente para frases cortas como
/// "qué hora es" o "sube el volumen". En Android necesita el paquete de
/// español sin conexión (Ajustes → Idioma → Voz); si no está, avisa.
class OnDeviceSpeechService implements SpeechRecognizer {
  OnDeviceSpeechService({SpeechToText? speech}) : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;

  bool _initialized = false;

  /// Por qué falló la última vez (`init_failed`, `no_spanish_locale`, `error_language_unavailable`...).
  /// Se anota en el registro de voz: sin esto solo se sabía "no disponible".
  String? _lastFailure;
  String? get lastFailure => _lastFailure;
  String? _localeId;
  StreamController<String>? _controller;

  /// Errores que solo significan "no se oyó nada": no son un fallo del motor
  static const _benignErrors = {'error_no_match', 'error_speech_timeout'};

  /// ¿Puede este teléfono reconocer español? (se comprueba una vez)
  Future<bool> isAvailable() async {
    try {
      if (!_initialized) {
        _initialized = await _speech.initialize(
          onError: _onError,
          onStatus: (status) => developer.log(
            'Estado: $status',
            name: 'OnDeviceSpeechService',
          ),
        );
        if (_initialized) _localeId = await _pickSpanishLocale();
        if (!_initialized) _lastFailure = 'init_failed';
        if (_initialized && _localeId == null) _lastFailure = 'no_spanish_locale';
      }
      return _initialized && _localeId != null;
    } catch (e, stackTrace) {
      developer.log(
        'No se pudo iniciar el reconocimiento sin conexión',
        name: 'OnDeviceSpeechService',
        error: e,
        stackTrace: stackTrace,
      );
      _lastFailure = 'init_exception';
      return false;
    }
  }

  Future<String?> _pickSpanishLocale() async {
    final locales = await _speech.locales();
    final spanish = locales
        .where((l) => l.localeId.toLowerCase().startsWith('es'))
        .map((l) => l.localeId)
        .toList();
    if (spanish.isEmpty) return null;
    for (final preferred in ['es_VE', 'es_ES', 'es_US', 'es_MX']) {
      final match = spanish.where(
        (id) => id.replaceAll('-', '_').toLowerCase() == preferred.toLowerCase(),
      );
      if (match.isNotEmpty) return match.first;
    }
    return spanish.first;
  }

  void _onError(SpeechRecognitionError error) {
    final message = error.errorMsg;
    developer.log('Error: $message', name: 'OnDeviceSpeechService');
    if (_benignErrors.contains(message)) return;
    _lastFailure = message;
    _controller?.addError(SpeechUnavailableException(message));
  }

  @override
  Stream<String> startListening() {
    _controller?.close();
    final controller = StreamController<String>();
    _controller = controller;

    () async {
      if (!await isAvailable()) {
        controller.addError(SpeechUnavailableException(_lastFailure ?? 'on_device_unavailable'));
        return;
      }
      try {
        await _speech.listen(
          onResult: (result) {
            if (!controller.isClosed) controller.add(result.recognizedWords);
          },
          listenOptions: SpeechListenOptions(
            onDevice: true,
            partialResults: true,
            cancelOnError: true,
            listenMode: ListenMode.confirmation,
            localeId: _localeId,
          ),
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 5),
        );
      } catch (e) {
        _lastFailure = 'listen_exception';
        if (!controller.isClosed) controller.addError(SpeechUnavailableException(e));
      }
    }();

    return controller.stream;
  }

  @override
  Future<void> stopListening() async {
    try {
      await _speech.stop();
    } catch (e) {
      developer.log('Error al parar', name: 'OnDeviceSpeechService', error: e);
    }
  }

  Future<void> dispose() async {
    await _controller?.close();
    _controller = null;
    await _speech.cancel();
  }
}
