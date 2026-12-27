/// Configuración de proveedor y modelo de IA, POR USO
///
/// Cada feature puede usar un proveedor/modelo distinto sin tocar código,
/// solo con `--dart-define` (o `--dart-define-from-file=vision.env.json`).
///
/// | Uso | Variables | Default |
/// |---|---|---|
/// | Lector de fotos | `VISION_PROVIDER`, `VISION_MODEL`, `VISION_BASE_URL`, `VISION_API_KEY` | Gemini 3.8 Flash |
/// | Comandos de voz | `COMMANDS_LLM_PROVIDER`, `COMMANDS_LLM_MODEL`, `COMMANDS_LLM_BASE_URL`, `COMMANDS_LLM_API_KEY` | Gemini 3.8 Flash |
///
/// Proveedores (`*_PROVIDER`): `gemini` (por defecto), `anthropic`, `openai_compatible`.
///
/// **Proveedor por defecto: Gemini** (Anthropic no da servicio en Venezuela, donde
/// está quien usa la app). Con `gemini` la key es `Secrets.geminiApiKey` y con
/// `anthropic`, `Secrets.claudeApiKey`.
/// Los nombres `VISION_*` se mantienen para no romper `vision.env.json`.
/// Ver `.claude/docs/adr/ADR-001-capa-ia-unificada.md`.
library;

/// Proveedores de IA soportados
enum LLMProvider {
  /// Gemini (Google) - default. Usa `Secrets.geminiApiKey` y el endpoint de
  /// compatibilidad OpenAI de Google.
  gemini,

  /// Claude (Anthropic). Usa `Secrets.claudeApiKey`. No funciona en países
  /// donde Anthropic no da servicio (p. ej. Venezuela).
  anthropic,

  /// Cualquier API compatible con OpenAI `/chat/completions`:
  /// OpenAI, DeepSeek, Gemini, OpenRouter, Ollama (local)...
  openaiCompatible,
}

/// Features de la app que usan IA
enum LLMUse {
  /// Parser de comandos de voz (Funcionalidad 4.4): texto, rápido y barato
  voiceCommands,

  /// Lector de fotos (Funcionalidad 6.4): necesita un modelo con visión
  imageReading,
}

/// Proveedor + modelo resueltos para un uso concreto
class LLMUseConfig {
  final LLMProvider provider;

  /// Modelo. Vacío = default del proveedor (solo `anthropic` tiene default).
  final String model;

  /// URL base para `openai_compatible` (sin `/chat/completions`)
  final String baseUrl;

  /// API key para `openai_compatible` (Ollama local no la necesita)
  final String apiKey;

  const LLMUseConfig({
    required this.provider,
    required this.model,
    required this.baseUrl,
    required this.apiKey,
  });
}

class LLMConfig {
  /// Modelo de Claude por defecto (rápido, barato y con visión)
  static const String defaultAnthropicModel = 'claude-haiku-5-5';

  /// Modelo de Gemini por defecto (rápido, barato y con visión)
  static const String defaultGeminiModel = 'gemini-3.8-flash';

  /// Endpoint de compatibilidad OpenAI de la API de Gemini
  static const String geminiBaseUrl =
      'https://generativelanguage.googleapis.com/v1beta/openai';

  /// URL base por defecto para `openai_compatible`
  static const String defaultOpenAIBaseUrl = 'https://api.openai.com/v1';

  static LLMUseConfig forUse(LLMUse use) {
    switch (use) {
      case LLMUse.imageReading:
        return LLMUseConfig(
          provider: _parseProvider(
            const String.fromEnvironment('VISION_PROVIDER'),
          ),
          model: const String.fromEnvironment('VISION_MODEL'),
          baseUrl: const String.fromEnvironment(
            'VISION_BASE_URL',
            defaultValue: defaultOpenAIBaseUrl,
          ),
          apiKey: const String.fromEnvironment('VISION_API_KEY'),
        );
      case LLMUse.voiceCommands:
        return LLMUseConfig(
          provider: _parseProvider(
            const String.fromEnvironment('COMMANDS_LLM_PROVIDER'),
          ),
          model: const String.fromEnvironment('COMMANDS_LLM_MODEL'),
          baseUrl: const String.fromEnvironment(
            'COMMANDS_LLM_BASE_URL',
            defaultValue: defaultOpenAIBaseUrl,
          ),
          apiKey: const String.fromEnvironment('COMMANDS_LLM_API_KEY'),
        );
    }
  }

  static LLMProvider _parseProvider(String raw) => parseProvider(raw);

  /// `anthropic`, `openai_compatible` o cualquier otra cosa (vacío incluido) =
  /// `gemini`
  static LLMProvider parseProvider(String raw) {
    switch (raw) {
      case 'anthropic':
        return LLMProvider.anthropic;
      case 'openai_compatible':
        return LLMProvider.openaiCompatible;
      default:
        return LLMProvider.gemini;
    }
  }
}
