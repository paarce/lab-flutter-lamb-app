import '../../errors/app_error.dart';
import '../usage_analytics.dart';
import 'llm_client.dart';
import 'llm_config.dart';
import 'llm_request.dart';
import 'llm_response.dart';

/// Envuelve cualquier [LLMClient] y anota en las estadísticas de uso (Analytics,
/// apagadas salvo que quien ayuda las active) cada llamada: para qué fue, el modelo,
/// los tokens y si salió bien. Así se ve el consumo de la IA en la consola de
/// Firebase. **Nunca** lleva lo que se pidió ni lo que se contestó.
class UsageTrackingLLMClient implements LLMClient {
  UsageTrackingLLMClient(this._inner, this._use, {UsageAnalytics? analytics}) : _analytics = analytics;

  final LLMClient _inner;
  final LLMUse _use;
  final UsageAnalytics? _analytics;

  UsageAnalytics get _a => _analytics ?? UsageAnalytics.instance;

  @override
  String get providerName => _inner.providerName;

  String get _useName => switch (_use) {
        LLMUse.voiceCommands => 'voice',
        LLMUse.imageReading => 'vision',
      };

  @override
  Future<LLMResponse> complete(LLMRequest request) async {
    try {
      final response = await _inner.complete(request);
      _a.llmCall(
        use: _useName,
        model: providerName,
        inputTokens: response.usage.inputTokens + response.usage.cacheReadTokens,
        outputTokens: response.usage.outputTokens,
        ok: true,
      );
      return response;
    } catch (e) {
      _a.llmCall(
        use: _useName,
        model: providerName,
        inputTokens: 0,
        outputTokens: 0,
        ok: false,
        error: e is AppError ? e.code : 'unexpected',
      );
      rethrow;
    }
  }

  @override
  void dispose() => _inner.dispose();
}
