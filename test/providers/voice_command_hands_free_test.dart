import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/system_info_service.dart';

import '../helpers/image_reader_fakes.dart';

Future<void> settle([int ms = 40]) => Future.delayed(Duration(milliseconds: ms));

/// El asistente digital abre lamb y escucha SIN que haya que mantener nada pulsado: la frase
/// se da por terminada cuando quien habla calla.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const permissionsChannel = MethodChannel('flutter.baseflow.com/permissions/methods');
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late FakeSpeechService stt;
  late VoiceCommandProvider provider;

  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissionsChannel, (call) async {
      if (call.method == 'requestPermissions') return {7: 1};
      return null;
    });
    messenger.setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    stt = FakeSpeechService();
    provider = VoiceCommandProvider(
      sttService: stt,
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      connectivityService: ConnectivityService(probe: () async => true),
      handsFreeSilence: const Duration(milliseconds: 120),
      listenTimeout: const Duration(milliseconds: 600),
      finalWaitCloud: const Duration(milliseconds: 20),
      finalWaitLocal: const Duration(milliseconds: 20),
    );
  });

  tearDown(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissionsChannel, null);
    messenger.setMockMethodCallHandler(flutterTtsChannel, null);
  });

  test('empieza a escuchar sin que nadie mantenga el botón', () async {
    await provider.startListeningHandsFree();
    stt.connect();
    await settle();

    expect(provider.state, VoiceCommandState.listening);
    expect(stt.starts, 1);
  });

  test('al callar, la frase se da por terminada y se ejecuta sola', () async {
    await provider.startListeningHandsFree();
    stt.connect();
    await settle();

    stt.say('qué');
    await settle(60);
    stt.say('qué hora es');
    await settle(60);
    expect(stt.stops, 0, reason: 'sigue hablando: cada palabra reinicia la espera');

    await settle(250); // calla: pasa la espera de silencio
    await settle(150); // se procesa
    expect(stt.stops, 1);
    expect(provider.state, VoiceCommandState.idle);
    expect(tts.spoken, isNotEmpty, reason: 'contestó la hora');
  });

  test('con el botón de siempre (mantener pulsado) NO se corta solo por callar', () async {
    await provider.startListening();
    stt.connect();
    await settle();

    stt.say('qué hora es');
    await settle(400);

    expect(stt.stops, 0, reason: 'ahí manda quien suelta el botón');
    expect(provider.state, VoiceCommandState.listening);
  });

  test('si no dice nada, lo avisa con amabilidad y se queda lista para otra vez', () async {
    await provider.startListeningHandsFree();
    stt.connect();
    await settle();
    expect(provider.state, VoiceCommandState.listening);

    await settle(900); // pasa el tiempo de espera sin una sola palabra

    expect(provider.state, VoiceCommandState.idle);
    expect(tts.spoken.last, 'No te he oído. Inténtalo de nuevo.');
    expect(tts.spoken, isNot(contains('Tiempo agotado')));
  });

  test('con el botón de siempre, sin decir nada, sigue diciendo "Tiempo agotado"', () async {
    await provider.startListening();
    stt.connect();
    await settle();

    await settle(900);

    expect(tts.spoken.last, 'Tiempo agotado');
  });

  test('si ya está ocupado no empieza otra escucha', () async {
    await provider.startListeningHandsFree();
    stt.connect();
    await settle();

    await provider.startListeningHandsFree();
    expect(stt.starts, 1);
  });

  test('después de un comando, el botón de siempre vuelve a ser manual', () async {
    await provider.startListeningHandsFree();
    stt.connect();
    await settle();
    stt.say('qué hora es');
    await settle(500);
    expect(provider.state, VoiceCommandState.idle);

    await provider.startListening(); // mantener pulsado
    stt.connect();
    await settle();
    stt.say('qué día es hoy');
    await settle(400);
    expect(provider.state, VoiceCommandState.listening, reason: 'no hereda el modo sin pulsar');
  });
}
