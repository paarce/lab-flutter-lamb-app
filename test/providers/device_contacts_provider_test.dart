import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/device_contact.dart';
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

  group('searchSmart: por letras primero, por sonido si no', () {
    DeviceContact c(String id, String name) => DeviceContact(
          id: id,
          name: name,
          phones: [DevicePhone(raw: '600 00 00 0$id', international: '+3460000000$id', isMobile: true, label: 'Móvil')],
        );

    setUp(() async {
      service = FakeDeviceContactsService(
        contacts: [c('1', 'Gilbert'), c('2', 'Carla'), c('3', 'Laura 10'), c('4', 'Beatriz Ferrer')],
      );
      provider = DeviceContactsProvider(service: service);
      await provider.requestAccess();
    });

    test('lo escrito tal cual sigue funcionando (por letras)', () {
      final r = provider.searchSmart('carl');
      expect(r.kind, ContactMatchKind.exact);
      expect(r.contacts.map((x) => x.name), ['Carla']);
      expect(provider.searchSmart('maria').kind, ContactMatchKind.none);
    });

    test('suena igual: se encuentra y es seguro', () {
      for (final q in ['Gilberd', 'gilberdd']) {
        final r = provider.searchSmart(q);
        expect(r.kind, ContactMatchKind.sound, reason: q);
        expect(r.sure, isTrue);
        expect(r.contacts.single.name, 'Gilbert');
      }
      expect(provider.searchSmart('Laura Diez').contacts.single.name, 'Laura 10');
    });

    test('se parece pero no suena igual: aparece, pero no es seguro (se deja elegir)', () {
      final r = provider.searchSmart('Gilberde');
      expect(r.kind, ContactMatchKind.approximate);
      expect(r.sure, isFalse);
      expect(r.contacts.first.name, 'Gilbert');
    });

    test('search() (la pantalla de buscar) también encuentra por sonido', () {
      expect(provider.search('Gilberd').single.name, 'Gilbert');
    });

    test('nada se parece: vacío', () {
      expect(provider.searchSmart('Zacarías').isEmpty, isTrue);
    });

    test('findInSentence en la frase entera, con y sin nombre completo', () {
      expect(provider.findInSentence('Averéchate de Beatriz Ferrer en WhatsApp').contacts.single.name, 'Beatriz Ferrer');
      expect(provider.findInSentence('el chat de Beatriz Ahumada').contacts.single.name, 'Beatriz Ferrer');
      expect(provider.findInSentence('el chat de Beatriz Ahumada', fullName: true).isEmpty, isTrue);
    });
  });
}
