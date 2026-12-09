import 'dart:convert';
import 'dart:developer' as developer;

import 'package:http/http.dart' as http;

import '../llm_client.dart';
import '../llm_config.dart';
import '../llm_errors.dart';
import '../llm_request.dart';
import '../llm_response.dart';

/// [LLMClient] para Claude (Anthropic Messages API)
///
/// - Imágenes en base64, bloques de respuesta leídos por `type` (los modelos
///   actuales pueden devolver bloques `thinking` antes del texto).
/// - Prompt caching: `cache_control` en el último bloque de los mensajes
///   marcados con `cacheBreakpoint` (y en el system si `cacheSystem`).
/// - `effort` va en `output_config` (Claude Haiku 5.5 razona por defecto).
class AnthropicLLMClient implements LLMClient {
  static const String _apiUrl = 'https://api.anthropic.com/v1/messages';
  static const String _apiVersion = '2023-06-01';

  final http.Client _httpClient;
  final String _apiKey;
  final String _model;

  AnthropicLLMClient({
    required String apiKey,
    String? model,
    http.Client? httpClient,
  })  : _apiKey = apiKey,
        _model = (model == null || model.isEmpty)
            ? LLMConfig.defaultAnthropicModel
            : model,
        _httpClient = httpClient ?? http.Client();

  @override
  String get providerName => 'anthropic:$_model';

  @override
  Future<LLMResponse> complete(LLMRequest request) async {
    if (_apiKey.isEmpty || _apiKey.startsWith('YOUR_')) {
      throw LLMErrors.apiKeyMissing(providerName);
    }

    try {
      final response = await _httpClient
          .post(
            Uri.parse(_apiUrl),
            headers: {
              'Content-Type': 'application/json',
              'x-api-key': _apiKey,
              'anthropic-version': _apiVersion,
            },
            body: jsonEncode(_buildBody(request)),
          )
          .timeout(request.timeout);

      if (response.statusCode != 200) {
        throw LLMErrors.fromHttpStatus(
          providerName,
          response.statusCode,
          response.body,
        );
      }

      final json =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final content = json['content'] as List<dynamic>? ?? const [];
      final text = content
          .whereType<Map<String, dynamic>>()
          .where((block) => block['type'] == 'text')
          .map((block) => block['text'] as String? ?? '')
          .join('\n');

      final usageJson = json['usage'] as Map<String, dynamic>? ?? const {};
      final usage = LLMUsage(
        inputTokens: _int(usageJson['input_tokens']),
        outputTokens: _int(usageJson['output_tokens']),
        cacheReadTokens: _int(usageJson['cache_read_input_tokens']),
        cacheWriteTokens: _int(usageJson['cache_creation_input_tokens']),
      );
      final stopReason = json['stop_reason'] as String?;

      developer.log(
        '$providerName stop=$stopReason $usage',
        name: 'AnthropicLLMClient',
      );
      return LLMResponse(text: text, stopReason: stopReason, usage: usage);
    } catch (e, stackTrace) {
      developer.log(
        'Request failed',
        name: 'AnthropicLLMClient',
        error: e,
        stackTrace: stackTrace,
      );
      throw LLMErrors.wrap(providerName, e, stackTrace);
    }
  }

  Map<String, dynamic> _buildBody(LLMRequest request) {
    final system = request.system;
    return {
      'model': _model,
      'max_tokens': request.maxTokens,
      if (system != null && system.isNotEmpty)
        'system': request.cacheSystem
            ? [
                {
                  'type': 'text',
                  'text': system,
                  'cache_control': {'type': 'ephemeral'},
                },
              ]
            : system,
      if (request.effort != null)
        'output_config': {'effort': request.effort!.name},
      'messages': [
        for (final message in request.messages) _encodeMessage(message),
      ],
    };
  }

  Map<String, dynamic> _encodeMessage(LLMMessage message) {
    final blocks = <Map<String, dynamic>>[
      for (final content in message.content) _encodeContent(content),
    ];
    if (message.cacheBreakpoint && blocks.isNotEmpty) {
      blocks.last['cache_control'] = {'type': 'ephemeral'};
    }
    return {
      'role': message.role == LLMRole.user ? 'user' : 'assistant',
      'content': blocks,
    };
  }

  Map<String, dynamic> _encodeContent(LLMContent content) {
    switch (content) {
      case LLMText(:final text):
        return {'type': 'text', 'text': text};
      case LLMImage(:final bytes, :final mediaType):
        return {
          'type': 'image',
          'source': {
            'type': 'base64',
            'media_type': mediaType,
            'data': base64Encode(bytes),
          },
        };
    }
  }

  static int _int(Object? value) => value is int ? value : 0;

  @override
  void dispose() => _httpClient.close();
}
