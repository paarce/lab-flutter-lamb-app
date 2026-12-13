import 'dart:developer' as developer;
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Palabra reconocida en una imagen
class OcrWord {
  final String text;

  /// Confianza 0-1; `null` si el sistema no la da (iOS)
  final double? confidence;

  const OcrWord(this.text, {this.confidence});
}

/// Línea de texto reconocida, con su posición en la imagen (derecha)
class OcrLine {
  final String text;
  final List<OcrWord> words;
  final Rect box;

  const OcrLine({required this.text, required this.words, required this.box});
}

/// Todo el texto reconocido en una imagen
class OcrPage {
  final List<OcrLine> lines;

  /// Tamaño de la imagen ya derecha (`null` si no se conoce)
  final Size? size;

  const OcrPage({required this.lines, this.size});

  static const empty = OcrPage(lines: []);

  /// Letras y números reconocidos (para saber si hay algo que leer)
  int get characterCount =>
      lines.fold(0, (sum, line) => sum + line.text.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').length);
}

/// Reconocimiento de texto en el propio teléfono, sin internet (Funcionalidad 13.5)
///
/// Lo usan la lectura de Salud sin conexión (foto ya hecha) y los avisos de
/// encuadre de la cámara guiada (fotogramas de la vista previa).
abstract class OnDeviceTextRecognizer {
  /// Lee una foto JPEG
  Future<OcrPage> readJpeg(Uint8List jpeg);

  /// Lee un fotograma NV21 de la vista previa (Android). [rotationDegrees]:
  /// cuánto hay que girarlo para verlo derecho.
  Future<OcrPage> readNv21(
    Uint8List bytes, {
    required int width,
    required int height,
    required int rotationDegrees,
  });

  Future<void> close();
}

/// Google ML Kit, alfabeto latino (incluye español). El modelo va dentro de la
/// app: funciona sin internet y sin Google Play.
class MlKitTextRecognizer implements OnDeviceTextRecognizer {
  final TextRecognizer _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  @override
  Future<OcrPage> readJpeg(Uint8List jpeg) async {
    // ML Kit lee JPEG desde un archivo (desde bytes solo acepta NV21/YV12)
    final dir = await Directory.systemTemp.createTemp('lamb_ocr');
    try {
      final file = File('${dir.path}/photo.jpg');
      await file.writeAsBytes(jpeg, flush: true);
      final result = await _recognizer.processImage(InputImage.fromFilePath(file.path));
      return _toPage(result, null);
    } finally {
      try {
        await dir.delete(recursive: true);
      } catch (e) {
        developer.log('Could not delete OCR temp file', name: 'MlKitTextRecognizer', error: e);
      }
    }
  }

  @override
  Future<OcrPage> readNv21(
    Uint8List bytes, {
    required int width,
    required int height,
    required int rotationDegrees,
  }) async {
    final rotation = switch (rotationDegrees) {
      90 => InputImageRotation.rotation90deg,
      180 => InputImageRotation.rotation180deg,
      270 => InputImageRotation.rotation270deg,
      _ => InputImageRotation.rotation0deg,
    };
    final result = await _recognizer.processImage(InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(width.toDouble(), height.toDouble()),
        rotation: rotation,
        format: InputImageFormat.nv21,
        bytesPerRow: width,
      ),
    ));
    final turned = rotationDegrees == 90 || rotationDegrees == 270;
    return _toPage(result, turned ? Size(height.toDouble(), width.toDouble()) : Size(width.toDouble(), height.toDouble()));
  }

  OcrPage _toPage(RecognizedText result, Size? size) => OcrPage(
        size: size,
        lines: [
          for (final block in result.blocks)
            for (final line in block.lines)
              OcrLine(
                text: line.text,
                box: line.boundingBox,
                words: [for (final e in line.elements) OcrWord(e.text, confidence: e.confidence)],
              ),
        ],
      );

  @override
  Future<void> close() => _recognizer.close();
}
