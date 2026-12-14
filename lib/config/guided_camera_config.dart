/// Configuración de la cámara guiada (Funcionalidad 13.0)
///
/// Los umbrales de los avisos de voz salen de probar con papeles y cajas reales.
/// Para afinarlos en otro teléfono sin tocar código:
/// ```bash
/// flutter run --dart-define=CAMERA_DARK_BELOW=50 --dart-define=CAMERA_SHARP_MIN=80
/// ```
/// Con [GuidedCameraConfig.showMetrics] la cámara muestra los valores medidos
/// (luz, nitidez, movimiento) para poder ajustarlos.
library;

import 'package:flutter/foundation.dart';

class GuidedCameraConfig {
  GuidedCameraConfig._();

  /// Mostrar en la cámara los valores medidos (luz, nitidez, movimiento) para
  /// afinar los umbrales. Siempre en depuración; en release con
  /// `--dart-define=CAMERA_DEBUG=true`.
  static const bool showMetrics = kDebugMode || bool.fromEnvironment('CAMERA_DEBUG');

  /// Cada cuánto se analiza un fotograma de la vista previa
  static const Duration analysisInterval = Duration(milliseconds: 250);

  /// Cada cuánto se busca texto en la vista previa para los avisos de
  /// encuadre (más costoso: lo hace el reconocimiento de texto del teléfono)
  static const Duration framingInterval = Duration(milliseconds: 900);

  /// Un aviso de encuadre más antiguo que esto ya no se usa
  static const Duration framingValidFor = Duration(seconds: 2);

  // ========================================
  // Umbrales (escala 0-255 del brillo)
  // ========================================

  /// Brillo medio por debajo del cual se avisa de que hay poca luz
  static const int darkBelow = int.fromEnvironment('CAMERA_DARK_BELOW', defaultValue: 60);

  /// Brillo medio por encima del cual la imagen sale quemada
  static const int brightAbove = int.fromEnvironment('CAMERA_BRIGHT_ABOVE', defaultValue: 235);

  /// Nitidez mínima (varianza del laplaciano en el centro de la imagen).
  /// Por debajo: borroso, o no hay nada con letras delante. El ruido del
  /// sensor ya da unos cientos: por eso no puede ser muy bajo.
  static const int sharpnessMin = int.fromEnvironment('CAMERA_SHARP_MIN', defaultValue: 400);

  /// Diferencia media entre dos fotogramas seguidos por encima de la cual el
  /// móvil se está moviendo
  static const int motionMax = int.fromEnvironment('CAMERA_MOTION_MAX', defaultValue: 12);

  // ========================================
  // Cuándo hablar
  // ========================================

  /// Un aviso tiene que mantenerse este tiempo antes de decirse (evita que la
  /// voz cambie de opinión a cada momento)
  static const Duration hintStableFor = Duration(milliseconds: 1200);

  /// Tiempo mínimo entre dos avisos
  static const Duration hintMinGap = Duration(seconds: 3);

  /// Si el mismo problema sigue, se repite cada este tiempo
  static const Duration hintRepeatEvery = Duration(seconds: 8);

  // ========================================
  // Foto
  // ========================================

  /// Lado mayor (px) de la foto que se entrega: el máximo útil para la IA
  /// (igual que el lector de fotos)
  static const int maxImageSide = 1568;

  /// Calidad JPEG de la foto que se entrega
  static const int jpegQuality = 85;
}
