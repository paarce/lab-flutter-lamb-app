import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../models/contact.dart';
import '../models/device_contact.dart';
import '../services/device_contacts_service.dart';

/// Estado y búsqueda de los contactos de la agenda del teléfono
///
/// - El permiso se pide **una sola vez**, la primera vez que se necesitan los
///   contactos (pantalla "Mis contactos" o un comando de voz "chat de María").
///   Si se deniega, no se vuelve a insistir: se ofrece abrir Ajustes.
/// - Los contactos se cargan en memoria al conceder el permiso y no se guardan
///   ni salen del dispositivo.
class DeviceContactsProvider extends ChangeNotifier {
  final DeviceContactsService _service;

  DeviceContactsProvider({required DeviceContactsService service}) : _service = service;

  ContactsAccess _access = ContactsAccess.notDetermined;
  List<DeviceContact> _contacts = const [];
  bool _isLoading = false;
  bool _loaded = false;
  String? _error;

  ContactsAccess get access => _access;
  bool get hasAccess => _access.canRead;

  /// iOS 18+: el usuario compartió solo algunos contactos
  bool get hasLimitedAccess => _access == ContactsAccess.limited;

  bool get isLoading => _isLoading;
  String? get error => _error;

  List<DeviceContact> get contacts => _contacts;

  /// Comprueba el permiso (sin preguntar) y carga la agenda si ya se puede leer
  Future<void> refresh() async {
    try {
      _access = await _service.status();
      if (_access.canRead) {
        await _load();
      } else {
        notifyListeners();
      }
    } catch (e, stackTrace) {
      _fail('No pude comprobar el permiso de contactos', e, stackTrace);
    }
  }

  /// Carga la agenda si ya hay permiso y todavía no se había cargado
  Future<void> ensureLoaded() async {
    if (_loaded && _access.canRead) return;
    await refresh();
  }

  /// Pide el permiso al sistema si todavía se puede, y carga la agenda
  Future<ContactsAccess> requestAccess() async {
    try {
      _access = await _service.status();
      if (_access.canAsk) {
        _access = await _service.request();
      }
      if (_access.canRead) {
        await _load();
      } else {
        notifyListeners();
      }
    } catch (e, stackTrace) {
      _fail('No pude pedir el permiso de contactos', e, stackTrace);
    }
    return _access;
  }

  Future<void> openSettings() => _service.openSettings();

  /// Recarga la agenda (por si el usuario añadió contactos desde otra app)
  Future<void> reload() async {
    if (!_access.canRead) return;
    await _load();
  }

  Future<void> _load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      _contacts = await _service.loadAll();
      _loaded = true;
    } catch (e, stackTrace) {
      _fail('No pude leer tus contactos', e, stackTrace);
      return;
    }
    _isLoading = false;
    notifyListeners();
  }

  void _fail(String message, Object error, StackTrace stackTrace) {
    developer.log(
      message,
      name: 'DeviceContactsProvider',
      error: error,
      stackTrace: stackTrace,
    );
    _error = message;
    _isLoading = false;
    notifyListeners();
  }

  /// Busca por nombre, sin importar mayúsculas ni acentos ("maria" encuentra
  /// "María López"). Cada palabra de la búsqueda debe aparecer en el nombre.
  /// Primero los nombres que empiezan por lo escrito.
  List<DeviceContact> search(String query) {
    final tokens = Contact.normalizeString(query)
        .replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return _contacts;

    final matches = <DeviceContact>[];
    final startsWith = <DeviceContact>[];
    for (final contact in _contacts) {
      final name = Contact.normalizeString(contact.name);
      if (!tokens.every(name.contains)) continue;
      (name.startsWith(tokens.first) ? startsWith : matches).add(contact);
    }
    return [...startsWith, ...matches];
  }
}
