import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../models/voice_log_entry.dart';
import 'app_version.dart';
import 'usage_analytics.dart';

/// Dónde se guarda el registro en el teléfono
abstract class VoiceLogStore {
  Future<void> add(VoiceLogEntry entry);

  /// De más antiguo a más reciente
  Future<List<VoiceLogEntry>> entries();

  /// Ajustes pequeños (interruptor de subida, identificador, hasta dónde se subió)
  Future<String?> readSetting(String key);
  Future<void> writeSetting(String key, String value);
}

/// A dónde se sube (Firestore en la app; falso en los tests)
abstract class VoiceLogUploader {
  Future<void> upload(VoiceLogEntry entry, {required String installId});
}

class HiveVoiceLogStore implements VoiceLogStore {
  static const _logBox = 'voice_log';
  static const _settingsBox = 'settings';

  /// Solo se conservan los últimos: el registro no debe crecer sin límite
  static const maxEntries = 500;

  @override
  Future<void> add(VoiceLogEntry entry) async {
    final box = await Hive.openBox<String>(_logBox);
    await box.add(jsonEncode(entry.toJson()));
    if (box.length > maxEntries) {
      await box.deleteAll(box.keys.take(box.length - maxEntries).toList());
    }
  }

  @override
  Future<List<VoiceLogEntry>> entries() async {
    final box = await Hive.openBox<String>(_logBox);
    final result = <VoiceLogEntry>[];
    for (final raw in box.values) {
      try {
        result.add(VoiceLogEntry.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      } catch (_) {
        // Un registro dañado no debe impedir leer los demás
      }
    }
    return result;
  }

  @override
  Future<String?> readSetting(String key) async =>
      (await Hive.openBox(_settingsBox)).get(key) as String?;

  @override
  Future<void> writeSetting(String key, String value) async =>
      (await Hive.openBox(_settingsBox)).put(key, value);
}

class FirestoreVoiceLogUploader implements VoiceLogUploader {
  FirestoreVoiceLogUploader({
    Future<void> Function(Map<String, Object?> data)? add,
    Future<String?> Function()? appVersion,
  })  : _add = add ?? _addToFirestore,
        _appVersion = appVersion ?? AppVersion.label;

  static const collection = 'voice_logs';

  final Future<void> Function(Map<String, Object?> data) _add;
  final Future<String?> Function() _appVersion;

  /// Si las reglas de Firestore todavía no admiten `appVersion`, se deja de enviar
  /// (el registro sigue llegando, solo sin la versión)
  bool _versionRejected = false;

  static Future<void> _addToFirestore(Map<String, Object?> data) =>
      FirebaseFirestore.instance.collection(collection).add(data);

  @override
  Future<void> upload(VoiceLogEntry entry, {required String installId}) async {
    final base = <String, Object?>{
      ...entry.toJson(),
      'at': Timestamp.fromDate(entry.at),
      'installId': installId,
      'receivedAt': FieldValue.serverTimestamp(),
    };
    final version = _versionRejected ? null : await _appVersion();
    if (version != null) {
      try {
        await _add({...base, 'appVersion': version});
        return;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
        _versionRejected = true;
      }
    }
    await _add(base);
  }
}

/// Registro de las peticiones de voz (para saber qué se pide, si se entiende
/// y si funciona, con o sin internet).
///
/// - **En el teléfono siempre** (últimos [HiveVoiceLogStore.maxEntries]).
/// - **En Firestore solo si quien ayuda lo activa** en "Estado del teléfono"
///   (apagado por defecto). Firestore guarda las escrituras sin internet y las
///   envía al volver la conexión; además, al activar la subida se envían los
///   registros que ya estaban en el teléfono.
/// - Registrar nunca debe romper ni retrasar la voz: todo error se ignora.
class VoiceCommandLog extends ChangeNotifier {
  VoiceCommandLog({VoiceLogStore? store, VoiceLogUploader? uploader})
      : _store = store ?? HiveVoiceLogStore(),
        _uploader = uploader ?? FirestoreVoiceLogUploader();

