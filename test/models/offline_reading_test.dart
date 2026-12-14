import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/offline_reading.dart';
import 'package:lamb/services/ocr/on_device_text_recognizer.dart';

OcrLine line(String text, [List<double?>? confidences]) {
  final words = text.split(' ');
  return OcrLine(
    text: text,
    box: Rect.zero,
    words: [for (var i = 0; i < words.length; i++) OcrWord(words[i], confidence: confidences?[i])],
  );
}

void main() {
  group('OfflineReading (lectura sin internet, 13.5)', () {
    test('el aviso va SIEMPRE antes del texto, y el cierre después', () {
      final reading = OfflineReading.fromPage(OcrPage(lines: [line('Paracetamol'), line('500 mg')]));
      final spoken = reading.spokenText;
      expect(spoken, startsWith(OfflineReading.warning));
      expect(spoken.indexOf('Paracetamol'), greaterThan(OfflineReading.warning.length - 1));
      expect(spoken, endsWith(OfflineReading.closing));
      expect(spoken, contains('Paracetamol. 500 miligramos.'));
    });

    test('el aviso dice que puede no ser fiable y remite al médico o farmacéutico', () {
      expect(OfflineReading.warning, contains('No tengo internet'));
      expect(OfflineReading.warning, contains('Puede que no sea fiable'));
      expect(OfflineReading.warning, contains('Confírmalo con tu médico o farmacéutico'));
    });

    test('una palabra dudosa se dice como dudosa, nunca se corrige', () {
      final reading = OfflineReading.fromPage(OcrPage(lines: [line('Paracetrnol 500', [0.3, 0.9])]));
      expect(reading.displayText, '(dudosa: Paracetrnol) 500');
      expect(reading.spokenText, contains('(dudosa: Paracetrnol)'));
    });

    test('sin confianza (iOS) se lee tal cual', () {
      final reading = OfflineReading.fromPage(OcrPage(lines: [line('Ibuprofeno 600', [null, null])]));
      expect(reading.displayText, 'Ibuprofeno 600');
    });

    test('sin texto (o casi): no hay aviso de lectura, se dice que no se reconoce nada', () {
      final reading = OfflineReading.fromPage(OcrPage(lines: [line('a.')]));
      expect(reading.hasText, isFalse);
      expect(reading.spokenText, OfflineReading.noText);
    });

    test('las unidades se dicen como se leen, solo detrás de un número', () {
      expect(OfflineReading.spokenUnits('500mg, 5 ml y 1 g'), '500 miligramos, 5 mililitros y 1 gramos');
      expect(OfflineReading.spokenUnits('20 mcg 10% UI'), '20 microgramos 10 por ciento UI');
      expect(OfflineReading.spokenUnits('mg suelto y gotas'), 'mg suelto y gotas');
      expect(OfflineReading.spokenUnits('2 gotas'), '2 gotas', reason: '"g" de "gotas" no es una unidad');
    });
  });
}
