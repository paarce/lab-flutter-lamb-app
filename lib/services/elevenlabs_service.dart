import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:mic_stream/mic_stream.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/secrets.dart';
import '../utils/pcm_resampler.dart';

/// No se pudo llegar al servicio de reconocimiento de voz (sin internet, red
/// muy lenta o servidor inalcanzable). No es un fallo del usuario: el provider
/// avisa y ofrece la alternativa sin conexión.
class SpeechUnavailableException implements Exception {
  const SpeechUnavailableException([this.cause]);

  final Object? cause;

  /// ¿Es [error] un fallo de red (y no, por ejemplo, del micrófono)?
  static bool isNetworkError(Object error) =>
      error is SocketException ||
      error is TimeoutException ||
      error is WebSocketException ||
      error is HandshakeException ||
      error is HttpException;

  @override
  String toString() => 'SpeechUnavailableException($cause)';
}

/// Motor de reconocimiento de voz que entrega texto mientras se habla
abstract class SpeechRecognizer {
  /// Emite el texto reconocido hasta ahora. Un error en el stream indica que
  /// el motor no está disponible.
  Stream<String> startListening();

  /// Pide la transcripción final (el stream sigue abierto hasta que se cancele)
  Future<void> stopListening();
}

/// Service for Speech-to-Text (STT) using ElevenLabs Scribe v2 API
///
/// Características:
/// - Ultra-baja latencia (150ms) para comandos de voz en tiempo real
/// - Soporte para 90+ idiomas incluido español
/// - Precisión excelente para usuario adulto mayor
/// - WebSocket para streaming realtime
///
/// NOTA: Para Text-to-Speech (TTS), usa TTSFactory en lugar de este servicio.
/// Esto mantiene separadas las responsabilidades: ElevenLabs para STT, flutter_tts para TTS.
class ElevenLabsService implements SpeechRecognizer {
  static const String _baseUrl = 'wss://api.elevenlabs.io/v1/speech-to-text';

  /// Tiempo máximo para conectar. Con internet lento, esperar más no ayuda:
  /// es mejor avisar al usuario y ofrecer la alternativa sin conexión.
  static const Duration connectTimeout = Duration(seconds: 6);

  /// Se llama cuando la conexión y el micrófono ya están listos: a partir de
  /// ese momento lo que el usuario diga se está oyendo.
  void Function()? onConnected;

  WebSocketChannel? _channel;
  bool _isListening = false;
  StreamSubscription? _subscription;

  // Stream de audio del micrófono
  Stream<Uint8List>? _micStream;
  StreamSubscription<Uint8List>? _audioSubscription;

