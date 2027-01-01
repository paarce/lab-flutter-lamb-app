import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../models/phone_check.dart';
import '../services/phone_status_service.dart';
import '../services/usage_analytics.dart';

/// Estado de los permisos y ajustes de la app ("Estado del teléfono")
///
/// - Al arrancar por primera vez pide los permisos del sistema, uno tras otro.
/// - La pantalla "Estado del teléfono" y el botón de la cabecera lo leen.
class PhoneStatusProvider extends ChangeNotifier {
  final PhoneStatusService _service;
  final PhoneStatusStorage _storage;

  PhoneStatusProvider({
    required PhoneStatusService service,
    required PhoneStatusStorage storage,
  })  : _service = service,
        _storage = storage;

  List<PhoneCheck> _checks = const [];
  bool _loaded = false;

  List<PhoneCheck> get checks => _checks;
  bool get loaded => _loaded;

  /// Cuántas cosas faltan
  int get missingCount => _checks.where((c) => !c.isOk).length;

  /// Falta algo (sirve para el punto de aviso del botón de la cabecera)
  bool get hasMissing => _loaded && missingCount > 0;

  PhoneCheckState? stateOf(PhoneCheckId id) {
    for (final check in _checks) {
      if (check.id == id) return check.state;
    }
    return null;
  }

  /// Vuelve a leer todo (no muestra ningún diálogo)
  Future<void> refresh() async {
    final result = <PhoneCheck>[];
    for (final id in _service.supportedChecks) {
      result.add(PhoneCheck(id, await _service.status(id)));
    }
    _checks = result;
    _loaded = true;
    UsageAnalytics.instance.phoneHealth({
      for (final c in result) c.id.name: c.state == PhoneCheckState.granted,
    });
    notifyListeners();
  }

  /// `true` si todavía no se pidieron los permisos al arrancar
  Future<bool> willRequestAtStartup() async => !await _storage.startupRequestDone();

  /// Pide al arrancar, **una sola vez**, los permisos que muestran un diálogo
  /// del sistema: micrófono, contactos, fotos y avisos.
  ///
  /// La accesibilidad, la batería y el asistente no se piden aquí (obligan a salir a Ajustes):
  /// se activan desde "Estado del teléfono". Devuelve `true` si falta la
  /// accesibilidad para que la pantalla principal lo explique.
  Future<bool> requestAtStartup() async {
    if (await _storage.startupRequestDone()) {
      await refresh();
      return false;
    }

    for (final id in _service.supportedChecks) {
      // Estos obligan a salir a Ajustes: se activan desde "Estado del teléfono"
      if (id == PhoneCheckId.accessibility || id == PhoneCheckId.battery || id == PhoneCheckId.assistant) continue;
      final current = await _service.status(id);
      if (current.isOk) continue;
      final result = await _service.request(id);
      developer.log('Startup request $id -> $result', name: 'PhoneStatusProvider');
    }

    await _storage.markStartupRequestDone();
    await refresh();
    return _service.supportedChecks.contains(PhoneCheckId.accessibility) &&
        stateOf(PhoneCheckId.accessibility) != PhoneCheckState.granted;
  }

  /// Botón "Permitir" / "Activar" de una fila
  ///
  /// - Bloqueado para siempre → abre Ajustes.
  /// - Si no → muestra el diálogo del sistema; si el sistema no lo muestra
  ///   (ya estaba bloqueado sin saberlo), abre Ajustes.
  Future<void> fix(PhoneCheckId id) async {
    final current = stateOf(id) ?? await _service.status(id);
    if (current.isOk) return;

    if (current == PhoneCheckState.blocked) {
      await _service.openSettings(id);
      return;
    }

    final after = await _service.request(id);
    if (after == PhoneCheckState.blocked) {
      // Acaba de rechazarlo por última vez: la siguiente pulsación irá a Ajustes
      developer.log('$id is now blocked', name: 'PhoneStatusProvider');
    }
    await refresh();
  }

  Future<void> openSettings(PhoneCheckId id) => _service.openSettings(id);

  Future<void> openAppInfo() => _service.openAppInfo();
}
