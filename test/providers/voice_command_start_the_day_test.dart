import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/voice_log_entry.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/voice_command_log.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/voice_log_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const systemInfoChannel = MethodChannel('com.accessibilityapp/system_info');
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late MemoryVoiceLogStore store;
  late bool failTime;
  late bool failDate;

  VoiceCommandProvider build(DateTime now) => VoiceCommandProvider(
        sttService: FakeSpeechService(),
        ttsService: tts,
        themeProvider: ThemeProvider(),
        systemInfoService: SystemInfoService(),
        voiceCommandLog: VoiceCommandLog(store: store, uploader: FakeVoiceLogUploader()),
        now: () => now,
      );

  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    failTime = false;
    failDate = false;
    messenger.setMockMethodCallHandler(systemInfoChannel, (call) async {
      switch (call.method) {
        case 'getTime':
          if (failTime) throw PlatformException(code: 'ERR');
          return '8:30 de la mañana';
        case 'getDate':
          if (failDate) throw PlatformException(code: 'ERR');
          return 'sábado 13 de diciembre';
      }
      return null;
    });
    tts = FakeTTSService();
    store = MemoryVoiceLogStore();
  });

  tearDown(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(flutterTtsChannel, null);
    messenger.setMockMethodCallHandler(systemInfoChannel, null);
  });

  test('saluda, dice la hora y la fecha y deja la pregunta abierta', () async {
    final provider = build(DateTime(2026, 12, 13, 8, 30));
    await provider.runCommand(CommandType.startTheDay);

    // UNA sola frase: el TTS real no espera a que acabe la anterior y la
    // siguiente la cortaba (solo se oía la pregunta, no la hora ni la fecha)
    expect(tts.spoken, [
      'Buenos días. Son las 8:30 de la mañana. Hoy es sábado 13 de diciembre. '
          '¿Qué quieres hacer? Mantén pulsado el botón para decírmelo.',
    ]);
    expect(provider.lastResponse, contains('Son las 8:30 de la mañana'));
    expect(provider.lastResponse, contains('Hoy es sábado 13 de diciembre'));
    expect(provider.state, VoiceCommandState.idle,
        reason: 'no escucha sola: se vuelve a pulsar el botón');
  });

  test('el saludo depende de la hora: no solo sirve por la mañana', () async {
    for (final (hour, greeting) in [
      (7, 'Buenos días'),
      (11, 'Buenos días'),
      (12, 'Buenas tardes'),
      (19, 'Buenas tardes'),
      (20, 'Buenas noches'),
      (2, 'Buenos días'),
    ]) {
      tts.spoken.clear();
      await build(DateTime(2026, 12, 13, hour)).runCommand(CommandType.startTheDay);
      expect(tts.spoken.first, startsWith('$greeting.'), reason: 'a las $hour');
    }
  });

  test('si falla la hora lo dice y sigue con la fecha', () async {
    failTime = true;
    final provider = build(DateTime(2026, 12, 13, 9));
    await provider.runCommand(CommandType.startTheDay);

    expect(tts.spoken.single,
        startsWith('Buenos días. No pude obtener la hora. Hoy es sábado 13 de diciembre.'));
    expect(tts.spoken.single, contains('¿Qué quieres hacer?'));
  });

  test('si fallan los dos, no se queda a medias en silencio', () async {
    failTime = true;
    failDate = true;
    await build(DateTime(2026, 12, 13, 9)).runCommand(CommandType.startTheDay);

    expect(tts.spoken, hasLength(1));
    expect(tts.spoken.single, contains('No pude obtener la hora'));
    expect(tts.spoken.single, contains('No pude obtener la fecha'));
  });

  test('"hola" enseña la frase "ponme al día"', () async {
    final provider = build(DateTime(2026, 12, 13, 9));
    await provider.runCommand(CommandType.conversationRejected);

    expect(tts.spoken.last, contains('ponme al día'));
  });
}
