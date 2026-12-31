import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_category.dart';
import 'package:lamb/errors/error_codes.dart';
import 'package:lamb/providers/health_reader_provider.dart';
import 'package:lamb/models/health_reading.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/ocr/on_device_text_recognizer.dart';
import 'package:lamb/services/spoken_question_recorder.dart';
import 'package:lamb/services/usage_analytics.dart';

import '../helpers/health_fakes.dart';
import '../helpers/image_reader_fakes.dart';

class _Events extends NoopAnalyticsBackend {
  final log = <(String, Map<String, Object>)>[];
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async => log.add((name, parameters));

  List<Map<String, Object>> of(String name) => [for (final e in log) if (e.$1 == name) e.$2];
}

Future<void> settle([int ms = 20]) => Future.delayed(Duration(milliseconds: ms));

/// Qué se anota de cada lectura de Salud (medicina o informe): para saber si se usa,
/// si se lee bien y si hace falta el respaldo del teléfono. Nunca el texto leído.
void main() {
  final photo = Uint8List.fromList([1, 2, 3]);
  late _Events events;
  late UsageAnalytics previous;
  late FakeHealthReaderService reader;
  late FakeTTSService tts;
  late FakeTextRecognizer ocr;
  late ConnectivityService connectivity;
  late FakeSpeechService speech;
  var online = true;

  HealthReaderProvider build({HealthSubject subject = HealthSubject.medicine, bool withOcr = true}) =>
      HealthReaderProvider(
        subject: subject,
        reader: reader,
        tts: tts,
        ocr: withOcr ? ocr : null,
        connectivity: connectivity,
        store: FakeHealthPhotoStore(),
        consent: FakeHealthSaveConsent(),
        recorder: SpokenQuestionRecorder(
          speech: speech,
          connectivity: connectivity,
          requestMicPermission: () async => true,
          transcriptGrace: const Duration(milliseconds: 5),
        ),
        now: () => DateTime(2026, 12, 31, 10),
      );

  setUp(() async {
    previous = UsageAnalytics.instance;
    events = _Events();
    UsageAnalytics.instance = UsageAnalytics.forTesting(events);
    await UsageAnalytics.instance.setEnabled(true, installId: 'id');
    reader = FakeHealthReaderService();
    tts = FakeTTSService();
    speech = FakeSpeechService();
    ocr = FakeTextRecognizer(FakeTextRecognizer.lines(['Paracetamol', '500 mg']));
    online = true;
    connectivity = ConnectivityService(probe: () async => online);
  });

  tearDown(() => UsageAnalytics.instance = previous);

  test('una medicina que se lee bien', () async {
    await build().readPhoto(photo);
    expect(events.of('health_read'), [
      {'subject': 'medicine', 'result': 'ok'}
    ]);
  });

  test('un informe, con su propio nombre', () async {
    await build(subject: HealthSubject.document).readPhoto(photo);
    expect(events.of('health_read').single['subject'], 'document');
  });

  test('no legible: dice por qué (borrosa, oscura...)', () async {
    reader.reading = FakeHealthReaderService.blurry;
    await build().readPhoto(photo);
    final e = events.of('health_read').single;
    expect(e['result'], 'unreadable');
    expect(e['detail'], 'blurry');
  });

  test('la IA falla y se lee con el teléfono: se distingue de "sin internet"', () async {
    reader.error = AppError(
      category: ErrorCategory.llm,
      code: ErrorCodes.llmApiKeyInvalid,
      technicalMessage: '403',
      userMessage: '',
      canRetry: false,
    );
    await build().readPhoto(photo);
    final e = events.of('health_read').single;
    expect(e['result'], 'basic_ai_failed');
    expect(e['detail'], ErrorCodes.llmApiKeyInvalid);
  });

  test('sin internet: lectura básica del teléfono', () async {
    online = false;
    await connectivity.check();
    await build().readPhoto(photo);
    expect(events.of('health_read').single['result'], 'basic_no_internet');
  });

  test('el teléfono tampoco reconoce texto', () async {
    online = false;
    await connectivity.check();
    ocr.page = OcrPage.empty;
    await build().readPhoto(photo);
    expect(events.of('health_read').single['result'], 'no_text');
  });

  test('fallo sin respaldo del teléfono', () async {
    reader.error = AppError(
      category: ErrorCategory.llm,
      code: ErrorCodes.llmTimeout,
      technicalMessage: 'timeout',
      userMessage: '',
      canRetry: true,
    );
    await build(withOcr: false).readPhoto(photo);
    final e = events.of('health_read').single;
    expect(e['result'], 'failed');
    expect(e['detail'], ErrorCodes.llmTimeout);
  });

  test('guardar la foto y volver a leer con internet', () async {
    final p = build();
    await p.readPhoto(photo);
    await p.savePhoto(consentGiven: true);
    await p.readWithInternet();

    final actions = events.of('health_action');
    expect(actions.map((a) => a['action']), ['save', 'read_online']);
    expect(actions.first['ok'], 1);
  });

  test('una pregunta que se contesta y una que falla', () async {
    final p = build();
    await p.readPhoto(photo);
    await p.startQuestion();
    speech.say('¿cuándo caduca?');
    await settle();
    await p.finishQuestion();

    reader.error = AppError(
      category: ErrorCategory.llm,
      code: ErrorCodes.llmTimeout,
      technicalMessage: 'x',
      userMessage: '',
      canRetry: true,
    );
    await p.startQuestion();
    speech.say('otra pregunta');
    await settle();
    await p.finishQuestion();

    final questions = events.of('health_action').where((a) => a['action'] == 'question').toList();
    expect(questions.map((q) => q['ok']), [1, 0]);
  });

  test('nunca lleva lo leído ni lo preguntado', () async {
    final p = build();
    await p.readPhoto(photo);
    await p.startQuestion();
    speech.say('¿cuándo caduca?');
    await settle();
    await p.finishQuestion();

    final all = events.log.map((e) => e.$2.values.join(' ')).join(' ');
    expect(all, isNot(contains('Paracetamol')));
    expect(all, isNot(contains('caduca')));
  });

  test('con las estadísticas apagadas no se anota nada', () async {
    await UsageAnalytics.instance.setEnabled(false);
    await build().readPhoto(photo);
    expect(events.log, isEmpty);
  });
}
