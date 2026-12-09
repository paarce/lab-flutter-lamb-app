import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_codes.dart';
import 'package:lamb/services/llm/implementations/openai_compatible_llm_client.dart';
import 'package:lamb/services/llm/llm_request.dart';

void main() {
  final imageBytes = Uint8List.fromList([9, 8, 7]);

  http.Response chatResponse(String content, {Map<String, dynamic>? usage}) =>
      http.Response.bytes(
        utf8.encode(jsonEncode({
          'choices': [
            {
              'message': {'role': 'assistant', 'content': content},
              'finish_reason': 'stop',
            },
          ],
          if (usage != null) 'usage': usage,
        })),
        200,
        headers: {'content-type': 'application/json'},
      );

  LLMRequest imageRequest() => LLMRequest(
        system: 'Sistema',
        messages: [
          LLMMessage(
            role: LLMRole.user,
            content: [LLMImage(imageBytes), const LLMText('Describe')],
            cacheBreakpoint: true,
          ),
          LLMMessage.assistant('Una foto.'),
          LLMMessage.user('¿De qué color?'),
        ],
        maxTokens: 100,
        timeout: const Duration(seconds: 5),
        effort: LLMEffort.low,
      );

  group('OpenAICompatibleLLMClient', () {
    test('posts to {baseUrl}/chat/completions with bearer token and data URL',
        () async {
      late http.Request captured;
      final client = OpenAICompatibleLLMClient(
        baseUrl: 'https://api.example.com/v1/',
        model: 'vision-mini',
        apiKey: 'key-123',
        httpClient: MockClient((request) async {
          captured = request;
          return chatResponse('Es un informe médico.');
        }),
      );

      final response = await client.complete(imageRequest());

      expect(
        captured.url.toString(),
        'https://api.example.com/v1/chat/completions',
      );
      expect(captured.headers['Authorization'], 'Bearer key-123');

      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['model'], 'vision-mini');
      expect(body.containsKey('output_config'), isFalse,
          reason: 'effort is Anthropic-only');

      final messages = body['messages'] as List;
      expect(messages[0], {'role': 'system', 'content': 'Sistema'});

      final userContent = messages[1]['content'] as List;
      final imagePart = userContent.firstWhere((p) => p['type'] == 'image_url');
      expect(
        imagePart['image_url']['url'],
        'data:image/jpeg;base64,${base64Encode(imageBytes)}',
      );
      expect(userContent.any((p) => p.containsKey('cache_control')), isFalse);

      // Turnos de solo texto como string (compatibilidad con Ollama)
      expect(messages[2], {'role': 'assistant', 'content': 'Una foto.'});
      expect(messages[3], {'role': 'user', 'content': '¿De qué color?'});

      expect(response.text, 'Es un informe médico.');
      expect(response.stopReason, 'stop');
    });

    test('parses usage with cached tokens', () async {
      final client = OpenAICompatibleLLMClient(
        baseUrl: 'https://api.example.com/v1',
        model: 'm',
        apiKey: 'k',
        httpClient: MockClient((_) async => chatResponse('ok', usage: {
              'prompt_tokens': 1000,
              'completion_tokens': 50,
              'prompt_tokens_details': {'cached_tokens': 800},
            })),
      );

      final response = await client.complete(imageRequest());
      expect(response.usage.inputTokens, 200);
      expect(response.usage.cacheReadTokens, 800);
      expect(response.usage.outputTokens, 50);
    });

    test('local Ollama URL works without API key', () async {
      late http.Request captured;
      final client = OpenAICompatibleLLMClient(
        baseUrl: 'http://192.168.1.50:11434/v1',
        model: 'qwen2.5vl',
        httpClient: MockClient((request) async {
          captured = request;
          return chatResponse('Un perro.');
        }),
      );

      final response = await client.complete(imageRequest());

      expect(captured.headers.containsKey('Authorization'), isFalse);
      expect(response.text, 'Un perro.');
    });

    test('remote URL without API key throws missing key error', () async {
      final client = OpenAICompatibleLLMClient(
        baseUrl: 'https://api.openai.com/v1',
        model: 'gpt-4.1-mini',
        httpClient: MockClient((_) async => chatResponse('x')),
      );

      await expectLater(
        client.complete(imageRequest()),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.llmApiKeyMissing)
            .having((e) => e.canRetry, 'canRetry', false)),
      );
    });

    test('missing model throws missing configuration error', () async {
      final client = OpenAICompatibleLLMClient(
        baseUrl: 'https://api.openai.com/v1',
        model: '',
        apiKey: 'key',
        httpClient: MockClient((_) async => chatResponse('x')),
      );

      await expectLater(
        client.complete(imageRequest()),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.llmApiKeyMissing)),
      );
    });

    test('empty choices returns empty text', () async {
      final client = OpenAICompatibleLLMClient(
        baseUrl: 'https://api.example.com/v1',
        model: 'm',
        apiKey: 'k',
        httpClient: MockClient((_) async => http.Response('{"choices": []}', 200)),
      );

      final response = await client.complete(imageRequest());
      expect(response.text, isEmpty);
    });

    test('maps 403 to invalid API key', () async {
      final client = OpenAICompatibleLLMClient(
        baseUrl: 'https://api.example.com/v1',
        model: 'm',
        apiKey: 'k',
        httpClient: MockClient((_) async => http.Response('forbidden', 403)),
      );

      await expectLater(
        client.complete(imageRequest()),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.llmApiKeyInvalid)),
      );
    });
  });
}
