/// Consumo de tokens de una petición (para logs y control de costes)
class LLMUsage {
  /// Tokens de entrada no cacheados
  final int inputTokens;

  /// Tokens de salida (incluye razonamiento)
  final int outputTokens;

  /// Tokens de entrada leídos de la caché (mucho más baratos)
  final int cacheReadTokens;

  /// Tokens de entrada escritos en la caché en esta petición
  final int cacheWriteTokens;

  const LLMUsage({
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.cacheReadTokens = 0,
    this.cacheWriteTokens = 0,
  });

  @override
  String toString() => 'in=$inputTokens out=$outputTokens '
      'cacheRead=$cacheReadTokens cacheWrite=$cacheWriteTokens';
}

/// Respuesta genérica de un modelo de lenguaje
class LLMResponse {
  /// Texto de la respuesta (bloques de texto unidos; sin razonamiento)
  final String text;

  /// Motivo de fin tal como lo devuelve el proveedor
  /// (`end_turn`, `max_tokens`, `refusal`, `stop`, `length`...)
  final String? stopReason;

  final LLMUsage usage;

  const LLMResponse({
    required this.text,
    this.stopReason,
    this.usage = const LLMUsage(),
  });
}
