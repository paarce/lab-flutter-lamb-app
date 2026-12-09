import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/widgets/phone_choice_sheet.dart';

void main() {
  group('PhoneChoiceSheet.spokenNumber', () {
    test('un número con prefijo internacional dice "más"', () {
      expect(PhoneChoiceSheet.spokenNumber('+34 612 345 678'), 'más 3 4 6 1 2 3 4 5 6 7 8');
      expect(PhoneChoiceSheet.spokenNumber('+58 414-1234567'), 'más 5 8 4 1 4 1 2 3 4 5 6 7');
    });

    test('el "+" entre paréntesis también cuenta', () {
      expect(PhoneChoiceSheet.spokenNumber('(+58) 414'), 'más 5 8 4 1 4');
    });

    test('un número sin prefijo se lee solo con dígitos', () {
      expect(PhoneChoiceSheet.spokenNumber('0414 123'), '0 4 1 4 1 2 3');
    });
  });
}
