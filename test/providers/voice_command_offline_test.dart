import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/elevenlabs_service.dart';
import 'package:lamb/services/on_device_speech_service.dart';
import 'package:lamb/services/system_info_service.dart';

import '../helpers/image_reader_fakes.dart';

/// Motor de voz del teléfono falso
class FakeOnDeviceSpeech implements OnDeviceSpeechService {
  FakeOnDeviceSpeech({this.available = true});

  bool available;
  int starts = 0;
  StreamController<String>? _controller;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Stream<String> startListening() {
    starts++;
    _controller = StreamController<String>();
    return _controller!.stream;
  }

  void say(String text) => _controller?.add(text);

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> dispose() async => _controller?.close();
}

/// Deja correr los eventos pendientes (permiso, streams, voz)
Future<void> settle([int ms = 40]) => Future.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const permissionsChannel = MethodChannel('flutter.baseflow.com/permissions/methods');
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late FakeSpeechService stt;
  late FakeOnDeviceSpeech onDevice;
  late ConnectivityService connectivity;
  late VoiceCommandProvider provider;

  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    // Micrófono concedido (permiso 7 → estado 1 = granted)
    messenger.setMockMethodCallHandler(permissionsChannel, (call) async {
      if (call.method == 'requestPermissions') return {7: 1};
      return null;
    });
    messenger.setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);

    tts = FakeTTSService();
    stt = FakeSpeechService();
    onDevice = FakeOnDeviceSpeech();
    connectivity = ConnectivityService(probe: () async => true);
    provider = VoiceCommandProvider(
      sttService: stt,
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      connectivityService: connectivity,
      onDeviceSpeechService: onDevice,
      connectingNoticeDelay: const Duration(milliseconds: 100),
      finalWaitCloud: const Duration(milliseconds: 20),
      finalWaitLocal: const Duration(milliseconds: 20),
    );
  });

  tearDown(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissionsChannel, null);
    messenger.setMockMethodCallHandler(flutterTtsChannel, null);
  });

  group('Con internet', () {
    test('si conectar tarda, la voz avisa y al conectar se calla y escucha', () async {
      provider.startListening();
      await settle();
      expect(provider.state, VoiceCommandState.connecting);
      expect(tts.spoken, isEmpty);

      await settle(150);
      expect(tts.spoken, ['Un momento, estoy conectando.']);

      final stopsBefore = tts.stops;
      stt.connect();
      expect(provider.state, VoiceCommandState.listening);
      expect(tts.stops, greaterThan(stopsBefore), reason: 'el micrófono no debe captar la voz');
    });

    test('si conecta rápido no dice nada', () async {
      provider.startListening();
      await settle();
      stt.connect();
      await settle(200);
      expect(tts.spoken, isEmpty);
      expect(provider.state, VoiceCommandState.listening);
    });

    test('soltar el botón mientras conecta cancela sin decir nada', () async {
      provider.startListening();
      await settle();
      provider.stopListening();
      await settle(200);
      expect(provider.state, VoiceCommandState.idle);
      expect(tts.spoken, isEmpty);
    });

    test('si no hay conexión: botón naranja y aviso con la alternativa', () async {
      provider.startListening();
      await settle();
      stt.failToConnect();
      await settle();

      expect(connectivity.isOnline, isFalse);
      expect(provider.isOffline, isTrue);
      expect(provider.state, VoiceCommandState.idle);
      expect(tts.spoken.single, contains('No hay internet'));
      expect(tts.spoken.single, contains('botones con números'));
    });

    test('sin conexión y sin motor del teléfono: solo remite a los botones', () async {
      onDevice.available = false;
      provider.startListening();
      await settle();
      stt.failToConnect();
      await settle();

      expect(tts.spoken.single, contains('no puedo escucharte'));
    });
  });

  group('Sin internet conocido', () {
    setUp(() => connectivity.reportOffline());

    test('la primera vez solo avisa; no abre el micrófono', () async {
      provider.startListening();
      await settle();

      expect(stt.starts, 0);
      expect(onDevice.starts, 0);
      expect(tts.spoken.single, contains('No hay internet'));
      expect(provider.state, VoiceCommandState.idle);
    });

    test('la segunda vez escucha con el motor del teléfono y ejecuta el comando', () async {
      provider.startListening(); // aviso
      await settle();
      tts.spoken.clear();

      provider.startListening();
      await settle();
      expect(provider.state, VoiceCommandState.listening);
      expect(onDevice.starts, 1);
      expect(stt.starts, 0, reason: 'ElevenLabs no se usa sin internet');

      onDevice.say('qué hora es');
      await settle();
      expect(provider.currentTranscript, 'qué hora es');

      provider.stopListening();
      await settle(200);
      expect(provider.state, VoiceCommandState.idle);
      expect(tts.spoken, isNotEmpty, reason: 'el comando local se ejecutó y respondió');
    });

    test('sin motor del teléfono: cada intento recuerda los botones', () async {
      onDevice.available = false;
      provider.startListening();
      await settle();
      provider.startListening();
      await settle();

      expect(tts.spoken.length, 2);
      expect(tts.spoken.last, 'Sin internet. Usa los botones con números.');
      expect(onDevice.starts, 0);
    });

    test('al volver internet deja de estar naranja y se reinicia el aviso', () async {
      provider.startListening();
      await settle();
      expect(provider.isOffline, isTrue);

      await connectivity.check(); // la comprobación (probe=true) ve internet
      expect(provider.isOffline, isFalse);

      connectivity.reportOffline();
      tts.spoken.clear();
      provider.startListening();
      await settle();
      expect(tts.spoken.single, contains('No hay internet'), reason: 'vuelve a avisar');
    });
  });

  group('ConnectivityService', () {
    test('check refleja el resultado de la comprobación', () async {
      var online = false;
      final service = ConnectivityService(probe: () async => online);
      expect(service.isOnline, isTrue, reason: 'se asume conexión hasta comprobar');

      expect(await service.check(), isFalse);
      online = true;
      expect(await service.check(), isTrue);
    });

    test('avisa a los oyentes solo cuando cambia', () async {
      final service = ConnectivityService(probe: () async => true);
      var calls = 0;
      service.addListener(() => calls++);

      service.reportOffline();
      service.reportOffline();
      expect(calls, 1);
      await service.check();
      expect(calls, 2);
    });
  });
}
