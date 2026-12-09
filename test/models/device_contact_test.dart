import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/device_contact.dart';

import '../helpers/whatsapp_fakes.dart';

void main() {
  group('DeviceContact: which number to use', () {
    test('a single mobile is used without asking', () {
      expect(lopez.autoPhone?.international, '+34600111222');
      expect(lopez.needsPhoneChoice, isFalse);
    });

    test('mobile wins over a landline', () {
      const contact = DeviceContact(id: 'x', name: 'X', phones: [
        DevicePhone(raw: '', international: '+34912345678', isMobile: false),
        DevicePhone(raw: '', international: '+34600111222', isMobile: true),
      ]);
      expect(contact.autoPhone?.international, '+34600111222');
      expect(contact.needsPhoneChoice, isFalse);
    });

    test('a single non-mobile number is used (there is no other)', () {
      const contact = DeviceContact(id: 'x', name: 'X', phones: [
        DevicePhone(raw: '', international: '+34912345678', isMobile: false),
      ]);
      expect(contact.autoPhone?.international, '+34912345678');
    });

    test('several numbers and no mobile: ask, offering all of them', () {
      expect(gomez.autoPhone, isNull);
      expect(gomez.needsPhoneChoice, isTrue);
      expect(gomez.phoneChoices, hasLength(2));
    });

    test('several mobiles: ask, offering only the mobiles', () {
      const contact = DeviceContact(id: 'x', name: 'X', phones: [
        DevicePhone(raw: '', international: '+34611111111', isMobile: true),
        DevicePhone(raw: '', international: '+34622222222', isMobile: true),
        DevicePhone(raw: '', international: '+34912345678', isMobile: false),
      ]);
      expect(contact.needsPhoneChoice, isTrue);
      expect(contact.phoneChoices.map((p) => p.international),
          ['+34611111111', '+34622222222']);
    });

    test('a contact without numbers needs no choice and has no number', () {
      const contact = DeviceContact(id: 'x', name: 'X', phones: []);
      expect(contact.autoPhone, isNull);
      expect(contact.needsPhoneChoice, isFalse);
    });
  });
}
