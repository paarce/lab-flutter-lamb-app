import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../models/contact.dart';
import '../services/contact_storage_service.dart';

/// State management provider for WhatsApp favorite contacts
///
/// Manages up to 8 favorite contacts with:
/// - CRUD operations
/// - Fuzzy search by name
/// - Loading state
///
/// Usage:
/// ```dart
/// final provider = context.read<ContactsProvider>();
/// await provider.loadContacts();
/// final contact = provider.findByName('María');
/// ```
class ContactsProvider extends ChangeNotifier {
  final ContactStorageService _storageService;

  List<Contact> _contacts = [];
  bool _isLoading = false;
  String? _error;

  /// All contacts sorted by sortOrder/name
  List<Contact> get contacts => List.unmodifiable(_contacts);

  /// Whether contacts are currently loading
  bool get isLoading => _isLoading;

  /// Last error message (if any)
  String? get error => _error;

  /// Whether more contacts can be added (max 8)
  bool get canAddMore => _contacts.length < ContactStorageService.maxContacts;

  /// Current contact count
  int get count => _contacts.length;

  /// Maximum allowed contacts
  int get maxContacts => ContactStorageService.maxContacts;

  ContactsProvider({
    required ContactStorageService storageService,
  }) : _storageService = storageService;

  /// Initializes the provider and loads contacts from storage
  ///
  /// Call this once during app startup
  Future<void> init() async {
    developer.log('Initializing ContactsProvider', name: 'ContactsProvider');

    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      await _storageService.init();
      _contacts = _sorted(_storageService.getAll());

      developer.log(
        'Loaded ${_contacts.length} contacts',
        name: 'ContactsProvider',
      );
    } catch (e, stackTrace) {
      developer.log(
        'Failed to initialize contacts',
        name: 'ContactsProvider',
        error: e,
        stackTrace: stackTrace,
      );
      _error = 'Error cargando contactos';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Loads contacts from storage (refresh)
  Future<void> loadContacts() async {
    if (!_storageService.isInitialized) {
      await init();
      return;
    }

    try {
      _isLoading = true;
      _error = null;
      notifyListeners();

      _contacts = _sorted(_storageService.getAll());
    } catch (e, stackTrace) {
      developer.log(
        'Failed to load contacts',
        name: 'ContactsProvider',
        error: e,
        stackTrace: stackTrace,
      );
      _error = 'Error cargando contactos';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Anota que se acaba de abrir el chat de un contacto (**recientes**)
  ///
  /// Se llama sola después de abrir un chat con éxito: el usuario no tiene que
  /// guardar nada. Se conservan los [maxContacts] últimos; si ya hay 8 y este es
  /// nuevo, se descarta el más antiguo. Abrir de nuevo un contacto ya guardado lo
  /// sube al principio (sin duplicarlo) y actualiza su número por si cambió en la
  /// agenda.
  ///
  /// [id] es el identificador del contacto en la agenda del teléfono. [phoneNumber]
  /// debe venir ya en formato internacional (`+584141234567`).
  ///
  /// Nunca lanza: si falla el guardado solo se registra, porque no debe impedir
  /// que el chat se abra.
  Future<void> recordChatOpened({
    required String id,
    required String name,
    required String phoneNumber,
    DateTime? openedAt,
  }) async {
    try {
      final saved = _sorted(_storageService.getAll());
      final existing = _storageService.getById(id);

      if (existing == null && saved.length >= maxContacts) {
        // El más antiguo es el último de la lista ordenada por recientes
        await _storageService.delete(saved.last.id);
      }

      await _storageService.save(Contact(
        id: id,
        name: name.trim(),
        phoneNumber: phoneNumber,
        createdAt: existing?.createdAt,
        lastOpenedAt: openedAt ?? DateTime.now(),
      ));

      _error = null;
      _contacts = _sorted(_storageService.getAll());
      notifyListeners();
    } catch (e, stackTrace) {
      developer.log(
        'Failed to record recent chat',
        name: 'ContactsProvider',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// Más reciente primero. Los guardados antes de existir `lastOpenedAt` van al
  /// final.
  List<Contact> _sorted(List<Contact> contacts) {
    final sorted = List<Contact>.of(contacts);
    sorted.sort((a, b) {
      final byRecency = (b.lastOpenedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(a.lastOpenedAt ?? DateTime.fromMillisecondsSinceEpoch(0));
      return byRecency != 0 ? byRecency : a.name.compareTo(b.name);
    });
    return sorted;
  }

  /// Updates an existing contact
  Future<bool> updateContact(Contact contact) async {
    developer.log(
      'Updating contact: ${contact.id}',
      name: 'ContactsProvider',
    );

    try {
      _error = null;

      await _storageService.save(contact);
      _contacts = _sorted(_storageService.getAll());

      developer.log(
        'Contact updated: ${contact.name}',
        name: 'ContactsProvider',
      );

      notifyListeners();
      return true;
    } catch (e, stackTrace) {
      developer.log(
        'Failed to update contact',
        name: 'ContactsProvider',
        error: e,
        stackTrace: stackTrace,
      );
      _error = 'Error actualizando contacto';
      notifyListeners();
      return false;
    }
  }

  /// Deletes a contact by ID
  Future<bool> deleteContact(String id) async {
    developer.log(
      'Deleting contact: $id',
      name: 'ContactsProvider',
    );

    try {
      _error = null;

      await _storageService.delete(id);
      _contacts = _sorted(_storageService.getAll());

      developer.log(
        'Contact deleted',
        name: 'ContactsProvider',
      );

      notifyListeners();
      return true;
    } catch (e, stackTrace) {
      developer.log(
        'Failed to delete contact',
        name: 'ContactsProvider',
        error: e,
        stackTrace: stackTrace,
      );
      _error = 'Error eliminando contacto';
      notifyListeners();
      return false;
    }
  }

  /// Finds a contact by name using fuzzy matching
  ///
  /// Used by voice commands to find contacts by spoken name
  Contact? findByName(String query) {
    // First try using storage service (more robust)
    if (_storageService.isInitialized) {
      return _storageService.findByName(query);
    }

    // Fallback to in-memory search
    final normalizedQuery = _normalizeString(query);

    // Try exact match first
    for (final contact in _contacts) {
      if (contact.normalizedName == normalizedQuery) {
        return contact;
      }
    }

    // Try partial match
    for (final contact in _contacts) {
      if (contact.matchesQuery(query)) {
        return contact;
      }
    }

    return null;
  }

  /// Gets a contact by ID
  Contact? getById(String id) {
    try {
      return _contacts.firstWhere((c) => c.id == id);
    } catch (e) {
      return null;
    }
  }

  /// Clears any error state
  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// Normalizes a string for fuzzy matching
  String _normalizeString(String input) {
    var result = input.toLowerCase().trim();

    const accents = 'áéíóúüñÁÉÍÓÚÜÑ';
    const noAccents = 'aeiouunAEIOUUN';

    for (var i = 0; i < accents.length; i++) {
      result = result.replaceAll(accents[i], noAccents[i]);
    }

    return result;
  }

  @override
  void dispose() {
    developer.log('Disposing ContactsProvider', name: 'ContactsProvider');
    _storageService.close();
    super.dispose();
  }
}
