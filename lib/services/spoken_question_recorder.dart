import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config/image_reader_config.dart';
import 'connectivity_service.dart';
import 'elevenlabs_service.dart';

/// Por qué no se pudo empezar a grabar
enum RecorderStartResult {
  /// Grabando
  listening,

  /// Sin internet (la voz se transcribe con ElevenLabs)
  noInternet,

  /// Sin permiso de micrófono
  micDenied,

  /// El usuario soltó el botón mientras aparecía el permiso
  cancelled,
}

/// Graba una pregunta por voz ("mantén pulsado mientras hablas") y devuelve la
/// transcripción. La usa la lectura de Salud (13.1 / 13.2); es la misma lógica
/// que el lector de fotos (6.4).
///
/// [onChanged] avisa cuando cambia [isListening] o [liveTranscript];
/// [onUnavailable] cuando el servicio de voz se cae a mitad de la grabación.
class SpokenQuestionRecorder {
  final ElevenLabsService _speech;
  final ConnectivityService? _connectivity;
  final Future<bool> Function() _requestMicPermission;
  final Duration _transcriptGrace;

  VoidCallback? onChanged;
  VoidCallback? onUnavailable;

  SpokenQuestionRecorder({
    required ElevenLabsService speech,
    ConnectivityService? connectivity,
    Future<bool> Function()? requestMicPermission,
    Duration transcriptGrace = ImageReaderConfig.transcriptGrace,
  })  : _speech = speech,
        _connectivity = connectivity,
        _requestMicPermission = requestMicPermission ?? _defaultRequestMicPermission,
        _transcriptGrace = transcriptGrace;

  static Future<bool> _defaultRequestMicPermission() async =>
      (await Permission.microphone.request()).isGranted;

  StreamSubscription<String>? _subscription;
  String _liveTranscript = '';
  bool _listening = false;

  /// Se incrementa al empezar o cancelar: las operaciones de una grabación
  /// anterior lo comparan para saber si siguen vigentes
  int _token = 0;

  bool get isListening => _listening;
  String get liveTranscript => _liveTranscript;

  Future<RecorderStartResult> start() async {
    if (!(_connectivity?.isOnline ?? true)) return RecorderStartResult.noInternet;

    final token = ++_token;
    _listening = true;
    _liveTranscript = '';
    onChanged?.call();

    final granted = await _requestMicPermission();
    if (token != _token) return RecorderStartResult.cancelled;
    if (!granted) {
      _listening = false;
      onChanged?.call();
      return RecorderStartResult.micDenied;
    }

    developer.log('Listening for a question', name: 'SpokenQuestionRecorder');
    _subscription = _speech.startListening().listen(
      (transcript) {
        if (transcript.isEmpty || token != _token) return;
        _liveTranscript = transcript;
        onChanged?.call();
      },
      onError: (Object error) {
        developer.log('Speech stream error', name: 'SpokenQuestionRecorder', error: error);
        if (error is SpeechUnavailableException && token == _token) {
          _connectivity?.reportOffline();
          unawaited(cancel());
          onUnavailable?.call();
        }
      },
    );
    return RecorderStartResult.listening;
  }

  /// Deja de grabar y devuelve lo que se entendió ('' si nada), o `null` si se
  /// canceló mientras tanto
  Future<String?> finish() async {
    if (!_listening) return null;
    final token = _token;
    final subscription = _subscription;
    if (subscription == null) {
      // Aún esperando el permiso de micrófono
      await cancel();
      return null;
    }
    _listening = false;
    onChanged?.call();

    await _speech.stopListening();
    // La transcripción final llega unos instantes después
    await Future<void>.delayed(_transcriptGrace);
    unawaited(subscription.cancel());
    if (identical(_subscription, subscription)) _subscription = null;
    if (token != _token) return null;
    return _liveTranscript.trim();
  }

  Future<void> cancel() async {
    final wasRecording = _listening || _subscription != null;
    _token++;
    _listening = false;
    _liveTranscript = '';
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    onChanged?.call();
    if (wasRecording) await _speech.stopListening();
  }

  void dispose() {
    _token++;
    onChanged = null;
    onUnavailable = null;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
      unawaited(_speech.stopListening());
    }
  }
}
