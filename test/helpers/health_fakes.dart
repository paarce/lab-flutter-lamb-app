import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';

import 'package:lamb/models/health_reading.dart';
import 'package:lamb/models/image_chat_turn.dart';
import 'package:lamb/services/health_photo_store.dart';
import 'package:lamb/services/health_reader_service.dart';
import 'package:lamb/services/ocr/on_device_text_recognizer.dart';

/// Lectura de Salud controlable desde el test
class FakeHealthReaderService implements HealthReaderService {
  FakeHealthReaderService({this.reading = legibleMedicine, this.error});

  static const legibleMedicine = HealthReading(
    legible: true,
    kind: HealthDocKind.medicine,
    text: 'En la caja pone: Paracetamol, 500 miligramos.',
  );

  static const blurry = HealthReading(
    legible: false,
    problem: ReadingProblem.blurry,
    kind: HealthDocKind.medicine,
    text: '',
  );

  HealthReading reading;
  Object? error;

  /// Si no es null, la lectura espera a que el test lo complete
  Completer<HealthReading>? pendingRead;

  final List<Uint8List> readPhotos = [];
  final List<HealthSubject> subjects = [];
  final List<String> questions = [];
  bool disposed = false;

  @override
  String get providerName => 'fake';

  @override
  Future<HealthReading> read(Uint8List jpegBytes, HealthSubject subject) {
    readPhotos.add(jpegBytes);
    subjects.add(subject);
    if (error != null) return Future.error(error!);
    final pending = pendingRead;
    if (pending != null) return pending.future;
    return Future.value(reading);
  }

  @override
  Future<String> ask(
    Uint8List jpegBytes, {
    required HealthSubject subject,
    required HealthReading reading,
    required List<ImageChatTurn> history,
    required String question,
  }) {
    questions.add(question);
    if (error != null) return Future.error(error!);
    return Future.value('Respuesta a: $question');
  }

  @override
  void dispose() => disposed = true;
}

/// Reconocimiento de texto del teléfono, con el resultado que diga el test
class FakeTextRecognizer implements OnDeviceTextRecognizer {
  FakeTextRecognizer([this.page = OcrPage.empty]);

  OcrPage page;
  int jpegReads = 0;
  bool closed = false;

  static OcrPage lines(List<String> texts, {double? confidence}) => OcrPage(lines: [
        for (final t in texts)
          OcrLine(
            text: t,
            words: [for (final w in t.split(' ')) OcrWord(w, confidence: confidence)],
            box: Rect.zero,
          ),
      ]);

  @override
  Future<OcrPage> readJpeg(Uint8List jpeg) async {
    jpegReads++;
    return page;
  }

  @override
  Future<OcrPage> readNv21(Uint8List bytes,
          {required int width, required int height, required int rotationDegrees}) async =>
      page;

  @override
  Future<void> close() async => closed = true;
}

/// Galería en memoria para las fotos de Salud
class FakeHealthPhotoStore implements HealthPhotoStore {
  bool succeeds = true;
  final List<HealthAlbum> albums = [];
  final List<String> fileNames = [];

  @override
  Future<bool> save(Uint8List jpeg, HealthAlbum album, DateTime when) async {
    if (!succeeds) return false;
    albums.add(album);
    fileNames.add(album.fileName(when));
    return true;
  }
}

/// Permiso para guardar, en memoria
class FakeHealthSaveConsent implements HealthSaveConsent {
  FakeHealthSaveConsent({this.granted = false});

  bool granted;

  @override
  Future<bool> isGranted() async => granted;

  @override
  Future<void> grant() async => granted = true;
}
