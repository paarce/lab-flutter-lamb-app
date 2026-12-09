/// Configuración del Lector de Imágenes (Feature 6.4)
///
/// Valores NO secretos. Las API keys viven en `secrets.dart` (Claude) o se
/// pasan con `--dart-define` (proveedores alternativos), para que este
/// archivo pueda commitearse sin riesgo.
///
/// Cambiar de proveedor sin tocar código:
/// ```bash
/// flutter run --dart-define-from-file=vision.env.json
/// ```
/// Ver `.claude/docs/FUNCIONALIDAD_6.4_LECTOR_FOTOS.md` para ejemplos.
library;

import '../services/llm/llm_request.dart';

class ImageReaderConfig {
  // ========================================
  // Experiencia de usuario
  // ========================================

  /// Tiempo que una imagen debe permanecer en pantalla antes de analizarla.
  ///
  /// Evita gastar llamadas a la IA mientras el usuario desliza rápido.
  /// Configurable: `--dart-define=IMAGE_READER_DWELL_MS=3000`
  static const Duration dwellDuration = Duration(
    milliseconds: int.fromEnvironment(
      'IMAGE_READER_DWELL_MS',
      defaultValue: 2000,
    ),
  );

  /// Número de fotos que se cargan por página desde la galería
  static const int pageSize = 50;

  /// Cuántas fotos antes del final se dispara la carga de la siguiente página
  static const int loadMoreThreshold = 5;

  // ========================================
  // Imagen enviada a la IA
  // ========================================

  /// Lado mayor (px) de la imagen enviada a la IA.
  ///
  /// 1568px es el máximo útil para Claude (más grande se reescala igual) y
  /// es suficiente para leer texto pequeño de informes médicos y chats.
  static const int maxImageSide = 1568;

  /// Calidad JPEG (0-100) de la imagen enviada a la IA
  static const int jpegQuality = 85;

  // ========================================
  // Petición a la IA
  // ========================================
  //
  // El proveedor y el modelo se configuran en `LLMConfig`
  // (variables `VISION_*`), compartido con el resto de features con IA.

  /// Tiempo máximo de espera de la respuesta de la IA
  ///
  /// Generoso porque los informes largos generan bastante texto.
  static const Duration requestTimeout = Duration(seconds: 45);

  /// Límite de tokens de salida.
  ///
  /// Incluye el razonamiento del modelo (Claude Haiku 5.5 razona por
  /// defecto): hay margen para leer un informe completo después de pensar.
  /// Solo se cobran los tokens realmente generados.
  static const int maxOutputTokens = 4000;

  /// Nivel de razonamiento: describir y leer texto no necesita pensar mucho,
  /// y así la lectura es más rápida y barata.
  static const LLMEffort effort = LLMEffort.low;

  // ========================================
  // Preguntas sobre la foto (Fase 2)
  // ========================================

  /// Tiempo de espera de la transcripción final tras soltar "Preguntar"
  /// (mismo valor que los comandos de voz).
  static const Duration transcriptGrace = Duration(seconds: 3);

  /// Turnos previos (pregunta + respuesta) que se envían como contexto.
  /// Limita el coste en conversaciones largas sobre una misma foto.
  static const int maxHistoryTurns = 6;

  /// Límite de tokens de salida de una respuesta (respuestas breves)
  static const int maxAnswerTokens = 2000;
}
