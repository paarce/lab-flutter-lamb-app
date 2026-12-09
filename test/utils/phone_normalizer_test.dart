import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/utils/phone_normalizer.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

void main() {
  group('PhoneNormalizer.toInternational (España)', () {
    test('formats written in many ways give the same international number', () {
      for (final raw in [
        '600 11 22 33',
        '600112233',
        '600-11-22-33',
        '+34 600 11 22 33',
        '+34600112233',
        '0034600112233',
        '(600) 11 22 33',
      ]) {
        expect(
          PhoneNormalizer.toInternational(raw, region: IsoCode.ES),
          '+34600112233',
          reason: raw,
        );
      }
    });

    test('a number from another country keeps its own prefix', () {
      expect(
        PhoneNormalizer.toInternational('+52 55 1234 5678', region: IsoCode.ES),
        '+525512345678',
      );
    });

    test('national numbers use the phone country, not a hardcoded one', () {
      // El código antiguo suponía México (+52) para cualquier número sin prefijo
      expect(
        PhoneNormalizer.toInternational('55 1234 5678', region: IsoCode.MX),
        startsWith('+52'),
      );
      expect(
        PhoneNormalizer.toInternational('600 11 22 33', region: IsoCode.ES),
        startsWith('+34'),
      );
    });

    test('invalid numbers give null', () {
      for (final raw in ['', '   ', '123', 'abc', '+34 12']) {
        expect(PhoneNormalizer.toInternational(raw, region: IsoCode.ES), isNull,
            reason: raw);
      }
    });
  });

  group('PhoneNormalizer.looksLikeMobile', () {
    test('Spanish mobile ranges (6xx / 7xx) are mobiles', () {
      expect(PhoneNormalizer.looksLikeMobile('+34600112233'), isTrue);
      expect(PhoneNormalizer.looksLikeMobile('+34711223344'), isTrue);
    });

    test('Spanish landlines (9xx) are not mobiles', () {
      expect(PhoneNormalizer.looksLikeMobile('+34912345678'), isFalse);
    });
  });

  group('PhoneNormalizer (Venezuela is the default region)', () {
    test('the default region is Venezuela, not the phone language', () {
      expect(PhoneNormalizer.defaultRegion, IsoCode.VE);
    });

    test('the national "0" is dropped: 0414 123 4567 -> +58 414 1234567', () {
      for (final raw in [
        '0414 123 4567',
        '04141234567',
        '0414-123-4567',
        '(0414) 123 4567',
        '414 1234567',
        '4141234567',
        '+58 414 123 4567',
        '+584141234567',
        '00584141234567',
      ]) {
        expect(PhoneNormalizer.toInternational(raw), '+584141234567',
            reason: raw);
      }
    });

    test('the leading 0 never survives after the +58 prefix', () {
      for (final raw in ['0412 1234567', '0414 1234567', '0416 1234567',
          '0424 1234567', '0426 1234567']) {
        final result = PhoneNormalizer.toInternational(raw)!;
        expect(result, startsWith('+58'), reason: raw);
        expect(result, isNot(startsWith('+580')), reason: raw);
      }
    });

    test('all Venezuelan mobile operators are recognized as mobiles', () {
      for (final prefix in ['0412', '0414', '0416', '0424', '0426']) {
        final international =
            PhoneNormalizer.toInternational('$prefix 1234567')!;
        expect(PhoneNormalizer.looksLikeMobile(international), isTrue,
            reason: prefix);
      }
    });

    test('Venezuelan landlines are valid but not mobiles', () {
      final fixed = PhoneNormalizer.toInternational('0212 123 4567');
      expect(fixed, '+582121234567');
      expect(PhoneNormalizer.looksLikeMobile(fixed!), isFalse);
    });

    test('a number with another country prefix keeps it', () {
      expect(PhoneNormalizer.toInternational('+34 600 11 22 33'),
          '+34600112233');
      expect(PhoneNormalizer.toInternational('+57 300 123 4567'),
          '+573001234567');
    });

    test('a local number without area code is discarded, not guessed', () {
      expect(PhoneNormalizer.toInternational('123 4567'), isNull);
    });
  });
}
