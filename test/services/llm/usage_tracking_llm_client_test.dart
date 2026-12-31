import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_category.dart';
import 'package:lamb/errors/error_codes.dart';
import 'package:lamb/services/llm/llm_client.dart';
import 'package:lamb/services/llm/llm_config.dart';
import 'package:lamb/services/llm/llm_request.dart';
import 'package:lamb/services/llm/llm_response.dart';
import 'package:lamb/services/llm/usage_tracking_llm_client.dart';
import 'package:lamb/services/usage_analytics.dart';

class _Backend extends NoopAnalyticsBackend {
  final events = <String, Map<String, Object>>{};
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async => events[name] = parameters;
}

class _Inner implements LLMClient {
  _Inner({this.error});
  final Object? error;
  @override
  String get providerName => 'gemini:gemini-3.8-flash';
  @override
  Future<LLMResponse> complete(LLMRequest request) async {
    if (error != null) throw error!;
    return const LLMResponse(
      text: 'respuesta privada',
      usage: LLMUsage(inputTokens: 700, outputTokens: 120, cacheReadTokens: 300),
    );
  }

  @override
  void dispose() {}
}

LLMRequest request() => LLMRequest(
      system: 'sistema secreto',
      messages: [LLMMessage.user('lo que dijo el usuario')],
      maxTokens: 100,
      timeout: const Duration(seconds: 5),
    );

void main() {
  late _Backend backend;
  late UsageAnalytics analytics;

  setUp(() async {
    backend = _Backend();
    analytics = UsageAnalytics.forTesting(backend);
    await analytics.setEnabled(true, installId: 'id');
  });

  test('una llamada bien: anota para qué fue, el modelo y los tokens', () async {
    final client = UsageTrackingLLMClient(_Inner(), LLMUse.voiceCommands, analytics: analytics);

    final response = await client.complete(request());
    await Future<void>.delayed(Duration.zero);

    expect(response.text, 'respuesta privada', reason: 'la respuesta pasa tal cual');
    final e = backend.events['llm_call']!;
    expect(e['use'], 'voice');
    expect(e['model'], 'gemini:gemini-3.8-flash');
    expect(e['input_tokens'], 1000, reason: 'los de entrada y los leídos de la caché');
    expect(e['output_tokens'], 120);
    expect(e['ok'], 1);
  });

  test('nunca lleva lo que se pidió ni lo que se contestó', () async {
    await UsageTrackingLLMClient(_Inner(), LLMUse.imageReading, analytics: analytics).complete(request());
    await Future<void>.delayed(Duration.zero);

    final e = backend.events['llm_call']!;
    expect(e['use'], 'vision');
    final all = e.values.join(' ');
    expect(all, isNot(contains('privada')));
    expect(all, isNot(contains('secreto')));
    expect(all, isNot(contains('usuario')));
  });

  test('un fallo se anota con su código y se relanza igual', () async {
    final error = AppError(
      category: ErrorCategory.llm,
      code: ErrorCodes.llmApiKeyInvalid,
      technicalMessage: '403',
      userMessage: '',
      canRetry: false,
    );
    final client = UsageTrackingLLMClient(_Inner(error: error), LLMUse.imageReading, analytics: analytics);

    await expectLater(client.complete(request()), throwsA(same(error)));
    await Future<void>.delayed(Duration.zero);

    final e = backend.events['llm_call']!;
    expect(e['ok'], 0);
    expect(e['error'], ErrorCodes.llmApiKeyInvalid);
    expect(e['input_tokens'], 0);
  });

  test('con las estadísticas apagadas no se envía nada', () async {
    final off = UsageAnalytics.forTesting(backend);
    await UsageTrackingLLMClient(_Inner(), LLMUse.voiceCommands, analytics: off).complete(request());
    await Future<void>.delayed(Duration.zero);

    expect(backend.events, isEmpty);
  });
}
