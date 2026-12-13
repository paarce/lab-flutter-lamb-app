import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/services/camera/frame_quality.dart';
import 'package:lamb/services/camera/text_framing.dart';
import 'package:lamb/services/ocr/on_device_text_recognizer.dart';

const size = Size(1080, 1920);

OcrPage page(List<Rect> boxes) => OcrPage(
      size: size,
      lines: [for (final b in boxes) OcrLine(text: 'Paracetamol', words: const [], box: b)],
    );

void main() {
  group('TextFraming: avisos de encuadre con el texto de la vista previa', () {
    test('texto centrado y de buen tamaño → nada que avisar', () {
      expect(TextFraming.hintFor(page([const Rect.fromLTWH(200, 800, 600, 80)])), isNull);
    });

    test('sin letras → "no veo letras"', () {
      expect(TextFraming.hintFor(page([])), CaptureHint.noText);
    });

    test('una línea pegada a un borde → se corta por ese lado', () {
      expect(TextFraming.hintFor(page([const Rect.fromLTWH(0, 800, 600, 80)])), CaptureHint.cutLeft);
      expect(TextFraming.hintFor(page([const Rect.fromLTWH(500, 800, 580, 80)])), CaptureHint.cutRight);
      expect(TextFraming.hintFor(page([const Rect.fromLTWH(200, 5, 600, 80)])), CaptureHint.cutTop);
      expect(TextFraming.hintFor(page([const Rect.fromLTWH(200, 1850, 600, 70)])), CaptureHint.cutBottom);
    });

    test('se corta por los dos lados → está demasiado cerca', () {
      expect(TextFraming.hintFor(page([const Rect.fromLTWH(0, 800, 1080, 80)])), CaptureHint.tooClose);
    });

    test('letras muy pequeñas → acércalo', () {
      expect(TextFraming.hintFor(page([const Rect.fromLTWH(400, 900, 200, 12)])), CaptureHint.tooFar);
    });

    test('sin tamaño de imagen no se puede saber', () {
      expect(TextFraming.hintFor(const OcrPage(lines: [])), isNull);
    });

    test('la calidad manda sobre el encuadre', () {
      expect(TextFraming.combine(CaptureHint.moving, CaptureHint.cutLeft), CaptureHint.moving);
      expect(TextFraming.combine(CaptureHint.good, CaptureHint.cutLeft), CaptureHint.cutLeft);
      expect(TextFraming.combine(CaptureHint.good, null), CaptureHint.good);
    });
  });
}
