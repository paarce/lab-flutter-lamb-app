import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_codes.dart';
import 'package:lamb/services/llm/implementations/openai_compatible_llm_client.dart';
import 'package:lamb/services/llm/llm_config.dart';
import 'package:lamb/services/llm/llm_request.dart';

void main() {
  group('proveedor por defecto', () {
    test('sin configurar es Gemini (Anthropic no da servicio en Venezuela)', () {
      expect(LLMConfig.parseProvider(''), LLMProvider.gemini);
      expect(LLMConfig.parseProvider('lo-que-sea'), LLMProvider.gemini);
      expect(LLMConfig.forUse(LLMUse.imageReading).provider, LLMProvider.gemini);
      expect(LLMConfig.forUse(LLMUse.voiceCommands).provider, LLMProvider.gemini);
    });

    test('Claude y OpenAI siguen disponibles por configuración', () {
      expect(LLMConfig.parseProvider('anthropic'), LLMProvider.anthropic);
      expect(LLMConfig.parseProvider('openai_compatible'), LLMProvider.openaiCompatible);
    });

    test('modelo y endpoint de Gemini', () {
      expect(LLMConfig.defaultGeminiModel, 'gemini-3.8-flash');
      expect(
        LLMConfig.geminiBaseUrl,
        'https://generativelanguage.googleapis.com/v1beta/openai',
      );
    });
  });

  group('cliente Gemini (endpoint compatible con OpenAI)', () {
    late Map<String, dynamic> body;
    late http.Request captured;

    OpenAICompatibleLLMClient client({String key = 'AIza-test'}) =>
        OpenAICompatibleLLMClient(
          baseUrl: LLMConfig.geminiBaseUrl,
          apiKey: key,
          model: LLMConfig.defaultGeminiModel,
          sendReasoningEffort: true,
          reasoningHeadroomTokens: OpenAICompatibleLLMClient.geminiHeadroomTokens,
          httpClient: MockClient((request) async {
            captured = request;
            body = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': 'ok'},
                    'finish_reason': 'stop',
                  }
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }),
        );

    LLMRequest request({LLMEffort? effort}) => LLMRequest(
          system: 'Sistema',
          messages: [LLMMessage.user('hola')],
          maxTokens: 400,
          timeout: const Duration(seconds: 5),
          effort: effort,
        );

    test('apunta a Gemini con la clave como Bearer', () async {
      await client().complete(request());
      expect(captured.url.toString(),
          'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions');
      expect(captured.headers['Authorization'], 'Bearer AIza-test');
      expect(body['model'], 'gemini-3.8-flash');
    });

    test('envía reasoning_effort (low si la petición no lo pide)', () async {
      await client().complete(request());
      expect(body['reasoning_effort'], 'low');
      await client().complete(request(effort: LLMEffort.high));
      expect(body['reasoning_effort'], 'high');
    });

    test('da margen para razonar: el razonamiento cuenta dentro de max_tokens', () async {
      await client().complete(request());
      expect(body['max_tokens'], 400 + OpenAICompatibleLLMClient.geminiHeadroomTokens);
    });

    test('con la clave de ejemplo dice que no está configurada, sin llamar a la red', () async {
      var calls = 0;
      final c = OpenAICompatibleLLMClient(
        baseUrl: LLMConfig.geminiBaseUrl,
        apiKey: 'YOUR_GEMINI_API_KEY_HERE',
        model: 'gemini-3.8-flash',
        httpClient: MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
      );
      await expectLater(
        c.complete(request()),
        throwsA(isA<AppError>().having((e) => e.code, 'code', ErrorCodes.llmApiKeyMissing)),
      );
      expect(calls, 0);
    });

    test('otros proveedores compatibles no reciben reasoning_effort', () async {
      late Map<String, dynamic> other;
      final c = OpenAICompatibleLLMClient(
        baseUrl: 'https://api.example.com/v1',
        apiKey: 'k',
        model: 'm',
        httpClient: MockClient((r) async {
          other = jsonDecode(r.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({'choices': [{'message': {'content': 'x'}, 'finish_reason': 'stop'}]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await c.complete(request(effort: LLMEffort.high));
      expect(other.containsKey('reasoning_effort'), isFalse);
      expect(other['max_tokens'], 400);
    });
  });
}
