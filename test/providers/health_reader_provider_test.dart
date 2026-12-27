import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_category.dart';
import 'package:lamb/errors/error_codes.dart';
import 'package:lamb/models/health_reading.dart';
import 'package:lamb/models/offline_reading.dart';
import 'package:lamb/providers/health_reader_provider.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/health_photo_store.dart';
import 'package:lamb/services/ocr/on_device_text_recognizer.dart';
import 'package:lamb/services/spoken_question_recorder.dart';

import '../helpers/health_fakes.dart';
import '../helpers/image_reader_fakes.dart';

Future<void> settle([int ms = 20]) => Future.delayed(Duration(milliseconds: ms));

void main() {
  final photo = Uint8List.fromList([1, 2, 3]);

  late FakeTTSService tts;
  late FakeHealthReaderService reader;
  late FakeSpeechService speech;
  late bool online;
  late HealthReaderProvider provider;

  setUp(() {
    tts = FakeTTSService();
    reader = FakeHealthReaderService();
    speech = FakeSpeechService();
    online = true;
    provider = HealthReaderProvider(
      subject: HealthSubject.medicine,
      reader: reader,
      tts: tts,
      recorder: SpokenQuestionRecorder(
        speech: speech,
        connectivity: ConnectivityService(probe: () async => online),
        requestMicPermission: () async => true,
        transcriptGrace: const Duration(milliseconds: 5),
      ),
    );
  });

  test('lee la foto, la dice en voz alta y termina con la frase fija', () async {
    await provider.readPhoto(photo);

    expect(reader.subjects.single, HealthSubject.medicine);
    expect(provider.status, HealthReaderStatus.done);
    expect(tts.spoken.first, 'Foto hecha. Leyendo, un momento.',
        reason: 'la cámara ya no habla tras la foto: aquí se dice una sola vez');
    expect(tts.spoken.last, 'En la caja pone: Paracetamol, 500 miligramos. Confírmalo con tu médico o farmacéutico.');
  });

  test('no legible: dice por qué y cómo repetir, sin leer nada dudoso', () async {
    reader.reading = FakeHealthReaderService.blurry;
    await provider.readPhoto(photo);

    expect(provider.status, HealthReaderStatus.unreadable);
    expect(tts.spoken.last, startsWith('No se lee bien. Está borroso.'));
    expect(provider.canAsk, isFalse, reason: 'no se pregunta sobre algo que no se ha leído');
  });

  test('si la IA falla, publica el error y no reintenta sola', () async {
    reader.error = AppError(
      category: ErrorCategory.network,
      code: ErrorCodes.netNoInternet,
      technicalMessage: 'offline',
      userMessage: '',
      canRetry: true,
    );
    await provider.readPhoto(photo);

    expect(provider.status, HealthReaderStatus.failed);
    expect(provider.lastErrorSource, HealthErrorSource.reading);
    expect(provider.takePendingError()?.code, ErrorCodes.netNoInternet);
    expect(reader.readPhotos, hasLength(1));

    reader.error = null;
    await provider.retryReading();
    expect(provider.status, HealthReaderStatus.done);
    expect(tts.spoken, contains('Leyendo, un momento.'), reason: 'la misma foto no es "foto hecha"');
  });

  test('una lectura de la foto anterior que llega tarde se descarta', () async {
    reader.pendingRead = Completer<HealthReading>();
    unawaited(provider.readPhoto(photo));
    await settle();

    final old = reader.pendingRead!;
    reader.pendingRead = null;
    reader.reading = FakeHealthReaderService.blurry;
    await provider.readPhoto(Uint8List.fromList([9]));
    old.complete(FakeHealthReaderService.legibleMedicine);
    await settle();

    expect(provider.status, HealthReaderStatus.unreadable);
  });

  test('preguntar por voz sobre lo leído', () async {
    await provider.readPhoto(photo);

    await provider.startQuestion();
    expect(provider.questionState, HealthQuestionState.listening);
    speech.say('¿cuándo caduca?');
    await settle();
    expect(provider.liveTranscript, '¿cuándo caduca?');

    await provider.finishQuestion();
    expect(reader.questions.single, '¿cuándo caduca?');
    expect(provider.turns.single.answer, 'Respuesta a: ¿cuándo caduca?');
    expect(provider.questionState, HealthQuestionState.idle);
    expect(tts.spoken.last, 'Respuesta a: ¿cuándo caduca?');
  });

  test('sin internet no se empieza a grabar: se avisa', () async {
    final recorderConnectivity = ConnectivityService(probe: () async => false);
    await recorderConnectivity.check();
    provider = HealthReaderProvider(
      subject: HealthSubject.medicine,
      reader: reader,
      tts: tts,
      recorder: SpokenQuestionRecorder(speech: speech, connectivity: recorderConnectivity),
    );
    await provider.readPhoto(photo);

    await provider.startQuestion();
    expect(provider.questionState, HealthQuestionState.idle);
    expect(provider.takePendingError()?.code, ErrorCodes.netNoInternet);
    expect(speech.starts, 0);
  });

  test('si no se oyó nada, lo dice y no pregunta a la IA', () async {
    await provider.readPhoto(photo);
    await provider.startQuestion();
    await provider.finishQuestion();

    expect(reader.questions, isEmpty);
    expect(tts.spoken.last, startsWith('No te escuché.'));
  });

  test('una foto nueva borra la lectura y las preguntas anteriores', () async {
    await provider.readPhoto(photo);
    await provider.startQuestion();
    speech.say('¿qué es?');
    await settle();
    await provider.finishQuestion();
    expect(provider.turns, hasLength(1));

    await provider.readPhoto(Uint8List.fromList([4, 5]));
    expect(provider.turns, isEmpty);
  });

  test('al cerrar libera el servicio de IA', () {
    provider.dispose();
    expect(reader.disposed, isTrue);
  });

  group('sin internet (13.5)', () {
    late FakeTextRecognizer ocr;
    late ConnectivityService connectivity;

    setUp(() async {
      ocr = FakeTextRecognizer(FakeTextRecognizer.lines(['Paracetamol', '500 mg']));
      online = false;
      connectivity = ConnectivityService(probe: () async => online);
      await connectivity.check();
      provider = HealthReaderProvider(
        subject: HealthSubject.medicine,
        reader: reader,
        tts: tts,
        ocr: ocr,
        connectivity: connectivity,
      );
    });

    test('lee el texto del teléfono con el aviso ANTES, sin llamar a la IA', () async {
      await provider.readPhoto(photo);

      expect(reader.readPhotos, isEmpty);
      expect(provider.status, HealthReaderStatus.offlineDone);
      expect(tts.spoken.last, startsWith(OfflineReading.warning));
      expect(tts.spoken.last, contains('Paracetamol. 500 miligramos.'));
      expect(provider.canAsk, isFalse, reason: 'sin preguntas hasta que haya conexión');
      expect(provider.canReadOnline, isFalse);
    });

    test('sin texto reconocido: lo dice, sin aviso de lectura', () async {
      ocr.page = OcrPage.empty;
      await provider.readPhoto(photo);

      expect(provider.status, HealthReaderStatus.offlineNoText);
      expect(tts.spoken.last, OfflineReading.noText);
    });

    test('al volver internet lo avisa una vez y ofrece "Leer con internet"', () async {
      await provider.readPhoto(photo);
      online = true;
      await connectivity.check();
      await connectivity.check();

      expect(provider.canReadOnline, isTrue);
      expect(tts.spoken.where((t) => t.startsWith('Ya hay internet')), hasLength(1));

      await provider.readWithInternet();
      expect(reader.readPhotos, hasLength(1));
      expect(provider.status, HealthReaderStatus.done);
      expect(provider.offlineReading, isNull);
    });

    test('si la red se cae mientras lee la IA, pasa a la lectura del teléfono', () async {
      online = true;
      await connectivity.check();
      reader.error = AppError(
        category: ErrorCategory.network,
        code: ErrorCodes.netNoInternet,
        technicalMessage: 'socket',
        userMessage: '',
        canRetry: true,
      );

      await provider.readPhoto(photo);

      expect(provider.status, HealthReaderStatus.offlineDone);
      expect(provider.takePendingError(), isNull, reason: 'no hay diálogo de error: se lee igualmente');
      expect(ocr.jpegReads, 1);
    });

    for (final failure in <String, AppError>{
      'clave rechazada (país sin servicio)': AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.llmApiKeyInvalid,
        technicalMessage: 'HTTP 403',
        userMessage: '',
        canRetry: false,
      ),
      'sin clave configurada': AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.llmApiKeyMissing,
        technicalMessage: 'missing',
        userMessage: '',
        canRetry: false,
      ),
      'saturada': AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.llmRateLimitExceeded,
        technicalMessage: '429',
        userMessage: '',
        canRetry: true,
      ),
      'tiempo agotado': AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.llmTimeout,
        technicalMessage: 'timeout',
        userMessage: '',
        canRetry: true,
      ),
      'respuesta vacía': AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.visionEmptyResponse,
        technicalMessage: 'empty',
        userMessage: '',
        canRetry: true,
      ),
    }.entries) {
      test('IA con internet: ${failure.key} → lectura del teléfono, sin error', () async {
        online = true;
        await connectivity.check();
        reader.error = failure.value;

        await provider.readPhoto(photo);

        expect(provider.status, HealthReaderStatus.offlineDone);
        expect(provider.takePendingError(), isNull, reason: 'no hay diálogo de error');
        expect(provider.offlineBecauseNoInternet, isFalse);
        expect(connectivity.isOnline, isTrue, reason: 'hay internet: no se marca como sin conexión');
        expect(tts.spoken.last, startsWith(OfflineReading.aiWarning));
        expect(tts.spoken.last, isNot(contains('No tengo internet')));
        expect(tts.spoken.last, contains('Paracetamol. 500 miligramos.'));
        expect(provider.canReadOnline, isTrue, reason: 'se puede reintentar con la IA');
      });
    }

    test('IA con internet falla y el teléfono no reconoce texto: lo dice sin hablar de internet', () async {
      online = true;
      await connectivity.check();
      reader.error = AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.llmApiKeyInvalid,
        technicalMessage: '403',
        userMessage: '',
        canRetry: false,
      );
      ocr.page = OcrPage.empty;

      await provider.readPhoto(photo);

      expect(provider.status, HealthReaderStatus.offlineNoText);
      expect(tts.spoken.last, OfflineReading.aiNoText);
      expect(provider.takePendingError(), isNull);
    });

    test('con la IA caída y con internet no dice "Ya hay internet" al cambiar la conexión', () async {
      online = true;
      await connectivity.check();
      reader.error = AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.llmApiKeyInvalid,
        technicalMessage: '403',
        userMessage: '',
        canRetry: false,
      );
      await provider.readPhoto(photo);
      online = false;
      await connectivity.check();
      online = true;
      await connectivity.check();

      expect(tts.spoken.where((t) => t.startsWith('Ya hay internet')), isEmpty);
    });

    test('Repetir vuelve a decir el aviso antes del texto', () async {
      await provider.readPhoto(photo);
      await provider.repeat();
      expect(tts.spoken.last, startsWith(OfflineReading.warning));
    });

    test('al cerrar libera el reconocimiento de texto', () {
      provider.dispose();
      expect(ocr.closed, isTrue);
    });
  });

  group('guardar en la galería (13.3)', () {
    late FakeHealthPhotoStore store;
    late FakeHealthSaveConsent consent;

    setUp(() {
      store = FakeHealthPhotoStore();
      consent = FakeHealthSaveConsent();
      provider = HealthReaderProvider(
        subject: HealthSubject.document,
        reader: reader,
        tts: tts,
        store: store,
        consent: consent,
        now: () => DateTime(2026, 12, 13, 10, 30, 5),
      );
    });

    test('la primera vez hay que preguntar; al aceptar, se recuerda', () async {
      await provider.readPhoto(photo);
      expect(await provider.needsSaveConsent(), isTrue);

      await provider.savePhoto(consentGiven: true);

      expect(consent.granted, isTrue);
      expect(await provider.needsSaveConsent(), isFalse);
    });

    test('se guarda en el álbum de lo que se leyó, con fecha en el nombre', () async {
      await provider.readPhoto(photo); // la IA dice que es una medicina
      await provider.savePhoto();

      expect(store.albums.single, HealthAlbum.medicines);
      expect(store.fileNames.single, 'Medicina 2026-12-13 10.30.05.jpg');
      expect(provider.saved, isTrue);
      expect(provider.canSave, isFalse, reason: 'una sola vez por foto');
      expect(tts.spoken.last, startsWith('Foto guardada en el álbum Lamb Medicinas.'));
    });

    test('si no se pudo guardar, lo dice y se puede reintentar', () async {
      store.succeeds = false;
      await provider.readPhoto(photo);
      await provider.savePhoto();

      expect(provider.saved, isFalse);
      expect(provider.canSave, isTrue);
      expect(tts.spoken.last, 'No pude guardar la foto. Pide ayuda a un familiar.');
    });

    test('una foto nueva se puede volver a guardar; releer la misma no', () async {
      await provider.readPhoto(photo);
      await provider.savePhoto();
      await provider.retryReading();
      expect(provider.saved, isTrue);

      await provider.readPhoto(Uint8List.fromList([9, 9]));
      expect(provider.saved, isFalse);
    });

    test('sin saber el tipo (lectura sin internet), se usa la opción del menú', () {
      expect(HealthAlbum.forReading(HealthSubject.document, null), HealthAlbum.reports);
      expect(HealthAlbum.forReading(HealthSubject.medicine, null), HealthAlbum.medicines);
      expect(HealthAlbum.forReading(HealthSubject.document, HealthDocKind.prescription), HealthAlbum.prescriptions);
      expect(HealthAlbum.allNames, ['Lamb Informes', 'Lamb Recetas', 'Lamb Medicinas']);
    });
  });
}
