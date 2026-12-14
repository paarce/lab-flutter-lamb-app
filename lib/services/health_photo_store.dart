import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:photo_manager/photo_manager.dart';

import '../models/health_reading.dart';

/// Álbum de la galería donde se guarda una foto de Salud (Funcionalidad 13.3)
///
/// Álbumes planos con el prefijo "Lamb" (en iOS no hay subcarpetas y en
/// Android el álbum se llama como la carpeta: "Medicinas" a secas se mezclaría
/// con los de otras apps).
enum HealthAlbum {
  reports('Lamb Informes', 'Informe'),
  prescriptions('Lamb Recetas', 'Receta'),
  medicines('Lamb Medicinas', 'Medicina');

  const HealthAlbum(this.albumName, this.filePrefix);

  final String albumName;
  final String filePrefix;

  static List<String> get allNames => [for (final a in values) a.albumName];

  /// Según lo que dijo la IA; si no se sabe (sin internet), según la opción del menú
  static HealthAlbum forReading(HealthSubject subject, HealthDocKind? kind) => switch (kind) {
        HealthDocKind.medicine => HealthAlbum.medicines,
        HealthDocKind.prescription => HealthAlbum.prescriptions,
        HealthDocKind.report || HealthDocKind.labResults => HealthAlbum.reports,
        _ => subject == HealthSubject.medicine ? HealthAlbum.medicines : HealthAlbum.reports,
      };

  /// "Medicina 2026-12-13 10.30.15.jpg"
  String fileName(DateTime when) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '$filePrefix ${when.year}-${two(when.month)}-${two(when.day)} '
        '${two(when.hour)}.${two(when.minute)}.${two(when.second)}.jpg';
  }
}

/// Guarda fotos de Salud en la galería del teléfono
abstract class HealthPhotoStore {
  /// Devuelve false si no se pudo guardar
  Future<bool> save(Uint8List jpeg, HealthAlbum album, DateTime when);
}

class PhotoManagerHealthPhotoStore implements HealthPhotoStore {
  @override
  Future<bool> save(Uint8List jpeg, HealthAlbum album, DateTime when) async {
    try {
      final fileName = album.fileName(when);
      if (!kIsWeb && Platform.isIOS) {
        final permission = await PhotoManager.requestPermissionExtend();
        if (!permission.hasAccess) return false;
        final asset = await PhotoManager.editor.saveImage(jpeg, filename: fileName, title: fileName);
        final albumPath = await _iosAlbum(album.albumName);
        if (albumPath != null) await PhotoManager.editor.copyAssetToPath(asset: asset, pathEntity: albumPath);
      } else {
        // Android 10+: carpeta propia en Imágenes, sin permiso extra
        await PhotoManager.editor.saveImage(
          jpeg,
          filename: fileName,
          title: fileName,
          relativePath: 'Pictures/${album.albumName}',
        );
      }
      developer.log('Saved health photo in ${album.albumName}', name: 'HealthPhotoStore');
      return true;
    } catch (e, stackTrace) {
      developer.log('Could not save health photo', name: 'HealthPhotoStore', error: e, stackTrace: stackTrace);
      return false;
    }
  }

  Future<AssetPathEntity?> _iosAlbum(String name) async {
    final paths = await PhotoManager.getAssetPathList(type: RequestType.image);
    for (final path in paths) {
      if (path.name == name) return path;
    }
    return PhotoManager.editor.darwin.createAlbum(name);
  }
}

/// ¿Ya aceptó el usuario guardar fotos de salud en la galería? Se pregunta la
/// primera vez: la foto quedará en la galería y, si hay copia en la nube
/// (Google Fotos, iCloud), también allí.
abstract class HealthSaveConsent {
  Future<bool> isGranted();
  Future<void> grant();
}

class HiveHealthSaveConsent implements HealthSaveConsent {
  static const _box = 'settings';
  static const _key = 'health_save_consent_v1';

  @override
  Future<bool> isGranted() async {
    try {
      return (await Hive.openBox(_box)).get(_key) == true;
    } catch (e) {
      developer.log('Could not read save consent', name: 'HealthSaveConsent', error: e);
      return false;
    }
  }

  @override
  Future<void> grant() async {
    try {
      await (await Hive.openBox(_box)).put(_key, true);
    } catch (e) {
      developer.log('Could not store save consent', name: 'HealthSaveConsent', error: e);
    }
  }
}
