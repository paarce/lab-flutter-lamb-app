import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/health_reading.dart';

void main() {
  group('HealthReading.fromModelResponse', () {
    test('lectura legible: se lee tal cual y termina con la frase fija', () {
      final reading = HealthReading.fromModelResponse(
        '{"legible": true, "problem": "none", "kind": "medicine", '
        '"text": "En la caja pone: Paracetamol, 500 miligramos, comprimidos."}',
      )!;
      expect(reading.legible, isTrue);
      expect(reading.kind, HealthDocKind.medicine);
      expect(reading.spokenText,
          'En la caja pone: Paracetamol, 500 miligramos, comprimidos. Confírmalo con tu médico o farmacéutico.');
    });

    test('no añade la frase fija dos veces', () {
      final reading = HealthReading.fromModelResponse(
        '{"legible": true, "kind": "prescription", '
        '"text": "En la receta pone: Omeprazol. Confírmalo con tu médico o farmacéutico."}',
      )!;
      expect('farmacéutico'.allMatches(reading.spokenText), hasLength(1));
    });

    test('los informes terminan remitiendo al médico', () {
      final reading = HealthReading.fromModelResponse(
        '{"legible": true, "kind": "report", "text": "Es un informe del doctor Pérez."}',
      )!;
      expect(reading.spokenText, endsWith('Si tienes dudas, coméntalo con tu médico.'));
    });

    test('no legible: NUNCA se lee lo que dijo la IA, solo por qué y qué hacer', () {
      final reading = HealthReading.fromModelResponse(
        '{"legible": false, "problem": "glare", "kind": "medicine", "text": "Parece Ibuprofeno"}',
      )!;
      expect(reading.legible, isFalse);
      expect(reading.problem, ReadingProblem.glare);
      expect(reading.spokenText, isNot(contains('Ibuprofeno')));
      expect(reading.spokenText, startsWith('No se lee bien. Hay un reflejo de luz'));
      expect(reading.spokenText, endsWith('Toca Otra foto para intentarlo de nuevo.'));
    });

    test('legible pero sin texto se trata como no legible', () {
      final reading = HealthReading.fromModelResponse('{"legible": true, "kind": "medicine", "text": ""}')!;
      expect(reading.legible, isFalse);
      expect(reading.problem, ReadingProblem.unknown);
    });

    test('respuesta sin JSON: no se lee el texto suelto (podría ser un nombre mal leído)', () {
      final reading = HealthReading.fromModelResponse('Creo que es Paracetamol')!;
      expect(reading.legible, isFalse);
      expect(reading.spokenText, isNot(contains('Paracetamol')));
    });

    test('acepta el JSON envuelto en ```json y quita el markdown', () {
      final reading = HealthReading.fromModelResponse(
        '```json\n{"legible": true, "kind": "lab_results", "text": "**Glucosa**: 90"}\n```',
      )!;
      expect(reading.kind, HealthDocKind.labResults);
      expect(reading.text, 'Glucosa: 90');
    });

    test('respuesta vacía → null', () {
      expect(HealthReading.fromModelResponse('  '), isNull);
    });

    test('cada motivo tiene su consejo, y uno desconocido tiene uno genérico', () {
      for (final problem in ReadingProblem.values) {
        expect(problem.guidance, isNotEmpty, reason: problem.name);
      }
      expect(ReadingProblem.fromWire('cut_right'), ReadingProblem.cutRight);
      expect(ReadingProblem.fromWire('algo_raro'), ReadingProblem.unknown);
      expect(ReadingProblem.fromWire('none'), isNull);
    });
  });
}
