import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_codes.dart';
import 'package:lamb/services/llm/implementations/anthropic_llm_client.dart';
import 'package:lamb/services/llm/llm_config.dart';
import 'package:lamb/services/llm/llm_request.dart';

void main() {
  final imageBytes = Uint8List.fromList([1, 2, 3, 4]);

  http.Response claudeResponse(
    List<Map<String, dynamic>> content, {
    Map<String, dynamic>? usage,
    String stopReason = 'end_turn',
  }) =>
      http.Response.bytes(
        utf8.encode(jsonEncode({
          'content': content,
          'stop_reason': stopReason,
          if (usage != null) 'usage': usage,
        })),
        200,
        headers: {'content-type': 'application/json'},
      );

  LLMRequest textRequest({
    String system = 'Sistema',
    bool cacheSystem = false,
    LLMEffort? effort,
  }) =>
      LLMRequest(
        system: system,
        cacheSystem: cacheSystem,
        messages: [LLMMessage.user('hola')],
        maxTokens: 100,
        timeout: const Duration(seconds: 5),
        effort: effort,
      );

  group('AnthropicLLMClient', () {
    test('sends headers, default model, system and text messages', () async {
      late http.Request captured;
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((request) async {
          captured = request;
          return claudeResponse([
            {'type': 'text', 'text': 'ok'},
          ]);
        }),
      );

      final response = await client.complete(textRequest());

      expect(captured.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(captured.headers['x-api-key'], 'sk-test');
      expect(captured.headers['anthropic-version'], isNotEmpty);

      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      expect(body['model'], LLMConfig.defaultAnthropicModel);
      expect(body['max_tokens'], 100);
      expect(body['system'], 'Sistema');
      expect(body.containsKey('output_config'), isFalse);
      expect(body['messages'][0]['role'], 'user');
      expect(body['messages'][0]['content'][0], {'type': 'text', 'text': 'hola'});
      expect(response.text, 'ok');
      expect(response.stopReason, 'end_turn');
    });

    test('uses a custom model when configured', () async {
      late Map<String, dynamic> body;
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        model: 'claude-custom',
        httpClient: MockClient((request) async {
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return claudeResponse([
            {'type': 'text', 'text': 'ok'},
          ]);
        }),
      );

      await client.complete(textRequest());
      expect(body['model'], 'claude-custom');
    });

    test('encodes images as base64 and adds cache_control on breakpoints',
        () async {
      late Map<String, dynamic> body;
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((request) async {
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return claudeResponse([
            {'type': 'text', 'text': 'ok'},
          ]);
        }),
      );

      await client.complete(LLMRequest(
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
      ));

      final messages = body['messages'] as List;
      final first = messages[0]['content'] as List;
      expect(first[0]['type'], 'image');
      expect(first[0]['source']['media_type'], 'image/jpeg');
      expect(first[0]['source']['data'], base64Encode(imageBytes));
      expect(first[0].containsKey('cache_control'), isFalse);
      expect(first[1]['cache_control'], {'type': 'ephemeral'},
          reason: 'breakpoint goes on the last block of the message');

      expect(messages[1]['role'], 'assistant');
      expect(messages[2]['content'][0].containsKey('cache_control'), isFalse);
    });

    test('caches the system prompt when requested', () async {
      late Map<String, dynamic> body;
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((request) async {
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return claudeResponse([
            {'type': 'text', 'text': 'ok'},
          ]);
        }),
      );

      await client.complete(textRequest(cacheSystem: true));

      expect(body['system'], [
        {
          'type': 'text',
          'text': 'Sistema',
          'cache_control': {'type': 'ephemeral'},
        },
      ]);
    });

    test('sends effort in output_config', () async {
      late Map<String, dynamic> body;
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((request) async {
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return claudeResponse([
            {'type': 'text', 'text': 'ok'},
          ]);
        }),
      );

      await client.complete(textRequest(effort: LLMEffort.low));
      expect(body['output_config'], {'effort': 'low'});
    });

    test('ignores thinking blocks and reads text blocks by type', () async {
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((_) async => claudeResponse([
              {'type': 'thinking', 'thinking': '', 'signature': 'abc'},
              {'type': 'text', 'text': 'La respuesta'},
            ])),
      );

      final response = await client.complete(textRequest());
      expect(response.text, 'La respuesta');
    });

    test('parses usage including cache tokens', () async {
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((_) async => claudeResponse(
              [
                {'type': 'text', 'text': 'ok'},
              ],
              usage: {
                'input_tokens': 20,
                'output_tokens': 30,
                'cache_read_input_tokens': 2500,
                'cache_creation_input_tokens': 0,
              },
            )),
      );

      final response = await client.complete(textRequest());
      expect(response.usage.inputTokens, 20);
      expect(response.usage.outputTokens, 30);
      expect(response.usage.cacheReadTokens, 2500);
      expect(response.usage.cacheWriteTokens, 0);
    });

    test('returns empty text (not an error) when the model gives no text',
        () async {
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((_) async => claudeResponse(
              [],
              stopReason: 'refusal',
            )),
      );

      final response = await client.complete(textRequest());
      expect(response.text, isEmpty);
      expect(response.stopReason, 'refusal');
    });

    test('throws non-retryable error when API key is missing', () async {
      var called = false;
      final client = AnthropicLLMClient(
        apiKey: 'YOUR_CLAUDE_API_KEY_HERE',
        httpClient: MockClient((_) async {
          called = true;
          return claudeResponse([]);
        }),
      );

      await expectLater(
        client.complete(textRequest()),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.llmApiKeyMissing)
            .having((e) => e.canRetry, 'canRetry', false)),
      );
      expect(called, isFalse);
    });

    test('maps 401 to invalid API key (not retryable)', () async {
      final client = AnthropicLLMClient(
        apiKey: 'sk-bad',
        httpClient: MockClient((_) async => http.Response('unauthorized', 401)),
      );

      await expectLater(
        client.complete(textRequest()),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.llmApiKeyInvalid)
            .having((e) => e.canRetry, 'canRetry', false)),
      );
    });

    test('maps 429 to rate limit (retryable)', () async {
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((_) async => http.Response('slow down', 429)),
      );

      await expectLater(
        client.complete(textRequest()),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.llmRateLimitExceeded)
            .having((e) => e.canRetry, 'canRetry', true)),
      );
    });

    test('maps 500 to request failed (retryable)', () async {
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((_) async => http.Response('boom', 500)),
      );

      await expectLater(
        client.complete(textRequest()),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.llmRequestFailed)
            .having((e) => e.canRetry, 'canRetry', true)),
      );
    });

    test('maps timeouts to LLM_TIMEOUT', () async {
      final client = AnthropicLLMClient(
        apiKey: 'sk-test',
        httpClient: MockClient((_) => Completer<http.Response>().future),
      );

      await expectLater(
        client.complete(LLMRequest(
          messages: [LLMMessage.user('hola')],
          maxTokens: 10,
          timeout: const Duration(milliseconds: 10),
        )),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.llmTimeout)),
      );
    });
  });
}
