import 'dart:async';
import 'dart:developer' as developer;

import 'package:haptic_feedback/haptic_feedback.dart';

/// Vibración de confirmación para usuarios con baja visión
///
/// Usa el paquete `haptic_feedback` porque `HapticFeedback` de Flutter no
/// vibra en muchos Samsung (One UI). Nunca espera ni lanza: si el
/// dispositivo no vibra, la app sigue igual.
class AppHaptics {
  /// Toque registrado (al poner el dedo)
  static void tap() => _vibrate(HapticsType.medium);

  /// Acción importante: empieza o termina la escucha
  static void strong() => _vibrate(HapticsType.heavy);

  /// Algo salió bien o está listo (ej. "ya se ve bien" en la cámara guiada)
  static void success() => _vibrate(HapticsType.success);

  static void _vibrate(HapticsType type) {
    unawaited(
      Haptics.vibrate(type).catchError((Object error) {
        developer.log('Haptic feedback failed', name: 'AppHaptics', error: error);
      }),
    );
  }
}
