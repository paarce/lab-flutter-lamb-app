import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/services/camera/capture_hint_advisor.dart';
import 'package:lamb/services/camera/frame_quality.dart';
import 'package:lamb/services/camera/photo_processing.dart';
import 'package:image/image.dart' as img;

const int w = 640;
const int h = 360;

/// Fotograma uniforme de brillo [value]
LumaFrame flat(int value, {int stride = w}) =>
    LumaFrame(bytes: Uint8List(stride * h)..fillRange(0, stride * h, value), width: w, height: h, rowStride: stride);

/// Fotograma con "letras": rayas finas negras sobre blanco, desplazadas [shift] px
LumaFrame text({int shift = 0, int background = 220}) {
  final bytes = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final stripe = ((x + shift) ~/ 2) % 3 == 0 && (y ~/ 6) % 2 == 0;
      bytes[y * w + x] = stripe ? 20 : background;
    }
  }
  return LumaFrame(bytes: bytes, width: w, height: h, rowStride: w);
}

/// La misma imagen, pero con un desenfoque fuerte (media 9x9)
LumaFrame blurred(LumaFrame frame) {
  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sum = 0;
      var n = 0;
      for (var dy = -4; dy <= 4; dy++) {
        for (var dx = -4; dx <= 4; dx++) {
          final yy = (y + dy).clamp(0, h - 1);
          final xx = (x + dx).clamp(0, w - 1);
          sum += frame.bytes[yy * w + xx];
          n++;
        }
      }
      out[y * w + x] = sum ~/ n;
    }
  }
  return LumaFrame(bytes: out, width: w, height: h, rowStride: w);
}

