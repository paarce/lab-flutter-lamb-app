import 'dart:math' as math;

import '../ocr/on_device_text_recognizer.dart';
import 'frame_quality.dart';

/// Avisos de encuadre de la cámara guiada a partir del texto que reconoce el
/// teléfono en la vista previa (Funcionalidad 13.0 + 13.5): ¿hay letras?,
/// ¿se cortan por un lado?, ¿se ven demasiado pequeñas?
///
/// Es la parte menos fiable de la cámara: depende de que el reconocimiento vea
/// el texto. Los márgenes salen de pruebas sintéticas; hay que afinarlos con
/// papeles y cajas reales.
class TextFraming {
  TextFraming._();

  /// Una línea a menos de esta fracción del borde se considera cortada
  static const double edgeMargin = 0.02;

  /// Alto mediano de línea (fracción del lado corto de la imagen) por debajo
  /// del cual las letras se ven pequeñas
  static const double minLineHeight = 0.025;

  /// `null` si el encuadre parece bien (o no se puede saber)
  static CaptureHint? hintFor(OcrPage page) {
    final size = page.size;
    if (size == null || size.width <= 0 || size.height <= 0) return null;

    final lines = page.lines.where((l) => l.text.trim().length >= 2).toList();
    if (lines.isEmpty) return CaptureHint.noText;

    final marginX = size.width * edgeMargin;
    final marginY = size.height * edgeMargin;
    final left = lines.any((l) => l.box.left <= marginX);
    final right = lines.any((l) => l.box.right >= size.width - marginX);
    final top = lines.any((l) => l.box.top <= marginY);
    final bottom = lines.any((l) => l.box.bottom >= size.height - marginY);

    if ((left && right) || (top && bottom)) return CaptureHint.tooClose;
    if (left) return CaptureHint.cutLeft;
    if (right) return CaptureHint.cutRight;
    if (top) return CaptureHint.cutTop;
    if (bottom) return CaptureHint.cutBottom;

    final heights = lines.map((l) => l.box.height).toList()..sort();
    final median = heights[heights.length ~/ 2];
    if (median < math.min(size.width, size.height) * minLineHeight) return CaptureHint.tooFar;
    return null;
  }

  /// Une el aviso de calidad (luz, movimiento, nitidez: cada fotograma) con el
  /// de encuadre (más lento). La calidad manda: sin buena imagen, el
  /// reconocimiento de texto no sirve.
  static CaptureHint combine(CaptureHint quality, CaptureHint? framing) {
    if (quality != CaptureHint.good) return quality;
    return framing ?? CaptureHint.good;
  }
}
