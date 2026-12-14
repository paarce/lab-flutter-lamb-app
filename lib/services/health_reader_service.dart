import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:typed_data';

import '../config/image_reader_config.dart';
import '../errors/app_error.dart';
import '../errors/error_category.dart';
import '../errors/error_codes.dart';
import '../models/health_reading.dart';
import '../models/image_chat_turn.dart';
import '../models/image_description.dart';
import '../prompts/health_reader_prompt.dart';
import 'image_reader_service.dart';
import 'llm/llm_client.dart';
import 'llm/llm_client_factory.dart';
import 'llm/llm_config.dart';
import 'llm/llm_request.dart';

/// Lectura con IA de informes, recetas y medicinas (Funcionalidad 13.1 / 13.2)
///
/// Mismo transporte y proveedor que el lector de fotos (`VISION_*`, ver
/// ADR-001); cambian las instrucciones ([HealthReaderPrompt]) y la respuesta,
/// que dice si se lee con seguridad y, si no, por qué ([HealthReading]).
///
/// Las preguntas reenvían la misma foto y las mismas instrucciones para
/// aprovechar la caché del proveedor, como en el lector de fotos.
class HealthReaderService {
  final LLMClient _client;

  HealthReaderService({required LLMClient client}) : _client = client;

  factory HealthReaderService.fromConfig() =>
      HealthReaderService(client: LLMClientFactory.create(LLMUse.imageReading));

  String get providerName => _client.providerName;

  /// Lee la foto. Lanza [AppError] (códigos `VISION_*`) si la IA falla.
  Future<HealthReading> read(Uint8List jpegBytes, HealthSubject subject) async {
    developer.log(
      'Reading ${subject.name} (${jpegBytes.length} bytes) with $providerName',
      name: 'HealthReaderService',
    );
    try {
      final response = await _client.complete(LLMRequest(
        system: HealthReaderPrompt.system(subject),
        messages: [_imageMessage(jpegBytes, subject)],
        maxTokens: ImageReaderConfig.maxOutputTokens,
        timeout: ImageReaderConfig.requestTimeout,
        effort: ImageReaderConfig.effort,
      ));
      final reading = HealthReading.fromModelResponse(response.text);
      if (reading == null) throw _emptyResponse('read', response.stopReason);
      developer.log('Read: $reading', name: 'HealthReaderService');
      return reading;
    } catch (e, stackTrace) {
      throw ImageReaderService.adaptVisionError(e, stackTrace, isQuestion: false, providerName: providerName);
    }
  }

  /// Responde una pregunta por voz sobre lo leído. Devuelve el texto para TTS.
  Future<String> ask(
    Uint8List jpegBytes, {
    required HealthSubject subject,
    required HealthReading reading,
    required List<ImageChatTurn> history,
    required String question,
  }) async {
    final recent = history.length > ImageReaderConfig.maxHistoryTurns
        ? history.sublist(history.length - ImageReaderConfig.maxHistoryTurns)
        : history;
    try {
      final response = await _client.complete(LLMRequest(
        system: HealthReaderPrompt.system(subject),
        messages: [
          _imageMessage(jpegBytes, subject),
          LLMMessage.assistant(reading.toWireJson()),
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
      if (answer == null) throw _emptyResponse('answer', response.stopReason);
      return answer.spokenText;
    } catch (e, stackTrace) {
      throw ImageReaderService.adaptVisionError(e, stackTrace, isQuestion: true, providerName: providerName);
    }
  }

  void dispose() => _client.dispose();

  /// Primer mensaje: foto + instrucción, con punto de caché. Idéntico en
  /// [read] y [ask].
  LLMMessage _imageMessage(Uint8List jpegBytes, HealthSubject subject) => LLMMessage(
        role: LLMRole.user,
        content: [LLMImage(jpegBytes), LLMText(HealthReaderPrompt.userInstruction(subject))],
        cacheBreakpoint: true,
      );

  AppError _emptyResponse(String operation, String? stopReason) => AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.visionEmptyResponse,
        technicalMessage: '$providerName returned no usable text ($operation, stop=$stopReason)',
        userMessage: '',
        canRetry: true,
      );
}
