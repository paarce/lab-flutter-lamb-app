import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hive/hive.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/phone_check.dart';
import 'device_contacts_service.dart';

/// Lee y pide los permisos y ajustes que necesita la app
///
/// Interfaz abstracta (como `TTSService`) para poder probar el provider y la
/// pantalla sin plugins nativos.
abstract class PhoneStatusService {
  /// Lo que se comprueba en esta plataforma, en el orden en que se pide
  List<PhoneCheckId> get supportedChecks;

  /// Estado actual. **Nunca** muestra un diálogo.
  Future<PhoneCheckState> status(PhoneCheckId id);

  /// Pide el permiso (diálogo del sistema) o abre el ajuste correspondiente.
  /// Devuelve el estado justo después; el de los ajustes del sistema puede
  /// cambiar más tarde, cuando el usuario vuelva a la app.
  Future<PhoneCheckState> request(PhoneCheckId id);

  /// Abre la pantalla de Ajustes más cercana a [id]
  Future<void> openSettings(PhoneCheckId id);

  /// Abre "Información de la app" (desde ahí se permiten los "ajustes
  /// restringidos" de las apps instaladas fuera de las tiendas)
  Future<void> openAppInfo();
}

/// Guarda si ya se pidieron los permisos al arrancar (solo se hace una vez)
abstract class PhoneStatusStorage {
  Future<bool> startupRequestDone();
  Future<void> markStartupRequestDone();
}

class HivePhoneStatusStorage implements PhoneStatusStorage {
  static const _box = 'settings';

  /// Con versión: si una actualización añade permisos, se vuelven a pedir
  static const _key = 'permissions_startup_v1';

  @override
  Future<bool> startupRequestDone() async {
    try {
      final box = await Hive.openBox(_box);
      return box.get(_key) == true;
    } catch (e) {
      developer.log('Could not read startup flag', name: 'PhoneStatus', error: e);
      return false;
    }
  }

  @override
  Future<void> markStartupRequestDone() async {
    try {
      final box = await Hive.openBox(_box);
      await box.put(_key, true);
    } catch (e) {
      developer.log('Could not save startup flag', name: 'PhoneStatus', error: e);
    }
  }
}

/// Implementación real
///
/// - Micrófono, fotos y avisos: `permission_handler`
/// - Contactos: el mismo servicio de la agenda que usa "Mis contactos"
/// - Accesibilidad y batería (solo Android): canal nativo
class PlatformPhoneStatusService implements PhoneStatusService {
  static const MethodChannel _channel =
      MethodChannel('com.accessibilityapp/phone_status');

  final DeviceContactsService _contacts;

  PlatformPhoneStatusService({required DeviceContactsService contacts})
      : _contacts = contacts;

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  @override
  List<PhoneCheckId> get supportedChecks => [
        PhoneCheckId.microphone,
        PhoneCheckId.contacts,
        PhoneCheckId.photos,
        // Solo Android: en iOS no hay servicio de captura ni de accesibilidad
        if (_isAndroid) ...[
          PhoneCheckId.notifications,
          PhoneCheckId.accessibility,
          PhoneCheckId.battery,
          PhoneCheckId.assistant,
        ],
      ];

  Permission? _permission(PhoneCheckId id) {
    switch (id) {
      case PhoneCheckId.microphone:
        return Permission.microphone;
      case PhoneCheckId.photos:
        return Permission.photos;
      case PhoneCheckId.notifications:
        return Permission.notification;
      default:
        return null;
    }
  }

  static PhoneCheckState _fromPermission(PermissionStatus status) {
    if (status.isGranted) return PhoneCheckState.granted;
    if (status.isLimited) return PhoneCheckState.limited;
    if (status.isPermanentlyDenied || status.isRestricted) {
      return PhoneCheckState.blocked;
    }
    return PhoneCheckState.denied;
  }

  static PhoneCheckState _fromContacts(ContactsAccess access) {
    switch (access) {
      case ContactsAccess.granted:
        return PhoneCheckState.granted;
      case ContactsAccess.limited:
        return PhoneCheckState.limited;
      case ContactsAccess.permanentlyDenied:
      case ContactsAccess.restricted:
        return PhoneCheckState.blocked;
      case ContactsAccess.notDetermined:
      case ContactsAccess.denied:
        return PhoneCheckState.denied;
    }
  }

  Future<bool> _native(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } catch (e) {
      developer.log('Native call $method failed', name: 'PhoneStatus', error: e);
      return false;
    }
  }

  @override
  Future<PhoneCheckState> status(PhoneCheckId id) async {
    try {
      switch (id) {
        case PhoneCheckId.contacts:
          return _fromContacts(await _contacts.status());
        case PhoneCheckId.accessibility:
          return await _native('isAccessibilityServiceEnabled')
              ? PhoneCheckState.granted
              : PhoneCheckState.denied;
        case PhoneCheckId.battery:
          return await _native('isIgnoringBatteryOptimizations')
              ? PhoneCheckState.granted
              : PhoneCheckState.denied;
        case PhoneCheckId.assistant:
          return await _native('isDefaultAssistant') ? PhoneCheckState.granted : PhoneCheckState.denied;
        default:
          return _fromPermission(await _permission(id)!.status);
      }
    } catch (e) {
      developer.log('Status of $id failed', name: 'PhoneStatus', error: e);
      return PhoneCheckState.denied;
    }
  }

  @override
  Future<PhoneCheckState> request(PhoneCheckId id) async {
    try {
      switch (id) {
        case PhoneCheckId.contacts:
          final current = await _contacts.status();
          if (!current.canAsk) return _fromContacts(current);
          return _fromContacts(await _contacts.request());
        case PhoneCheckId.accessibility:
          await openSettings(id);
          return await status(id);
        case PhoneCheckId.battery:
          await _native('requestIgnoreBatteryOptimizations');
          return await status(id);
        case PhoneCheckId.assistant:
          // No se puede elegir desde la app: se abre la pantalla de ajustes donde se elige
          await openSettings(id);
          return await status(id);
        default:
          return _fromPermission(await _permission(id)!.request());
      }
    } catch (e) {
      developer.log('Request of $id failed', name: 'PhoneStatus', error: e);
      return PhoneCheckState.denied;
    }
  }

  @override
  Future<void> openSettings(PhoneCheckId id) async {
    try {
      switch (id) {
        case PhoneCheckId.contacts:
          await _contacts.openSettings();
          return;
        case PhoneCheckId.accessibility:
          await _native('openAccessibilityServiceSettings');
          return;
        case PhoneCheckId.battery:
          await _native('openBatterySettings');
          return;
        case PhoneCheckId.assistant:
          await _native('openAssistantSettings');
          return;
        default:
          await openAppSettings();
      }
    } catch (e) {
      developer.log('Open settings of $id failed', name: 'PhoneStatus', error: e);
    }
  }

  @override
  Future<void> openAppInfo() async {
    try {
      await openAppSettings();
    } catch (e) {
      developer.log('Open app info failed', name: 'PhoneStatus', error: e);
    }
  }
}