  static const _remoteKey = 'voice_log_remote';
  static const _installKey = 'voice_log_install_id';
  static const _uploadedUntilKey = 'voice_log_uploaded_until';

  final VoiceLogStore _store;
  final VoiceLogUploader _uploader;

  bool _remoteEnabled = false;
  String? _installId;
  List<VoiceLogEntry> _recent = const [];
  int _total = 0;

  /// ¿Se sube el registro a Firestore?
  bool get remoteEnabled => _remoteEnabled;

  /// Últimos registros, el más reciente primero (máx. 5, para mostrar)
  List<VoiceLogEntry> get recent => _recent;

  /// Cuántos registros hay guardados en el teléfono
  int get total => _total;

  /// Lee los ajustes y los últimos registros
  Future<void> init() async {
    try {
      _remoteEnabled = await _store.readSetting(_remoteKey) == 'on';
      await _syncAnalytics();
      await _refresh();
    } catch (e) {
      developer.log('Could not init the voice log', name: 'VoiceCommandLog', error: e);
    }
  }

  /// Anota una petición. No lanza errores ni espera a la red.
  Future<void> record(VoiceLogEntry entry) async {
    try {
      await _store.add(entry);
      await _refresh();
    } catch (e) {
      developer.log('Could not save the log entry', name: 'VoiceCommandLog', error: e);
    }
    if (_remoteEnabled) _upload(entry);
  }

  /// Activa o apaga la subida. Al activarla se envía lo que ya estaba guardado.
  Future<void> setRemoteEnabled(bool value) async {
    _remoteEnabled = value;
    notifyListeners();
    try {
      await _store.writeSetting(_remoteKey, value ? 'on' : 'off');
      await _syncAnalytics();
      if (value) await _uploadBacklog();
    } catch (e) {
      developer.log('Could not change the upload setting', name: 'VoiceCommandLog', error: e);
    }
  }

  /// El mismo interruptor enciende o apaga las estadísticas de uso (pantallas,
  /// botones, errores, cierres inesperados). Sin contenido personal.
  Future<void> _syncAnalytics() async {
    await UsageAnalytics.instance.setEnabled(
      _remoteEnabled,
      installId: _remoteEnabled ? await _installIdOrCreate() : null,
    );
  }

  Future<void> _refresh() async {
    final all = await _store.entries();
    _total = all.length;
    _recent = all.reversed.take(5).toList();
    notifyListeners();
  }

  Future<String> _installIdOrCreate() async {
    final cached = _installId;
    if (cached != null) return cached;
    var id = await _store.readSetting(_installKey);
    if (id == null || id.isEmpty) {
      final random = Random.secure();
      id = List.generate(12, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await _store.writeSetting(_installKey, id);
    }
    return _installId = id;
  }

  Future<void> _upload(VoiceLogEntry entry) async {
    try {
      final id = await _installIdOrCreate();
      // Sin esperar: sin internet, Firestore lo guarda y lo envía después
      unawaited(_uploader.upload(entry, installId: id).catchError((Object e) {
        developer.log('Could not upload the log entry', name: 'VoiceCommandLog', error: e);
      }));
      await _store.writeSetting(
        _uploadedUntilKey,
        entry.at.millisecondsSinceEpoch.toString(),
      );
    } catch (e) {
      developer.log('Could not upload the log entry', name: 'VoiceCommandLog', error: e);
    }
  }

  Future<void> _uploadBacklog() async {
    final until = int.tryParse(await _store.readSetting(_uploadedUntilKey) ?? '') ?? 0;
    final pending = (await _store.entries())
        .where((e) => e.at.millisecondsSinceEpoch > until)
        .toList();
    for (final entry in pending) {
      await _upload(entry);
    }
  }
}
