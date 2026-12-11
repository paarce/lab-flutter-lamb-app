import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/models/contact.dart';
import 'package:lamb/models/image_chat_turn.dart';
import 'package:lamb/models/image_description.dart';
import 'package:lamb/services/contact_storage_service.dart';
import 'package:lamb/services/elevenlabs_service.dart';
import 'package:lamb/services/gallery_service.dart';
import 'package:lamb/services/tts/tts_config.dart';
import 'package:lamb/services/tts/tts_service.dart';
import 'package:lamb/services/image_reader_service.dart';

/// Galería en memoria con [count] fotos (ids "img-0", "img-1"...)
class FakeGalleryService implements GalleryService {
  FakeGalleryService({
    this.count = 3,
    this.permission = GalleryPermission.granted,
    this.bytes,
  });

  final int count;
  GalleryPermission permission;

  /// Bytes devueltos por [loadImageBytes]. `null` = foto no disponible.
  final Uint8List? bytes;

  final List<int> requestedPages = [];
  int settingsOpened = 0;

  @override
  Future<GalleryPermission> requestPermission() async => permission;

  @override
  Future<List<GalleryImage>> loadImages({
    required int page,
    required int pageSize,
  }) async {
    requestedPages.add(page);
    final start = page * pageSize;
    final end = (start + pageSize).clamp(0, count);
    if (start >= count) return const [];
    return [
      for (var i = start; i < end; i++)
        GalleryImage(id: 'img-$i', createdAt: DateTime(2026, 1, 1)),
    ];
  }

  @override
  Future<Uint8List?> loadImageBytes(
    GalleryImage image, {
    required int maxSide,
    int quality = 85,
  }) async =>
      bytes;

  @override
  Future<void> openSettings() async => settingsOpened++;
}

/// Lector de fotos (IA) controlable desde el test
///
/// Por defecto responde al instante con una descripción por foto. Con
/// [manual] = true, cada llamada queda pendiente hasta completar el
/// [Completer] correspondiente en [pending] (o [pendingAnswers]).
class FakeImageReaderService implements ImageReaderService {
  FakeImageReaderService({this.manual = false, this.error});

  final bool manual;

  /// Si no es null, todas las llamadas fallan con este error
  AppError? error;

  int calls = 0;
  bool disposed = false;
  final List<Completer<ImageDescription>> pending = [];

  /// Preguntas recibidas en [askAboutImage]
  final List<String> questions = [];

  /// Historial recibido en cada pregunta (copia)
  final List<List<ImageChatTurn>> histories = [];

  /// Bytes recibidos en cada llamada (descripción y preguntas)
  final List<Uint8List> sentBytes = [];

  final List<Completer<String>> pendingAnswers = [];

  @override
  String get providerName => 'fake';

  @override
  Future<ImageDescription> describeImage(Uint8List jpegBytes) {
    calls++;
    sentBytes.add(jpegBytes);
    if (error != null) return Future.error(error!);
    if (manual) {
      final completer = Completer<ImageDescription>();
      pending.add(completer);
      return completer.future;
    }
    return Future.value(describe(calls));
  }

  @override
  Future<String> askAboutImage(
    Uint8List jpegBytes, {
    required ImageDescription description,
    required List<ImageChatTurn> history,
    required String question,
  }) {
    questions.add(question);
    histories.add(List.of(history));
    sentBytes.add(jpegBytes);
    if (error != null) return Future.error(error!);
    if (manual) {
      final completer = Completer<String>();
      pendingAnswers.add(completer);
      return completer.future;
    }
    return Future.value(answer(question));
  }

  static ImageDescription describe(int n) => ImageDescription(
        kind: ImageKind.photo,
        spokenText: 'Descripción $n',
      );

  static String answer(String question) => 'Respuesta a: $question';

  @override
  void dispose() => disposed = true;
}

/// TTS que registra lo que se "dice"
class FakeTTSService implements TTSService {
  final List<String> spoken = [];
  int stops = 0;
  bool _speaking = false;
  double _volume = 1.0;
  double _speed = TTSConfig.speed;

  @override
  Future<void> speak(
    String text, {
    VoidCallback? onStart,
    VoidCallback? onComplete,
    Function(String)? onError,
  }) async {
    spoken.add(text);
    _speaking = true;
    onStart?.call();
  }

  @override
  Future<void> stop() async {
    stops++;
    _speaking = false;
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  double get volume => _volume;

  @override
  double get speed => _speed;

  @override
  Future<void> setSpeed(double speed) async =>
      _speed = speed.clamp(TTSConfig.minSpeed, TTSConfig.maxSpeed).toDouble();

  @override
  Future<void> setVolume(double volume) async =>
      _volume = volume.clamp(0.0, 1.0).toDouble();

  @override
  Future<void> increaseVolume({double step = 0.1}) async {}

  @override
  Future<void> decreaseVolume({double step = 0.1}) async {}

  @override
  bool get isSpeaking => _speaking;
}

/// STT controlable: el test "dice" frases con [say]
class FakeSpeechService implements ElevenLabsService {
  StreamController<String>? _controller;

  @override
  void Function()? onConnected;

  /// Simula que el servidor de voz acepta la conexión
  void connect() => onConnected?.call();

  /// Simula que no se puede conectar (sin internet)
  void failToConnect() => _controller?.addError(const SpeechUnavailableException());
  int starts = 0;
  int stops = 0;

  bool get isListening => _controller != null && !_controller!.isClosed;

  @override
  Stream<String> startListening() {
    starts++;
    _controller = StreamController<String>();
    return _controller!.stream;
  }

  /// Emite una transcripción parcial o final
  void say(String transcript) => _controller?.add(transcript);

  @override
  Future<void> stopListening() async => stops++;

  @override
  Future<void> dispose() async => _controller?.close();
}

/// Almacenamiento de contactos en memoria (sin Hive)
class FakeContactStorageService implements ContactStorageService {
  FakeContactStorageService([List<Contact> initial = const []])
      : _contacts = List.of(initial);

  final List<Contact> _contacts;

  @override
  bool get isInitialized => true;

  @override
  Future<void> init() async {}

  @override
  List<Contact> getAll() => List.unmodifiable(_contacts);

  @override
  Contact? getById(String id) {
    for (final c in _contacts) {
      if (c.id == id) return c;
    }
    return null;
  }

  @override
  Future<void> save(Contact contact) async {
    _contacts.removeWhere((c) => c.id == contact.id);
    _contacts.add(contact);
  }

  @override
  Future<void> delete(String id) async =>
      _contacts.removeWhere((c) => c.id == id);

  @override
  Contact? findByName(String query) {
    for (final c in _contacts) {
      if (c.matchesQuery(query)) return c;
    }
    return null;
  }

  @override
  bool get canAddMore => _contacts.length < ContactStorageService.maxContacts;

  @override
  int get count => _contacts.length;

  @override
  Future<void> close() async {}
}
