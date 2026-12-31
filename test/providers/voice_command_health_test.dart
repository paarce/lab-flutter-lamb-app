import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/health_reading.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/screens/health_reader_screen.dart';
import 'package:lamb/screens/image_reader_screen.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/voice_command_log.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/voice_log_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late bool online;
  late ConnectivityService connectivity;
  late List<Widget> opened;
  late VoiceCommandProvider provider;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    online = true;
    connectivity = ConnectivityService(probe: () async => online);
    opened = [];
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      connectivityService: connectivity,
      voiceCommandLog: VoiceCommandLog(store: MemoryVoiceLogStore(), uploader: FakeVoiceLogUploader()),
    )..setNavigationCallback(opened.add);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, null);
  });

  test('"Leer medicina" avisa y abre la lectura de medicinas', () async {
    await provider.runCommand(CommandType.readMedicine);

    expect(tts.spoken.last, 'Vamos a hacer una foto a la medicina.');
    final screen = opened.single as HealthReaderScreen;
    expect(screen.subject, HealthSubject.medicine);
  });

  test('"Leer informe o receta" abre la lectura de papeles', () async {
    await provider.runCommand(CommandType.readHealthDocument);
    expect((opened.single as HealthReaderScreen).subject, HealthSubject.document);
  });

  test('sin internet también abre la cámara (la pantalla lee el texto en el teléfono)', () async {
    online = false;
    await connectivity.check();

    await provider.runCommand(CommandType.readMedicine);

    expect((opened.single as HealthReaderScreen).subject, HealthSubject.medicine);
    expect(tts.spoken.last, 'Vamos a hacer una foto a la medicina.');
  });

  test('"comandos de salud" lee las frases de la categoría', () async {
    await provider.runCommand(CommandType.listCategoryHealth);
    expect(tts.spoken.last, contains('Opción 5 del menú, Salud.'));
    expect(tts.spoken.last, contains('"qué medicina es esta"'));
  });

  test('"Mis fotos de salud" abre el lector de fotos con el título de Salud', () async {
    await provider.runCommand(CommandType.openHealthPhotos);

    final screen = opened.single as ImageReaderScreen;
    expect(screen.title, 'Mis fotos de salud');
    expect(tts.spoken.last, startsWith('Abriendo tus fotos de salud.'));
  });

  group('dicho con las palabras de cada día', () {
    test('"quiero identificar una medicina" abre la cámara de medicinas', () async {
      await provider.processTranscriptForTesting('quiero identificar una medicina');

      expect((opened.single as HealthReaderScreen).subject, HealthSubject.medicine);
      expect(tts.spoken.last, 'Vamos a hacer una foto a la medicina.', reason: 'sin aviso de explicar: no lo pidió');
    });

    test('"no leo bien la medicina, ayúdame" también', () async {
      await provider.processTranscriptForTesting('no leo bien la medicina, ayúdame');
      expect((opened.single as HealthReaderScreen).subject, HealthSubject.medicine);
    });

    test('"quiero tomarle la foto a mi medicina"', () async {
      await provider.processTranscriptForTesting('quiero tomarle la foto a mi medicina');
      expect((opened.single as HealthReaderScreen).subject, HealthSubject.medicine);
    });

    test('"quiero que me expliques un informe médico": abre la cámara de papeles y dice lo que sí puede hacer', () async {
      await provider.processTranscriptForTesting('quiero que me expliques un informe médico');

      expect((opened.single as HealthReaderScreen).subject, HealthSubject.document);
      expect(tts.spoken.last, contains('Te lo leeré tal como está escrito'));
      expect(tts.spoken.last, contains('No puedo explicar lo que significa'));
      expect(tts.spoken.last, contains('Vamos a hacer una foto al informe o la receta'), reason: 'en una sola frase: dos seguidas se cortan');
    });

    test('"explícame esta medicina" avisa igual', () async {
      await provider.processTranscriptForTesting('explícame esta medicina');

      expect((opened.single as HealthReaderScreen).subject, HealthSubject.medicine);
      expect(tts.spoken.last, contains('No puedo explicar lo que significa'));
    });

    test('sin internet también', () async {
      online = false;
      await connectivity.check();

      await provider.processTranscriptForTesting('quiero identificar una medicina');
      expect((opened.single as HealthReaderScreen).subject, HealthSubject.medicine);
    });

    test('"a qué hora tomo la medicina" NO abre la cámara', () async {
      await provider.processTranscriptForTesting('a qué hora tomo la medicina');
      expect(opened, isEmpty);
    });
  });
}
