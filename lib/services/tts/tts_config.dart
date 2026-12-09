/// Configuración global para servicios de TTS
/// 
/// Define parámetros genéricos que aplican a todos los proveedores de TTS.
/// Parámetros específicos del proveedor se configuran internamente en cada implementación.
class TTSConfig {
  /// Idioma para la síntesis de voz (formato: es-ES, en-US, etc)
  static const String language = 'es-ES';

  /// Tono de voz (rango típico: 0.5 - 2.0, donde 1.0 es normal)
  static const double pitch = 1.0;

  /// Velocidad de la voz, en la escala de `flutter_tts`: **0.5 es la velocidad
  /// normal en Android y en iOS**.
  ///
  /// OJO: el plugin multiplica por 2 en Android (`setSpeechRate(rate * 2)`, donde
  /// 1.0 es lo normal) y en iOS usa la escala de 0 a 1 de `AVSpeechUtterance`
  /// (0.5 normal, 1.0 máximo). Por eso `1.0` aquí daba el **doble de velocidad**
  /// en Android y la velocidad máxima en iOS.
  ///
  /// Por defecto algo más lenta que la normal (0.5), pensando en personas mayores.
  /// El usuario la ajusta con los botones de Configuración o por voz, y se recuerda.
  static const double speed = 0.4;

  /// Velocidad más lenta y más rápida permitidas
  static const double minSpeed = 0.25;
  static const double maxSpeed = 0.75;

  /// Cuánto cambia cada pulsación de "más lenta" / "más rápida"
  static const double speedStep = 0.05;

  /// Niveles de velocidad (1 = la más lenta)
  static int get speedLevels => ((maxSpeed - minSpeed) / speedStep).round() + 1;

  /// Nivel (1..[speedLevels]) de una velocidad
  static int speedLevel(double speed) =>
      ((speed - minSpeed) / speedStep).round().clamp(0, speedLevels - 1) + 1;

  /// Volumen de reproducción (rango: 0.0 - 1.0, donde 1.0 es máximo)
  static const double volume = 1.0;
}
