import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Trabajo para [preparePhotoForReading] (se ejecuta con `compute`, en otro isolate)
class PhotoJob {
  final Uint8List bytes;
  final int maxSide;
  final int quality;

  const PhotoJob(this.bytes, {required this.maxSide, required this.quality});
}

/// Deja la foto de la cámara lista para leer (Funcionalidad 13.0):
/// - La endereza: la cámara guarda la orientación como dato EXIF en vez de
///   girar los píxeles, y no todos los lectores lo respetan.
/// - La reduce a [PhotoJob.maxSide] de lado mayor (más grande no mejora la
///   lectura y tarda más en enviarse).
/// - La comprime a JPEG.
///
/// Devuelve `null` si los bytes no son una imagen.
Uint8List? preparePhotoForReading(PhotoJob job) {
  final decoded = img.decodeImage(job.bytes);
  if (decoded == null) return null;

  var image = img.bakeOrientation(decoded);
  final longest = math.max(image.width, image.height);
  if (longest > job.maxSide) {
    image = image.width >= image.height
        ? img.copyResize(image, width: job.maxSide, interpolation: img.Interpolation.average)
        : img.copyResize(image, height: job.maxSide, interpolation: img.Interpolation.average);
  }
  return img.encodeJpg(image, quality: job.quality);
}
