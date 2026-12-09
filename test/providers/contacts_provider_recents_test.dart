import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/contact.dart';
import 'package:lamb/providers/contacts_provider.dart';

import '../helpers/image_reader_fakes.dart';

void main() {
  late FakeContactStorageService storage;
  late ContactsProvider recents;

  setUp(() async {
    storage = FakeContactStorageService();
    recents = ContactsProvider(storageService: storage);
    await recents.init();
  });

  Future<void> open(String id, int day, {String? phone}) => recents.recordChatOpened(
        id: id,
        name: 'Contacto $id',
        phoneNumber: phone ?? '+58414000000$day',
        openedAt: DateTime(2026, 12, day),
      );

  group('recents', () {
    test('the newest chat comes first', () async {
      await open('a', 1);
      await open('b', 3);
      await open('c', 2);

      expect(recents.contacts.map((c) => c.id), ['b', 'c', 'a']);
    });

    test('opening the same contact again moves it to the top, no duplicate',
        () async {
      await open('a', 1);
      await open('b', 2);
      await open('a', 3);

      expect(recents.contacts.map((c) => c.id), ['a', 'b']);
      expect(recents.count, 2);
    });

    test('reopening updates the phone number if it changed in the agenda',
        () async {
      await open('a', 1, phone: '+584141111111');
      await open('a', 2, phone: '+584249999999');

      expect(recents.contacts.single.phoneNumber, '+584249999999');
    });

    test('keeps only the 8 most recent: the oldest is dropped', () async {
      for (var day = 1; day <= 8; day++) {
        await open('c$day', day);
      }
      expect(recents.count, 8);

      await open('nuevo', 9);

      expect(recents.count, 8);
      expect(recents.contacts.first.id, 'nuevo');
      expect(recents.contacts.any((c) => c.id == 'c1'), isFalse,
          reason: 'c1 was the oldest');
      expect(recents.contacts.any((c) => c.id == 'c2'), isTrue);
    });

    test('reopening one of the 8 does not evict anybody', () async {
      for (var day = 1; day <= 8; day++) {
        await open('c$day', day);
      }

      await open('c1', 9);

      expect(recents.count, 8);
      expect(recents.contacts.first.id, 'c1');
    });

    test('contacts saved before lastOpenedAt existed go last', () async {
      await storage.save(
        // Sin lastOpenedAt, como los guardados por versiones anteriores
        Contact(id: 'legacy', name: 'Antiguo', phoneNumber: '+584140000000'),
      );
      await recents.loadContacts();
      await open('a', 1);

      expect(recents.contacts.first.id, 'a');
      expect(recents.contacts.last.id, 'legacy');
    });

    test('a storage failure never throws (opening the chat must not break)',
        () async {
      final broken = ContactsProvider(storageService: _BrokenStorage());

      await expectLater(
        broken.recordChatOpened(id: 'a', name: 'A', phoneNumber: '+584140000000'),
        completes,
      );
    });

    test('deleteContact removes a recent', () async {
      await open('a', 1);
      await recents.deleteContact('a');
      expect(recents.contacts, isEmpty);
    });
  });
}

class _BrokenStorage extends FakeContactStorageService {
  @override
  Future<void> save(Contact contact) async => throw StateError('disk full');
}
