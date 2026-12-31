import 'dart:developer' as developer;

import '../../config/secrets.dart';
import 'implementations/anthropic_llm_client.dart';
import 'implementations/openai_compatible_llm_client.dart';
import 'llm_client.dart';
import 'llm_config.dart';
import 'usage_tracking_llm_client.dart';

/// Crea el [LLMClient] configurado para cada uso (patrón `TTSFactory`)
///
/// Cambiar de proveedor NO requiere tocar código, solo `--dart-define`.
/// Ver `LLMConfig`.
class LLMClientFactory {
  /// Cada cliente anota sus llamadas en las estadísticas (tokens y resultado, sin contenido)
  static LLMClient create(LLMUse use) =>
      UsageTrackingLLMClient(fromConfig(LLMConfig.forUse(use)), use);

  static LLMClient fromConfig(LLMUseConfig config) {
    developer.log(
      'Creating LLM client: ${config.provider} '
      '(${config.model.isEmpty ? 'default model' : config.model})',
      name: 'LLMClientFactory',
    );

    switch (config.provider) {
      case LLMProvider.gemini:
        return OpenAICompatibleLLMClient(
          baseUrl: LLMConfig.geminiBaseUrl,
          apiKey: Secrets.geminiApiKey,
          model: config.model.isEmpty ? LLMConfig.defaultGeminiModel : config.model,
          sendReasoningEffort: true,
          reasoningHeadroomTokens: OpenAICompatibleLLMClient.geminiHeadroomTokens,
        );
      case LLMProvider.anthropic:
        return AnthropicLLMClient(
          apiKey: Secrets.claudeApiKey,
          model: config.model,
        );
      case LLMProvider.openaiCompatible:
        return OpenAICompatibleLLMClient(
          baseUrl: config.baseUrl,
          apiKey: config.apiKey,
          model: config.model,
        );
    }
  }
}
