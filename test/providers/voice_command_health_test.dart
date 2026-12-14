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
}
