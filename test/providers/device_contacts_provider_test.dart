import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/providers/device_contacts_provider.dart';
import 'package:lamb/services/device_contacts_service.dart';

import '../helpers/whatsapp_fakes.dart';

void main() {
  late FakeDeviceContactsService service;
  late DeviceContactsProvider provider;

  setUp(() {
    service = FakeDeviceContactsService(
      access: ContactsAccess.notDetermined,
      contacts: [gomez, lopez, perez, ruiz],
    );
    provider = DeviceContactsProvider(service: service);
  });

  group('permission (asked once, never behind the user\'s back)', () {
    test('refresh() never shows the system dialog', () async {
      await provider.refresh();

      expect(service.requests, 0);
      expect(provider.hasAccess, isFalse);
      expect(service.loads, 0, reason: 'no permission: no contacts read');
    });

    test('requestAccess() asks once and loads the contacts when granted',
        () async {
      await provider.requestAccess();

      expect(service.requests, 1);
      expect(provider.hasAccess, isTrue);
      expect(provider.contacts, hasLength(4));
    });

    test('once granted, it is not asked again', () async {
      await provider.requestAccess();
      await provider.requestAccess();

      expect(service.requests, 1);
    });

    test('denied: nothing is loaded', () async {
      service.accessAfterRequest = ContactsAccess.denied;
      await provider.requestAccess();

      expect(provider.hasAccess, isFalse);
      expect(provider.contacts, isEmpty);
      expect(service.loads, 0);
    });

    test('permanently denied: the dialog is not shown again', () async {
      service.access = ContactsAccess.permanentlyDenied;
      await provider.requestAccess();

      expect(service.requests, 0);
      expect(provider.access, ContactsAccess.permanentlyDenied);
    });

    test('limited access (iOS 18) can read and is flagged', () async {
      service.accessAfterRequest = ContactsAccess.limited;
      await provider.requestAccess();

      expect(provider.hasAccess, isTrue);
      expect(provider.hasLimitedAccess, isTrue);
    });

    test('granting it later in Settings is picked up by refresh()', () async {
      service.access = ContactsAccess.permanentlyDenied;
      await provider.refresh();
      expect(provider.hasAccess, isFalse);

      service.access = ContactsAccess.granted;
      await provider.refresh();
      expect(provider.hasAccess, isTrue);
      expect(provider.contacts, isNotEmpty);
    });

    test('openSettings is forwarded to the service', () async {
      await provider.openSettings();
      expect(service.settingsOpened, 1);
    });
  });

  group('search', () {
    setUp(() async => provider.requestAccess());

    test('ignora puntuación de la búsqueda ("maría." encuentra "María")', () {
      expect(provider.search('maría.'), hasLength(2));
      expect(provider.search('"María",'), hasLength(2));
    });

    test('ignores case and accents ("maria" finds "María")', () {
      expect(provider.search('maria').map((c) => c.name),
          containsAll(['María López', 'María Pérez']));
      expect(provider.search('MARÍA'), hasLength(2));
      expect(provider.search('gomez').single.name, 'Juan Gómez');
    });

    test('every word must match, in any order', () {
      expect(provider.search('lopez maria').single.name, 'María López');
      expect(provider.search('maria zzz'), isEmpty);
    });

    test('names that start with the search come first', () {
      // "ana" está al principio de "Ana Ruiz" y dentro de otros nombres
      final names = provider.search('an').map((c) => c.name).toList();
      expect(names.first, 'Ana Ruiz');
    });

    test('an empty search returns the whole agenda', () {
      expect(provider.search(''), hasLength(4));
      expect(provider.search('   '), hasLength(4));
    });

    test('no match gives an empty list', () {
      expect(provider.search('pedro'), isEmpty);
    });
  });
}