  /// Inicia grabación y reconocimiento de voz en tiempo real
  ///
  /// Retorna un Stream que emite fragmentos de texto conforme se reconoce
  /// Debe ser escuchado continuamente hasta que se llame [stopListening]
  @override
  Stream<String> startListening() async* {
    if (_isListening) {
      developer.log(
        'Ya hay un reconocimiento activo',
        name: 'ElevenLabsService',
      );
      return;
    }

    try {
      _isListening = true;

      developer.log('Starting ElevenLabs Scribe connection', name: 'ElevenLabsService');

      // Conectar a WebSocket de ElevenLabs con autenticación correcta
      // Según docs: https://elevenlabs.io/docs/api-reference/speech-to-text/v-1-speech-to-text-realtime
      // Autenticación: Header 'xi-api-key' (NO query param)
      final wsUrl = Uri.parse('$_baseUrl/realtime?language_code=es');

      // Usar IOWebSocketChannel para agregar header de autenticación
      final client = HttpClient()..connectionTimeout = connectTimeout;
      final socket = await WebSocket.connect(
        wsUrl.toString(),
        headers: {
          'xi-api-key': Secrets.elevenLabsApiKey,
        },
        customClient: client,
      ).timeout(connectTimeout + const Duration(seconds: 2));

      // El usuario soltó el botón mientras se conectaba: no abrir el micrófono
      if (!_isListening) {
        await socket.close();
        return;
      }

      _channel = IOWebSocketChannel(socket);

      developer.log('WebSocket connected', name: 'ElevenLabsService');

      // Listener de errores del WebSocket
      socket.done.then((_) {
        developer.log('WebSocket closed by server', name: 'ElevenLabsService');
      }).catchError((error) {
        developer.log(
          'WebSocket error',
          name: 'ElevenLabsService',
          error: error,
        );
      });

      try {
        _micStream = await MicStream.microphone(
          sampleRate: 16000, // ElevenLabs requiere 16kHz
          channelConfig: ChannelConfig.CHANNEL_IN_MONO,
          audioFormat: AudioFormat.ENCODING_PCM_16BIT,
        );

        developer.log('Microphone started', name: 'ElevenLabsService');

        // En iOS el micrófono entrega 48 kHz aunque se pidan 16 kHz. Se lee la
        // frecuencia real (disponible al llegar el primer audio) y se convierte
        // a 16 kHz antes de enviar; los fragmentos previos esperan en cola.
        PcmResampler? resampler;
        var rateRequested = false;
        final pending = <Uint8List>[];

        void sendAudio(Uint8List pcm16k) {
          if (_channel == null || pcm16k.isEmpty) return;
          try {
            _channel!.sink.add(json.encode({
              'message_type': 'input_audio_chunk',
              'audio_base_64': base64Encode(pcm16k),
              'commit': false,
              'sample_rate': 16000,
            }));
          } catch (sendError) {
            developer.log(
              'Error sending audio chunk',
              name: 'ElevenLabsService',
              error: sendError,
            );
          }
        }

        Future<void> resolveSourceRate() async {
          var rate = 16000;
          try {
            rate = await MicStream.sampleRate.timeout(const Duration(seconds: 3));
          } catch (e) {
            developer.log(
              'No se pudo leer la frecuencia real del micrófono; se asume 16 kHz',
              name: 'ElevenLabsService',
              error: e,
            );
          }
          developer.log(
            'Frecuencia real del micrófono: $rate Hz (se envía a 16000 Hz)',
            name: 'ElevenLabsService',
          );
          final r = PcmResampler(sourceRate: rate, targetRate: 16000);
          resampler = r;
          for (final chunk in pending) {
            sendAudio(r.process(chunk));
          }
          pending.clear();
        }

        // Enviar chunks de audio al WebSocket
        _audioSubscription = _micStream!.listen(
          (Uint8List audioChunk) {
            final r = resampler;
            if (r == null) {
              pending.add(audioChunk);
              if (!rateRequested) {
                rateRequested = true;
                resolveSourceRate();
              }
              return;
            }
            sendAudio(r.process(audioChunk));
          },
          onError: (error) {
            developer.log(
              'Audio stream error',
              name: 'ElevenLabsService',
              error: error,
            );
          },
          onDone: () {
            developer.log('Audio stream ended', name: 'ElevenLabsService');
          },
        );
      } catch (micError) {
        developer.log(
          'Failed to start microphone',
          name: 'ElevenLabsService',
          error: micError,
        );
        throw Exception('No se pudo iniciar el micrófono: $micError');
      }

      onConnected?.call();

      // Escuchar mensajes del servidor (transcripciones)
      yield* _channel!.stream.map<String>((dynamic message) {
        try {
          final data = json.decode(message as String);

          // Verificar si hay errores
          if (data['error'] != null) {
            developer.log(
              'ElevenLabs error: ${data['error']}',
              name: 'ElevenLabsService',
            );
          }

          // ElevenLabs Scribe envía fragmentos bajo "transcript" o "text"
          final transcript = data['transcript'] ?? data['text'] ?? '';

          if (transcript.isNotEmpty) {
            developer.log('Transcription: "$transcript"', name: 'ElevenLabsService');
          }

          return transcript;
        } catch (e) {
          developer.log(
            'Error parsing message',
            name: 'ElevenLabsService',
            error: e,
          );
          return '';
        }
      });
    } catch (e, stackTrace) {
      _isListening = false;

      developer.log(
        'Failed to start voice recognition',
        name: 'ElevenLabsService',
        error: e,
        stackTrace: stackTrace,
      );

      if (SpeechUnavailableException.isNetworkError(e)) {
        throw SpeechUnavailableException(e);
      }
      yield ''; // Emitir vacío para señalar error
    }
  }

  /// Detiene el reconocimiento de voz activo
  @override
  Future<void> stopListening() async {
    try {
      _isListening = false;

      // Detener stream de audio del micrófono
      await _audioSubscription?.cancel();
      _audioSubscription = null;
      _micStream = null;

      developer.log('Microphone stopped', name: 'ElevenLabsService');

      // Enviar mensaje de commit para obtener transcripción final
      if (_channel != null) {
        try {
          final commitMessageMap = {
            'message_type': 'input_audio_chunk',
            'audio_base_64': '',
            'commit': true,
            'sample_rate': 16000,
          };

          final commitMessage = json.encode(commitMessageMap);

          _channel!.sink.add(commitMessage);

          developer.log('Commit sent, waiting for final transcription', name: 'ElevenLabsService');

          // ⚠️ NO CERRAR EL WEBSOCKET AQUÍ
          // El stream sigue escuchando y recibirá la transcripción
          // Se cerrará automáticamente cuando el provider cancele la suscripción
        } catch (commitError) {
          developer.log(
            'Error sending commit',
            name: 'ElevenLabsService',
            error: commitError,
          );
        }
      }
    } catch (e) {
      developer.log(
        'Error stopping listening',
        name: 'ElevenLabsService',
        error: e,
      );
    }
  }

  /// Verifica si el audio contiene actividad (no es silencio)
  ///
  /// Calcula el nivel promedio de amplitud del chunk.
  /// PCM 16-bit: valores entre -32768 y 32767
  /// Silencio absoluto: todos los bytes son 0
  bool _hasAudioActivity(Uint8List audioChunk) {
    if (audioChunk.isEmpty) return false;

    // Calcular valor absoluto promedio de los bytes
    int sum = 0;
    for (final byte in audioChunk) {
      sum += byte.abs();
    }

    final average = sum / audioChunk.length;

    // Si el promedio es muy bajo, es probablemente silencio
    // Umbral arbitrario: 10 (en escala de 0-255)
    return average > 10;
  }

  /// Limpia recursos
  Future<void> dispose() async {
    developer.log('Disposing resources', name: 'ElevenLabsService');

    // Detener audio
    await _audioSubscription?.cancel();
    _audioSubscription = null;
    _micStream = null;

    // Cerrar WebSocket
    await _channel?.sink.close();
    _channel = null;

    _isListening = false;

    developer.log('Resources disposed', name: 'ElevenLabsService');
  }
}
