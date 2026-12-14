import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:typed_data';

import '../config/image_reader_config.dart';
import '../errors/app_error.dart';
import '../errors/error_category.dart';
import '../errors/error_codes.dart';
import '../models/image_chat_turn.dart';
import '../models/image_description.dart';
import '../prompts/image_reader_prompt.dart';
import 'llm/llm_client.dart';
import 'llm/llm_client_factory.dart';
import 'llm/llm_config.dart';
import 'llm/llm_request.dart';

/// Lector de fotos con IA (Funcionalidad 6.4): prompt + parseo
///
/// El transporte (proveedor, HTTP, errores) está en [LLMClient]. Este
/// servicio solo decide QUÉ se pide:
/// - [describeImage]: tipo de imagen + texto para leer en voz alta (Fase 1)
/// - [askAboutImage]: respuesta a una pregunta por voz sobre la foto (Fase 2)
///
/// Recibe bytes, no una foto de la galería: sirve para cualquier origen de
/// imagen (galería, cámara, captura de pantalla - Funcionalidad 6.5).
///
/// **Prompt caching:** las dos operaciones empiezan con el mismo prefijo
/// (system + imagen + instrucción) marcado como punto de caché. Las
/// preguntas sobre una foto ya descrita reutilizan la imagen cacheada
/// (Anthropic: ~10% del coste de entrada y menos latencia). Para que la
/// caché funcione, hay que enviar exactamente los mismos bytes de imagen.
///
/// Errores: lanza [AppError] con códigos `VISION_*` y mensajes del lector
/// de fotos (ver [_adaptError]).
class ImageReaderService {
  final LLMClient _client;
  final String _systemPrompt;
  final String _userInstruction;

  ImageReaderService({
    required LLMClient client,
    String systemPrompt = ImageReaderPrompt.system,
    String userInstruction = ImageReaderPrompt.userInstruction,
  })  : _client = client,
        _systemPrompt = systemPrompt,
        _userInstruction = userInstruction;

  /// Servicio con el proveedor configurado para el lector (`VISION_*`)
  factory ImageReaderService.fromConfig() =>
      ImageReaderService(client: LLMClientFactory.create(LLMUse.imageReading));

  String get providerName => _client.providerName;

  /// Interpreta una imagen JPEG y devuelve un texto listo para TTS.
  ///
  /// Lanza [AppError] (categoría `llm`) si:
  /// - Falta la API key (`VISION_API_KEY_MISSING`, no reintentable)
  /// - La API falla (`VISION_REQUEST_FAILED`, `LLM_TIMEOUT`, `LLM_RATE_LIMIT_EXCEEDED`...)
  /// - La respuesta no tiene texto utilizable (`VISION_EMPTY_RESPONSE`)
  Future<ImageDescription> describeImage(Uint8List jpegBytes) async {
    developer.log(
      'Describing image (${jpegBytes.length} bytes) with $providerName',
      name: 'ImageReaderService',
    );

    try {
      final response = await _client.complete(LLMRequest(
        system: _systemPrompt,
        messages: [_imageMessage(jpegBytes)],
        maxTokens: ImageReaderConfig.maxOutputTokens,
        timeout: ImageReaderConfig.requestTimeout,
        effort: ImageReaderConfig.effort,
      ));

      final description = ImageDescription.fromModelResponse(response.text);
      if (description == null) {
        throw _emptyResponse('describe', response.stopReason);
      }
      developer.log(
        'Image described as ${description.kind}',
        name: 'ImageReaderService',
      );
      return description;
    } catch (e, stackTrace) {
      throw _adaptError(e, stackTrace, isQuestion: false);
    }
  }

