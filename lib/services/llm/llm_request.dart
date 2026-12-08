/// Petición genérica a un modelo de lenguaje (texto + imágenes)
///
/// Independiente del proveedor: cada [LLMClient] la traduce a su formato
/// (Anthropic Messages API, OpenAI `/chat/completions`...).
/// Ver `.claude/docs/adr/ADR-001-capa-ia-unificada.md`.
library;

import 'dart:typed_data';

/// Autor de un mensaje de la conversación
enum LLMRole { user, assistant }

/// Cuánto razona el modelo antes de responder.
///
/// Solo lo usan los proveedores que lo soportan (Anthropic `output_config.effort`).
/// Más bajo = más rápido y barato.
enum LLMEffort { low, medium, high }

/// Bloque de contenido de un mensaje
sealed class LLMContent {
  const LLMContent();
}

/// Bloque de texto
class LLMText extends LLMContent {
  final String text;

  const LLMText(this.text);
}

/// Bloque de imagen (bytes ya codificados, normalmente JPEG)
class LLMImage extends LLMContent {
  final Uint8List bytes;
  final String mediaType;

  const LLMImage(this.bytes, {this.mediaType = 'image/jpeg'});
}

/// Mensaje de la conversación
class LLMMessage {
  final LLMRole role;
  final List<LLMContent> content;

  /// Marca el final de este mensaje como punto de caché (prompt caching).
  ///
  /// Todo lo anterior (system + mensajes hasta aquí incluido) se cachea
  /// en el proveedor si lo soporta. Útil cuando se envía la misma imagen en
  /// varias peticiones seguidas. Los proveedores sin soporte lo ignoran.
  final bool cacheBreakpoint;

  const LLMMessage({
    required this.role,
    required this.content,
    this.cacheBreakpoint = false,
  });

  /// Mensaje de usuario solo con texto
  factory LLMMessage.user(String text) =>
      LLMMessage(role: LLMRole.user, content: [LLMText(text)]);

  /// Mensaje del asistente (turno previo de la conversación)
  factory LLMMessage.assistant(String text) =>
      LLMMessage(role: LLMRole.assistant, content: [LLMText(text)]);
}

class LLMRequest {
  /// Instrucciones de sistema
  final String? system;

  /// Cachea el prompt de sistema (útil si es largo y se repite en cada
  /// petición, como el del parser de comandos de voz).
  final bool cacheSystem;

  /// Conversación. Debe empezar y terminar con un mensaje de usuario.
  final List<LLMMessage> messages;

  /// Límite de tokens de salida (incluye el razonamiento del modelo)
  final int maxTokens;

  /// Tiempo máximo de espera de la respuesta
  final Duration timeout;

  /// Nivel de razonamiento. `null` = default del proveedor.
  final LLMEffort? effort;

  const LLMRequest({
    this.system,
    this.cacheSystem = false,
    required this.messages,
    required this.maxTokens,
    required this.timeout,
    this.effort,
  });
}
