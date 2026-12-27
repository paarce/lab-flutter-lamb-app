import 'dart:convert';
import 'dart:developer' as developer;

import 'package:http/http.dart' as http;

import '../llm_client.dart';
import '../llm_errors.dart';
import '../llm_request.dart';
import '../llm_response.dart';

/// [LLMClient] para APIs compatibles con OpenAI
///
/// Un solo cliente sirve para cualquier proveedor que implemente
/// `POST {baseUrl}/chat/completions` (imágenes como `image_url`):
/// - OpenAI (gpt-4.1-mini...)
/// - DeepSeek (modelos Flash con visión)
/// - Gemini (endpoint de compatibilidad OpenAI)
/// - OpenRouter
/// - Ollama local (qwen2.5vl, llama3.2-vision, gemma3...) - sin API key
///
/// `cacheBreakpoint` se ignora: OpenAI cachea prefijos automáticamente y el
/// resto de proveedores no tiene un equivalente común. `effort` solo se envía
/// (como `reasoning_effort`) si [sendReasoningEffort] está activo: Gemini lo
/// necesita porque sus modelos razonan siempre y no se puede apagar.
class OpenAICompatibleLLMClient implements LLMClient {
  final http.Client _httpClient;
  final String _baseUrl;
  final String _apiKey;
  final String _model;

  /// Ollama y otros servidores locales no requieren API key
  final bool _requiresApiKey;

  /// Envía `reasoning_effort` (Gemini). Sin `effort` en la petición, `low`.
  final bool _sendReasoningEffort;

  /// Tokens extra sobre `max_tokens`: en Gemini el razonamiento cuenta dentro
  /// del límite y, si se agota pensando, la respuesta llega vacía.
  final int _reasoningHeadroom;

  /// Margen que se le da a Gemini para razonar
  static const int geminiHeadroomTokens = 1500;

  OpenAICompatibleLLMClient({
    required String baseUrl,
    required String model,
    String apiKey = '',
    bool sendReasoningEffort = false,
    int reasoningHeadroomTokens = 0,
    http.Client? httpClient,
  })  : _sendReasoningEffort = sendReasoningEffort,
        _reasoningHeadroom = reasoningHeadroomTokens,
        _baseUrl = baseUrl.endsWith('/')
            ? baseUrl.substring(0, baseUrl.length - 1)
            : baseUrl,
        _apiKey = apiKey,
        _model = model,
        _requiresApiKey = !_isLocalUrl(baseUrl),
        _httpClient = httpClient ?? http.Client();

  @override
  String get providerName =>
      _sendReasoningEffort ? 'gemini:$_model' : 'openai_compatible:$_model';

  @override
  Future<LLMResponse> complete(LLMRequest request) async {
    if (_model.isEmpty ||
        (_requiresApiKey && (_apiKey.isEmpty || _apiKey.startsWith('YOUR_')))) {
      throw LLMErrors.apiKeyMissing(providerName);
    }

    try {
      final response = await _httpClient
          .post(
            Uri.parse('$_baseUrl/chat/completions'),
            headers: {
              'Content-Type': 'application/json',
              if (_apiKey.isNotEmpty) 'Authorization': 'Bearer $_apiKey',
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
      final choices = json['choices'] as List<dynamic>? ?? const [];
      final first = choices.isEmpty ? null : choices.first as Map<String, dynamic>;
      final text = first?['message']?['content'] as String? ?? '';
      final stopReason = first?['finish_reason'] as String?;

      final usageJson = json['usage'] as Map<String, dynamic>? ?? const {};
      final cached = _int(usageJson['prompt_tokens_details']?['cached_tokens']);
      final usage = LLMUsage(
        inputTokens: _int(usageJson['prompt_tokens']) - cached,
        outputTokens: _int(usageJson['completion_tokens']),
        cacheReadTokens: cached,
      );

      developer.log(
        '$providerName stop=$stopReason $usage',
        name: 'OpenAICompatibleLLMClient',
      );
      return LLMResponse(text: text, stopReason: stopReason, usage: usage);
    } catch (e, stackTrace) {
      developer.log(
        'Request failed at $_baseUrl',
        name: 'OpenAICompatibleLLMClient',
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
      'max_tokens': request.maxTokens + _reasoningHeadroom,
      if (_sendReasoningEffort)
        'reasoning_effort': (request.effort ?? LLMEffort.low).name,
      'messages': [
        if (system != null && system.isNotEmpty)
          {'role': 'system', 'content': system},
        for (final message in request.messages) _encodeMessage(message),
      ],
    };
  }

  Map<String, dynamic> _encodeMessage(LLMMessage message) {
    final role = message.role == LLMRole.user ? 'user' : 'assistant';
    final onlyText = message.content.every((c) => c is LLMText);

    // Texto plano como string: algunos servidores (Ollama) no aceptan
    // arrays en mensajes del asistente
    if (onlyText) {
      return {
        'role': role,
        'content': message.content.map((c) => (c as LLMText).text).join('\n'),
      };
    }

    return {
      'role': role,
      'content': [
        for (final content in message.content)
          switch (content) {
            LLMText(:final text) => {'type': 'text', 'text': text},
            LLMImage(:final bytes, :final mediaType) => {
                'type': 'image_url',
                'image_url': {
                  'url': 'data:$mediaType;base64,${base64Encode(bytes)}',
                },
              },
          },
      ],
    };
  }

  static int _int(Object? value) => value is int ? value : 0;

  @override
  void dispose() => _httpClient.close();

  /// URLs de red local (Ollama en el ordenador de desarrollo)
  static bool _isLocalUrl(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '10.0.2.2' || // Host desde el emulador Android
        host.startsWith('192.168.') ||
        host.startsWith('10.') ||
        host.endsWith('.local');
  }
}