  /// Responde una pregunta por voz sobre una imagen ya descrita.
  ///
  /// [description] es la descripción inicial (primer turno del asistente) y
  /// [history] las preguntas anteriores sobre la misma foto, de la más
  /// antigua a la más reciente. Solo se envían los últimos
  /// `ImageReaderConfig.maxHistoryTurns` turnos.
  ///
  /// Devuelve el texto de la respuesta, listo para TTS.
  /// Lanza [AppError] igual que [describeImage].
  Future<String> askAboutImage(
    Uint8List jpegBytes, {
    required ImageDescription description,
    required List<ImageChatTurn> history,
    required String question,
  }) async {
    developer.log(
      'Asking about image (${history.length} previous turns) with $providerName',
      name: 'ImageReaderService',
    );

    final recent = history.length > ImageReaderConfig.maxHistoryTurns
        ? history.sublist(history.length - ImageReaderConfig.maxHistoryTurns)
        : history;

    try {
      final response = await _client.complete(LLMRequest(
        system: _systemPrompt,
        messages: [
          // Mismo prefijo que describeImage → lectura de caché
          _imageMessage(jpegBytes),
          LLMMessage.assistant(jsonEncode({
            'kind': description.kind.wireName,
            'text': description.spokenText,
          })),
          for (final turn in recent) ...[
            LLMMessage.user(turn.question),
            LLMMessage.assistant(jsonEncode({'text': turn.answer})),
          ],
          LLMMessage.user(question),
        ],
        maxTokens: ImageReaderConfig.maxAnswerTokens,
        timeout: ImageReaderConfig.requestTimeout,
        effort: ImageReaderConfig.effort,
      ));

      final answer = ImageDescription.fromModelResponse(response.text);
      if (answer == null) {
        throw _emptyResponse('answer', response.stopReason);
      }
      return answer.spokenText;
    } catch (e, stackTrace) {
      throw _adaptError(e, stackTrace, isQuestion: true);
    }
  }

  void dispose() => _client.dispose();

  /// Primer mensaje: imagen + instrucción, con punto de caché al final.
  ///
  /// Debe ser idéntico en [describeImage] y [askAboutImage].
  LLMMessage _imageMessage(Uint8List jpegBytes) => LLMMessage(
        role: LLMRole.user,
        content: [LLMImage(jpegBytes), LLMText(_userInstruction)],
        cacheBreakpoint: true,
      );

  AppError _emptyResponse(String operation, String? stopReason) => AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.visionEmptyResponse,
        technicalMessage:
            '$providerName returned no usable text ($operation, stop=$stopReason)',
        userMessage: '',
        canRetry: true,
      );

  AppError _adaptError(
    Object error,
    StackTrace stackTrace, {
    required bool isQuestion,
  }) =>
      adaptVisionError(error, stackTrace, isQuestion: isQuestion, providerName: providerName);

  /// Traduce los códigos genéricos de la capa de IA a los del lector de
  /// fotos, para que los mensajes hablen de "la foto" y no "el asistente".
  /// También lo usa la lectura de Salud.
  static AppError adaptVisionError(
    Object error,
    StackTrace stackTrace, {
    required bool isQuestion,
    required String providerName,
  }) {
    if (error is! AppError) {
      return AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.visionRequestFailed,
        technicalMessage: '$providerName unexpected error: $error',
        userMessage: '',
        canRetry: true,
        stackTrace: stackTrace,
      );
    }

    String code = error.code;
    String userMessage = error.userMessage;
    switch (error.code) {
      case ErrorCodes.llmApiKeyMissing:
        code = ErrorCodes.visionApiKeyMissing;
        break;
      case ErrorCodes.llmRequestFailed:
        code = ErrorCodes.visionRequestFailed;
        if (isQuestion) {
          userMessage = 'No pude responder tu pregunta. '
              'Intenta de nuevo en unos momentos.';
        }
        break;
      case ErrorCodes.visionEmptyResponse:
        if (isQuestion) {
          userMessage = 'No encontré una respuesta. '
              'Prueba a preguntar con otras palabras.';
        }
        break;
      case ErrorCodes.llmRateLimitExceeded:
        userMessage =
            'El lector de fotos está ocupado. Espera un momento e intenta de nuevo.';
        break;
      case ErrorCodes.llmTimeout:
        userMessage = 'El lector de fotos tardó demasiado. Intenta de nuevo.';
        break;
    }

    if (code == error.code && userMessage == error.userMessage) return error;
    return AppError(
      category: error.category,
      code: code,
      technicalMessage: error.technicalMessage,
      userMessage: userMessage,
      canRetry: error.canRetry,
      stackTrace: error.stackTrace ?? stackTrace,
      timestamp: error.timestamp,
    );
  }
}
