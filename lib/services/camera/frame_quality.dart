import 'dart:math' as math;
import 'dart:typed_data';

import '../../config/guided_camera_config.dart';

/// Luminancia (canal Y) de un fotograma de la vista previa de la cámara
class LumaFrame {
  final Uint8List bytes;
  final int width;
  final int height;

  /// Bytes por fila (puede ser mayor que [width] por relleno)
  final int rowStride;

  const LumaFrame({
    required this.bytes,
    required this.width,
    required this.height,
    required this.rowStride,
  });
}

/// Medidas de un fotograma
class FrameAssessment {
  /// Brillo medio (0-255)
  final double brightness;

  /// Varianza del laplaciano en el centro: alto = bordes nítidos (letras)
  final double sharpness;

  /// Diferencia media con el fotograma anterior (0-255); `null` si es el primero
  final double? motion;

  /// Rejilla reducida, para medir el movimiento con el siguiente fotograma
  final Uint8List coarse;

  const FrameAssessment({
    required this.brightness,
    required this.sharpness,
    required this.motion,
    required this.coarse,
  });
}

/// Aviso de la cámara guiada, de más a menos importante
enum CaptureHint {
  dark,
  tooBright,
  moving,
  blurry,

  // Encuadre: a partir del texto reconocido en la vista previa (TextFraming)
  noText,
  tooClose,
  cutLeft,
  cutRight,
  cutTop,
  cutBottom,
  tooFar,

  good,
}

extension CaptureHintText on CaptureHint {
  /// Lo que se dice en voz alta (y se ve en pantalla)
  String get message {
    switch (this) {
      case CaptureHint.dark:
        return 'Hay poca luz. Busca más luz o toca el botón Linterna.';
      case CaptureHint.tooBright:
        return 'Hay demasiado brillo. Inclina un poco el móvil.';
      case CaptureHint.moving:
        return 'Mantén el móvil quieto.';
      case CaptureHint.blurry:
        return 'No se ve nítido. Aleja un poco el móvil y mantenlo quieto.';
      case CaptureHint.noText:
        return 'No veo letras. Apunta a la parte escrita.';
      case CaptureHint.tooClose:
        return 'Está muy cerca y se corta. Aleja un poco el móvil.';
      case CaptureHint.cutLeft:
        return 'Se corta por la izquierda. Mueve el móvil un poco a la izquierda.';
      case CaptureHint.cutRight:
        return 'Se corta por la derecha. Mueve el móvil un poco a la derecha.';
      case CaptureHint.cutTop:
        return 'Se corta por arriba. Mueve el móvil un poco hacia arriba.';
      case CaptureHint.cutBottom:
        return 'Se corta por abajo. Mueve el móvil un poco hacia abajo.';
      case CaptureHint.tooFar:
        return 'Las letras se ven pequeñas. Acerca un poco el móvil.';
      case CaptureHint.good:
        return 'Ya se ve bien. Toca el botón grande para hacer la foto.';
    }
  }
}

/// Mide luz, nitidez y movimiento de los fotogramas de la vista previa
/// (Funcionalidad 13.0). Todo local y sin internet.
///
/// Solo mira el centro de la imagen (60 %), donde debería estar lo que se
/// fotografía, y lo muestrea para que cueste unos milisegundos por fotograma.
class FrameQuality {
  FrameQuality._();

  /// Parte central de la imagen que se analiza (fracción del ancho y del alto)
  static const double _cropFraction = 0.6;

  /// Columnas muestreadas como máximo
  static const int _maxColumns = 360;

  /// Tamaño de la rejilla para medir el movimiento
  static const int _coarseWidth = 32;
  static const int _coarseHeight = 18;

  static FrameAssessment assess(LumaFrame frame, {Uint8List? previousCoarse}) {
    final cropWidth = (frame.width * _cropFraction).floor();
    final cropHeight = (frame.height * _cropFraction).floor();
    final x0 = (frame.width - cropWidth) ~/ 2;
    final y0 = (frame.height - cropHeight) ~/ 2;
    final step = math.max(1, (cropWidth / _maxColumns).ceil());
    final columns = cropWidth ~/ step;
    final rows = cropHeight ~/ step;

    if (columns < 3 || rows < 3) {
      return FrameAssessment(
        brightness: 0,
        sharpness: 0,
        motion: null,
        coarse: Uint8List(_coarseWidth * _coarseHeight),
      );
    }

    // Muestreo del centro
    final grid = Uint8List(columns * rows);
    final bytes = frame.bytes;
    var sum = 0;
    for (var r = 0; r < rows; r++) {
      final rowStart = (y0 + r * step) * frame.rowStride + x0;
      for (var c = 0; c < columns; c++) {
        final index = rowStart + c * step;
        final value = index < bytes.length ? bytes[index] : 0;
        grid[r * columns + c] = value;
        sum += value;
      }
    }
    final brightness = sum / grid.length;

    // Nitidez: varianza del laplaciano (4 vecinos)
    var lapSum = 0.0;
    var lapSquares = 0.0;
    var count = 0;
    for (var r = 1; r < rows - 1; r++) {
      for (var c = 1; c < columns - 1; c++) {
        final i = r * columns + c;
        final lap = 4 * grid[i] - grid[i - 1] - grid[i + 1] - grid[i - columns] - grid[i + columns];
        lapSum += lap;
        lapSquares += lap * lap;
        count++;
      }
    }
    final mean = lapSum / count;
    final sharpness = lapSquares / count - mean * mean;

    // Rejilla reducida (media por celda) para el movimiento
    final coarse = Uint8List(_coarseWidth * _coarseHeight);
    for (var cy = 0; cy < _coarseHeight; cy++) {
      final rStart = cy * rows ~/ _coarseHeight;
      final rEnd = math.max(rStart + 1, (cy + 1) * rows ~/ _coarseHeight);
      for (var cx = 0; cx < _coarseWidth; cx++) {
        final cStart = cx * columns ~/ _coarseWidth;
        final cEnd = math.max(cStart + 1, (cx + 1) * columns ~/ _coarseWidth);
        var cellSum = 0;
        var cellCount = 0;
        for (var r = rStart; r < rEnd && r < rows; r++) {
          for (var c = cStart; c < cEnd && c < columns; c++) {
            cellSum += grid[r * columns + c];
            cellCount++;
          }
        }
        coarse[cy * _coarseWidth + cx] = cellCount == 0 ? 0 : cellSum ~/ cellCount;
      }
    }

    double? motion;
    if (previousCoarse != null && previousCoarse.length == coarse.length) {
      var diff = 0;
      for (var i = 0; i < coarse.length; i++) {
        diff += (coarse[i] - previousCoarse[i]).abs();
      }
      motion = diff / coarse.length;
    }

    return FrameAssessment(
      brightness: brightness,
      sharpness: sharpness,
      motion: motion,
      coarse: coarse,
    );
  }

  /// El aviso más importante para este fotograma
  static CaptureHint hintFor(
    FrameAssessment assessment, {
    int darkBelow = GuidedCameraConfig.darkBelow,
    int brightAbove = GuidedCameraConfig.brightAbove,
    int sharpnessMin = GuidedCameraConfig.sharpnessMin,
    int motionMax = GuidedCameraConfig.motionMax,
  }) {
    if (assessment.brightness < darkBelow) return CaptureHint.dark;
    if (assessment.brightness > brightAbove) return CaptureHint.tooBright;
    final motion = assessment.motion;
    if (motion != null && motion > motionMax) return CaptureHint.moving;
    if (assessment.sharpness < sharpnessMin) return CaptureHint.blurry;
    return CaptureHint.good;
  }
}
