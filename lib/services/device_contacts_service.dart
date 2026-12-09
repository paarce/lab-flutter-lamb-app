import 'dart:developer' as developer;
import 'package:flutter_contacts/flutter_contacts.dart' as fc;
import 'package:phone_numbers_parser/phone_numbers_parser.dart' show IsoCode;

import '../models/device_contact.dart';
import '../utils/phone_normalizer.dart';

/// Estado del permiso de contactos (independiente del paquete que lo gestione)
enum ContactsAccess {
  /// Todos los contactos
  granted,

  /// Solo los contactos que el usuario eligió compartir (iOS 18+)
  limited,

  /// Aún no se ha preguntado
  notDetermined,

  /// Denegado, pero se puede volver a preguntar
  denied,

  /// Denegado para siempre: solo se cambia desde Ajustes
  permanentlyDenied,

  /// Bloqueado por el sistema (control parental, MDM)
  restricted;

  /// Se pueden leer contactos
  bool get canRead => this == granted || this == limited;

  /// El sistema todavía permite mostrar el diálogo de permiso
  bool get canAsk => this == notDetermined || this == denied;
}

/// Lee la agenda del teléfono
///
/// Interfaz abstracta (como `TTSService`) para poder usar un fake en los tests
/// sin tocar la agenda real.
abstract class DeviceContactsService {
  Future<ContactsAccess> status();

  /// Muestra el diálogo del sistema (solo si [status] lo permite)
  Future<ContactsAccess> request();

  Future<void> openSettings();

  /// Todos los contactos que tienen algún número válido, ordenados por nombre
  Future<List<DeviceContact>> loadAll();
}

/// Implementación con `flutter_contacts`
class FlutterDeviceContactsService implements DeviceContactsService {
  final IsoCode _region;

  /// [region]: país para interpretar números sin prefijo (por defecto
  /// [PhoneNormalizer.defaultRegion], Venezuela).
  FlutterDeviceContactsService({IsoCode region = PhoneNormalizer.defaultRegion})
      : _region = region;

  @override
  Future<ContactsAccess> status() async {
    final status = await fc.FlutterContacts.permissions.check(fc.PermissionType.read);
    return _map(status);
  }

  @override
  Future<ContactsAccess> request() async {
    final status = await fc.FlutterContacts.permissions.request(fc.PermissionType.read);
    return _map(status);
  }

  @override
  Future<void> openSettings() => fc.FlutterContacts.permissions.openSettings();

  @override
  Future<List<DeviceContact>> loadAll() async {
    final raw = await fc.FlutterContacts.getAll(
      properties: {fc.ContactProperty.phone},
    );

    final contacts = <DeviceContact>[];
    for (final contact in raw) {
      final id = contact.id;
      final name = contact.displayName?.trim();
      if (id == null || name == null || name.isEmpty) continue;

      final phones = <DevicePhone>[];
      final seen = <String>{};
      for (final phone in contact.phones) {
        final international =
            PhoneNormalizer.toInternational(phone.normalizedNumber ?? phone.number, region: _region) ??
                PhoneNormalizer.toInternational(phone.number, region: _region);
        if (international == null || !seen.add(international)) continue;

        phones.add(DevicePhone(
          raw: phone.number,
          international: international,
          isMobile: _labelIsMobile(phone.label.label) ||
              PhoneNormalizer.looksLikeMobile(international),
          label: _labelText(phone.label),
        ));
      }

      if (phones.isNotEmpty) {
        contacts.add(DeviceContact(id: id, name: name, phones: phones));
      }
    }

    contacts.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    developer.log(
      'Loaded ${contacts.length} contacts with a valid phone',
      name: 'DeviceContactsService',
    );
    return contacts;
  }

  static ContactsAccess _map(fc.PermissionStatus status) {
    switch (status) {
      case fc.PermissionStatus.granted:
        return ContactsAccess.granted;
      case fc.PermissionStatus.limited:
        return ContactsAccess.limited;
      case fc.PermissionStatus.denied:
        return ContactsAccess.denied;
      case fc.PermissionStatus.permanentlyDenied:
        return ContactsAccess.permanentlyDenied;
      case fc.PermissionStatus.restricted:
        return ContactsAccess.restricted;
      case fc.PermissionStatus.notDetermined:
        return ContactsAccess.notDetermined;
    }
  }

  static bool _labelIsMobile(fc.PhoneLabel label) =>
      label == fc.PhoneLabel.mobile ||
      label == fc.PhoneLabel.iPhone ||
      label == fc.PhoneLabel.workMobile;

  static String? _labelText(fc.Label<fc.PhoneLabel> label) {
    final custom = label.customLabel;
    if (custom != null && custom.trim().isNotEmpty) return custom.trim();
    switch (label.label) {
      case fc.PhoneLabel.mobile:
      case fc.PhoneLabel.iPhone:
        return 'Móvil';
      case fc.PhoneLabel.home:
        return 'Casa';
      case fc.PhoneLabel.work:
      case fc.PhoneLabel.workMobile:
        return 'Trabajo';
      case fc.PhoneLabel.main:
        return 'Principal';
      default:
        return null;
    }
  }
}