void main() {
  group('FrameQuality (cámara guiada, 13.0)', () {
    test('mide el brillo medio del centro', () {
      expect(FrameQuality.assess(flat(30)).brightness, closeTo(30, 0.01));
      expect(FrameQuality.assess(flat(200)).brightness, closeTo(200, 0.01));
    });

    test('ignora el relleno al final de cada fila (rowStride > width)', () {
      final frame = flat(100, stride: w + 64);
      expect(FrameQuality.assess(frame).brightness, closeTo(100, 0.01));
    });

    test('poca luz → "hay poca luz"; quemada → "demasiado brillo"', () {
      expect(FrameQuality.hintFor(FrameQuality.assess(flat(20))), CaptureHint.dark);
      expect(FrameQuality.hintFor(FrameQuality.assess(flat(250))), CaptureHint.tooBright);
    });

    test('texto nítido → bien; el mismo texto desenfocado → borroso', () {
      final sharp = FrameQuality.assess(text());
      final soft = FrameQuality.assess(blurred(text()));
      expect(sharp.sharpness, greaterThan(soft.sharpness * 20));
      // El umbral real se afina en el teléfono; aquí uno entre los dos
      expect(FrameQuality.hintFor(sharp, sharpnessMin: 5000), CaptureHint.good);
      expect(FrameQuality.hintFor(soft, sharpnessMin: 5000), CaptureHint.blurry);
      expect(FrameQuality.hintFor(sharp), CaptureHint.good, reason: 'con el umbral por defecto');
    });

    test('una superficie lisa (sin letras) no se da por buena', () {
      expect(FrameQuality.hintFor(FrameQuality.assess(flat(150))), CaptureHint.blurry);
    });

    test('mide el movimiento entre dos fotogramas', () {
      final first = FrameQuality.assess(text());
      expect(first.motion, isNull, reason: 'el primero no tiene con qué compararse');

      final still = FrameQuality.assess(text(), previousCoarse: first.coarse);
      expect(still.motion, 0);

      final darker = FrameQuality.assess(text(background: 120), previousCoarse: first.coarse);
      expect(darker.motion, greaterThan(20));
      expect(FrameQuality.hintFor(darker), CaptureHint.moving);
    });

    test('la falta de luz es lo primero que se avisa', () {
      final moving = FrameQuality.assess(flat(20), previousCoarse: FrameQuality.assess(flat(55)).coarse);
      expect(FrameQuality.hintFor(moving), CaptureHint.dark);
    });
  });

  group('CaptureHintAdvisor: cuándo hablar', () {
    final t0 = DateTime(2026, 12, 13, 10);
    DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

    CaptureHintAdvisor advisor() => CaptureHintAdvisor(
          stableFor: const Duration(milliseconds: 1000),
          minGap: const Duration(milliseconds: 3000),
          repeatEvery: const Duration(milliseconds: 8000),
        );

    test('un aviso tiene que mantenerse antes de decirse', () {
      final a = advisor();
      expect(a.update(CaptureHint.dark, at(0)), isNull);
      expect(a.update(CaptureHint.dark, at(500)), isNull);
      expect(a.update(CaptureHint.dark, at(1000)), CaptureHint.dark);
      expect(a.current, CaptureHint.dark);
    });

    test('si cambia antes de tiempo, vuelve a empezar la cuenta', () {
      final a = advisor();
      a.update(CaptureHint.dark, at(0));
      expect(a.update(CaptureHint.moving, at(900)), isNull);
      expect(a.update(CaptureHint.moving, at(1500)), isNull);
      expect(a.update(CaptureHint.moving, at(1900)), CaptureHint.moving);
    });

    test('no habla encima de otra frase ni demasiado seguido', () {
      final a = advisor();
      a.update(CaptureHint.dark, at(0));
      expect(a.update(CaptureHint.dark, at(1000), canSpeak: false), isNull);
      expect(a.update(CaptureHint.dark, at(1250)), CaptureHint.dark);

      a.update(CaptureHint.blurry, at(1500));
      expect(a.update(CaptureHint.blurry, at(2600)), isNull, reason: 'han pasado menos de 3 s');
      expect(a.update(CaptureHint.blurry, at(4300)), CaptureHint.blurry);
    });

    test('el mismo problema se repite cada 8 s', () {
      final a = advisor();
      a.update(CaptureHint.blurry, at(0));
      expect(a.update(CaptureHint.blurry, at(1000)), CaptureHint.blurry);
      expect(a.update(CaptureHint.blurry, at(5000)), isNull);
      expect(a.update(CaptureHint.blurry, at(9000)), CaptureHint.blurry);
    });

    test('"ya se ve bien" se dice una vez, y otra vez si empeora y mejora', () {
      final a = advisor();
      a.update(CaptureHint.good, at(0));
      expect(a.update(CaptureHint.good, at(1000)), CaptureHint.good);
      expect(a.update(CaptureHint.good, at(20000)), isNull);

      a.update(CaptureHint.moving, at(21000));
      expect(a.update(CaptureHint.moving, at(22000)), CaptureHint.moving);
      a.update(CaptureHint.good, at(25000));
      expect(a.update(CaptureHint.good, at(26000)), CaptureHint.good);
    });
  });

  group('preparePhotoForReading', () {
    test('reduce la foto al lado máximo y devuelve un JPEG', () {
      final big = img.Image(width: 3000, height: 2000);
      final jpeg = img.encodeJpg(big);
      final out = preparePhotoForReading(PhotoJob(jpeg, maxSide: 1568, quality: 85))!;
      final decoded = img.decodeJpg(out)!;
      expect(decoded.width, 1568);
      expect(decoded.height, 1045);
    });

    test('endereza la foto según el dato EXIF de orientación', () {
      final landscape = img.Image(width: 400, height: 200);
      landscape.exif.imageIfd.orientation = 6; // girada 90º
      final out = preparePhotoForReading(PhotoJob(img.encodeJpg(landscape), maxSide: 1568, quality: 85))!;
      final decoded = img.decodeJpg(out)!;
      expect(decoded.width, 200);
      expect(decoded.height, 400);
    });

    test('bytes que no son una imagen → null', () {
      expect(preparePhotoForReading(PhotoJob(Uint8List.fromList([1, 2, 3]), maxSide: 100, quality: 85)), isNull);
    });
  });
}
