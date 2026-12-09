import 'llm_request.dart';
import 'llm_response.dart';

/// Cliente genérico de modelos de lenguaje (transporte)
///
/// Separa CÓMO se habla con el modelo (este cliente) de QUÉ pide cada
/// feature (prompt + parseo, en su propio servicio):
/// - `LLMParserService` (comandos de voz)
/// - `ImageReaderService` (lector de fotos)
///
/// Implementaciones:
/// - `AnthropicLLMClient` (Claude, default)
/// - `OpenAICompatibleLLMClient` (OpenAI, DeepSeek, Gemini, Ollama...)
///
/// Se crea con `LLMClientFactory.create(LLMUse.x)`.
/// Ver `.claude/docs/adr/ADR-001-capa-ia-unificada.md`.
abstract class LLMClient {
  /// Proveedor y modelo (para logs), ej. `anthropic:claude-haiku-5-5`
  String get providerName;

  /// Envía la petición y devuelve la respuesta del modelo.
  ///
  /// Lanza `AppError` (ver `LLMErrors`) si:
  /// - Falta la API key o el modelo (`LLM_API_KEY_MISSING`, no reintentable)
  /// - La API responde con error (`LLM_API_KEY_INVALID`,
  ///   `LLM_RATE_LIMIT_EXCEEDED`, `LLM_REQUEST_FAILED`)
  /// - Timeout (`LLM_TIMEOUT`) o sin red (`NO_INTERNET`)
  ///
  /// Una respuesta sin texto NO es un error aquí: cada feature decide.
  Future<LLMResponse> complete(LLMRequest request);

  /// Libera recursos (cliente HTTP)
  void dispose();
}
