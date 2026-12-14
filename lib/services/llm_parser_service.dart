import 'dart:convert';
import 'dart:developer' as developer;

import '../models/command.dart';
import '../prompts/llm_system_prompt.dart';
import 'llm/llm_client.dart';
import 'llm/llm_client_factory.dart';
import 'llm/llm_config.dart';
import 'llm/llm_request.dart';
import 'llm_command_cache.dart';

/// Parser de comandos de voz con IA (fallback del parser de keywords)
///
/// Extrae comandos estructurados de lenguaje natural en español. El
/// transporte (proveedor, modelo, HTTP) está en [LLMClient]; por defecto
/// Claude Haiku 5.5, configurable con `COMMANDS_LLM_*` (ver `LLMConfig`).
///
/// Características:
/// - Timeout de 3 segundos máximo
/// - Cache de respuestas exitosas
/// - Prompt de sistema cacheado en el proveedor (menos latencia y coste)
/// - Retorna `null` en caso de error (no lanza excepciones): el parser de
///   voz no muestra diálogos de error, a propósito
class LLMParserService {
  /// Timeout máximo para la llamada a la IA
  static const Duration _timeout = Duration(seconds: 3);

  /// Límite de tokens de salida.
  ///
  /// La respuesta es un JSON corto, pero Claude Haiku 5.5 razona por
  /// defecto y el razonamiento cuenta para este límite: hay margen para no
  /// cortar la respuesta.
  static const int _maxTokens = 512;

  final LLMClient _client;

  /// Cache de comandos
  final LLMCommandCache _cache;

  /// Constructor con inyección de dependencias
  LLMParserService({
    LLMClient? client,
    LLMCommandCache? cache,
  })  : _client = client ?? LLMClientFactory.create(LLMUse.voiceCommands),
        _cache = cache ?? LLMCommandCache();

  /// Parsea un transcript con la IA
  ///
  /// Retorna `null` si:
  /// - API key no configurada
  /// - Error de red/timeout
  /// - Respuesta inválida del modelo
  Future<VoiceCommand?> parse(String transcript) async {
    if (transcript.trim().isEmpty) {
      return null;
    }

    final cached = _cache.get(transcript);
    if (cached != null) {
      developer.log('Cache hit for: "$transcript"', name: 'LLMParserService');
      return cached;
    }

    try {
      developer.log(
        'Calling ${_client.providerName} for: "$transcript"',
        name: 'LLMParserService',
      );

      final response = await _client.complete(LLMRequest(
        system: LLMSystemPrompt.prompt,
        cacheSystem: true,
        messages: [LLMMessage.user(transcript)],
        maxTokens: _maxTokens,
        timeout: _timeout,
        effort: LLMEffort.low,
      ));

      final command = _parseResponse(response.text, transcript);
      if (command != null && command.type != CommandType.unknown) {
        // Cachear solo comandos válidos (no unknown)
        _cache.put(transcript, command);
      }
      return command;
    } catch (e, stackTrace) {
      developer.log(
        'Error parsing with LLM',
        name: 'LLMParserService',
        error: e,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Parsea la respuesta JSON del modelo a un VoiceCommand
  VoiceCommand? _parseResponse(String response, String originalText) {
    try {
      final jsonStr = _extractJson(response);
      if (jsonStr == null) {
        developer.log(
          'Could not extract JSON from response: $response',
          name: 'LLMParserService',
        );
        return null;
      }

      final json = jsonDecode(jsonStr) as Map<String, dynamic>;
      final typeStr = json['type'] as String?;
      final params = json['params'] as Map<String, dynamic>?;
      if (typeStr == null) return null;

      final commandType = _mapTypeToCommand(typeStr);
      developer.log(
        'Parsed LLM command: $commandType with params: $params',
        name: 'LLMParserService',
      );

      return VoiceCommand.now(
        type: commandType,
        originalText: originalText,
        parameters: params,
      );
    } catch (e) {
      developer.log(
        'Failed to parse model response',
        name: 'LLMParserService',
        error: e,
      );
      return null;
    }
  }

  /// Extrae JSON de una respuesta que puede tener texto extra
  String? _extractJson(String response) {
    // Buscar el primer { y último }
    final start = response.indexOf('{');
    final end = response.lastIndexOf('}');

    if (start == -1 || end == -1 || end < start) {
      return null;
    }

    return response.substring(start, end + 1);
  }

  /// Mapea string de tipo a CommandType enum
  CommandType _mapTypeToCommand(String type) {
    switch (type.toLowerCase()) {
      // Asistencia
      case 'request_help':
        return CommandType.requestHelp;
      case 'share_screen':
        return CommandType.shareScreen;
      case 'open_image_reader':
        return CommandType.openImageReader;

      // Salud
      case 'read_health_document':
        return CommandType.readHealthDocument;
      case 'read_medicine':
        return CommandType.readMedicine;
      case 'open_health_photos':
        return CommandType.openHealthPhotos;

      // WhatsApp
      case 'open_chat':
        return CommandType.openWhatsApp;
      case 'open_whatsapp_all':
        return CommandType.openWhatsAppAll;
      case 'whatsapp_unread':
        return CommandType.whatsAppUnread;

      // Interfaz
      case 'toggle_contrast':
        return CommandType.toggleContrast;

      // Audio
      case 'volume_up':
        return CommandType.adjustVolumeUp;
      case 'volume_down':
        return CommandType.adjustVolumeDown;
      case 'volume_max':
        return CommandType.setVolumeMax;
      case 'volume_min':
        return CommandType.setVolumeMin;

      // Información
      case 'tutorial':
        return CommandType.playTutorial;
      case 'list_commands':
        return CommandType.listCommands;

      // Sistema (NUEVO)
      case 'get_time':
        return CommandType.getTime;
      case 'get_date':
        return CommandType.getDate;
      case 'get_battery':
        return CommandType.getBatteryLevel;
      case 'search_app':
        return CommandType.searchOnApp;
      case 'start_the_day':
        return CommandType.startTheDay;
      case 'open_menu_option':
        return CommandType.openMenuOption;
      case 'check_app_update':
        return CommandType.checkAppUpdate;
      case 'install_app_update':
        return CommandType.installAppUpdate;
      case 'reset_mobile_data':
        return CommandType.resetMobileData;

      // Social (NUEVO)
      case 'thank_you':
        return CommandType.thankYou;
      case 'goodbye':
        return CommandType.goodbye;

      // Rechazo de conversaciones (NUEVO)
      case 'conversation_rejected':
        return CommandType.conversationRejected;

      // Control
      case 'cancel':
        return CommandType.cancel;

      default:
        return CommandType.unknown;
    }
  }

  /// Limpia el cache
  void clearCache() {
    _cache.clear();
  }

  /// Libera el cliente de IA
  void dispose() {
    _client.dispose();
  }
}
