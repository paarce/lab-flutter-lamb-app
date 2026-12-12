import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/services.dart';

/// Resultado de reiniciar los datos móviles
enum MobileDataResetResult {
  /// Los apagó y los volvió a encender
  ok,

  /// Estaban apagados: solo los encendió
  wasOff,

  /// El servicio de accesibilidad no está activado
  serviceOff,

  /// No se pudo abrir el panel rápido del teléfono
  panelFailed,

  /// No encontró el icono de datos móviles (otra marca o idioma)
  tileNotFound,

  /// El icono no cambió el estado de los datos
  toggleFailed,

  /// Los apagó y no pudo volver a encenderlos: hay que avisar al usuario
  leftOff,

  /// Tardó demasiado
  timeout,

  /// Ya había un reinicio en marcha
  busy,

  /// No se puede leer si los datos están encendidos: no se tocó nada
  unreadable,

  /// Este teléfono no puede hacerlo (iPhone)
  unsupported,
}

/// Reinicia los datos móviles del teléfono.
///
/// Android no deja a una app normal tocar los datos móviles, así que el
/// servicio de accesibilidad pulsa el icono del panel rápido, como haría una
/// persona (ver `MobileDataResetter.kt`).
abstract class MobileDataService {
  Future<MobileDataResetResult> reset();
}

class PlatformMobileDataService implements MobileDataService {
  static const _channel = MethodChannel('com.accessibilityapp/network');

  @override
  Future<MobileDataResetResult> reset() async {
    if (!Platform.isAndroid) return MobileDataResetResult.unsupported;
    try {
      final code = await _channel.invokeMethod<String>('resetMobileData');
      developer.log('Reset result: $code', name: 'MobileDataService');
      return switch (code) {
        'ok' => MobileDataResetResult.ok,
        'was_off' => MobileDataResetResult.wasOff,
        'service_off' => MobileDataResetResult.serviceOff,
        'panel_failed' => MobileDataResetResult.panelFailed,
        'tile_not_found' => MobileDataResetResult.tileNotFound,
        'left_off' => MobileDataResetResult.leftOff,
        'timeout' => MobileDataResetResult.timeout,
        'busy' => MobileDataResetResult.busy,
        'unreadable' => MobileDataResetResult.unreadable,
        _ => MobileDataResetResult.toggleFailed,
      };
    } on PlatformException catch (e, stackTrace) {
      developer.log(
        'Reset failed',
        name: 'MobileDataService',
        error: e,
        stackTrace: stackTrace,
      );
      return MobileDataResetResult.toggleFailed;
    }
  }
}
