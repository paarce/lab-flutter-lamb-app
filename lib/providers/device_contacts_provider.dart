import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../models/contact.dart';
import '../models/device_contact.dart';
import '../services/device_contacts_service.dart';
import '../utils/name_matcher.dart';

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
  ///
  /// Si así no sale nada, busca **por cómo suena** ("Gilberd" encuentra "Gilbert",
  /// "Laura Diez" encuentra "Laura 10"): ver [searchSmart].
  List<DeviceContact> search(String query) => searchSmart(query).contacts;

  /// Como [search], diciendo además **cómo** se encontró: eso decide si se abre
  /// el chat sin preguntar o se deja elegir.
  ContactSearch searchSmart(String query) {
    final exact = _searchExact(query);
    if (exact.isNotEmpty || NameMatcher.tokens(query).isEmpty) {
      return ContactSearch(exact, ContactMatchKind.exact);
    }
    return _bySound(NameMatcher.rank(query, _contacts, (c) => c.name));
  }

  /// Qué contacto se nombra dentro de una frase entera, aunque el reconocimiento
  /// la haya torcido ("Averéchate de Beatriz Ferrer en WhatsApp")
  ///
  /// Con [fullName], solo contactos cuyo nombre entero aparece en la frase.
  ContactSearch findInSentence(String sentence, {bool fullName = false}) => _bySound(
        NameMatcher.findInSentence(sentence, _contacts, (c) => c.name, fullName: fullName),
      );

  ContactSearch _bySound(List<NameMatch<DeviceContact>> ranked) {
    if (ranked.isEmpty) return const ContactSearch([], ContactMatchKind.none);
    final strong = ranked.where((m) => m.strong).toList();
    if (strong.isNotEmpty) {
      return ContactSearch([for (final m in strong) m.item], ContactMatchKind.sound);
    }
    // Solo "suena igual" se abre sin preguntar. Una letra de diferencia puede ser otra
    // persona (Carlos / Carla, Mario / María): se deja elegir.
    return ContactSearch([for (final m in ranked) m.item], ContactMatchKind.approximate);
  }

  List<DeviceContact> _searchExact(String query) {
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

/// Cómo se encontraron los contactos de una búsqueda
enum ContactMatchKind {
  /// Las palabras escritas aparecen en el nombre
  exact,

  /// No aparecen, pero suenan igual (o casi): "Gilberd" → "Gilbert"
  sound,

  /// Se parecen algo, sin seguridad: se deja elegir
  approximate,

  /// Nada
  none,
}

/// Resultado de buscar un contacto por nombre
class ContactSearch {
  const ContactSearch(this.contacts, this.kind);

  final List<DeviceContact> contacts;
  final ContactMatchKind kind;

  bool get isEmpty => contacts.isEmpty;

  /// ¿Es seguro abrir su chat sin preguntar? (se encontró de verdad, no "algo parecido")
  bool get sure => kind == ContactMatchKind.exact || kind == ContactMatchKind.sound;
}
