import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/voice_log_entry.dart';
import 'package:lamb/providers/device_contacts_provider.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/on_device_speech_service.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/voice_command_log.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/voice_log_fakes.dart';
import '../helpers/whatsapp_fakes.dart';

class _FakeOnDevice implements OnDeviceSpeechService {
  StreamController<String>? _controller;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Stream<String> startListening() {
    _controller = StreamController<String>();
    return _controller!.stream;
  }

  void say(String text) => _controller?.add(text);

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> dispose() async => _controller?.close();
}

Future<void> settle([int ms = 40]) => Future.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const permissionsChannel = MethodChannel('flutter.baseflow.com/permissions/methods');
  const flutterTtsChannel = MethodChannel('flutter_tts');
  const systemInfoChannel = MethodChannel('com.accessibilityapp/system_info');

  late FakeTTSService tts;
  late FakeSpeechService stt;
  late _FakeOnDevice onDevice;
  late ConnectivityService connectivity;
  late MemoryVoiceLogStore store;
  late VoiceCommandLog log;
  late VoiceCommandProvider provider;

  setUp(() async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissionsChannel, (call) async {
      if (call.method == 'requestPermissions') return {7: 1};
      return null;
    });
    messenger.setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    messenger.setMockMethodCallHandler(systemInfoChannel, (call) async {
      if (call.method == 'getTime') return '10:30';
      return null;
    });

    tts = FakeTTSService();
    stt = FakeSpeechService();
    onDevice = _FakeOnDevice();
    connectivity = ConnectivityService(probe: () async => true);
    store = MemoryVoiceLogStore();
    log = VoiceCommandLog(store: store, uploader: FakeVoiceLogUploader());
    await log.init();
    provider = VoiceCommandProvider(
      sttService: stt,
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      whatsAppService: FakeWhatsAppService(),
      deviceContactsProvider:
          DeviceContactsProvider(service: FakeDeviceContactsService(contacts: [lopez])),
      connectivityService: connectivity,
      onDeviceSpeechService: onDevice,
      voiceCommandLog: log,
      finalWaitCloud: const Duration(milliseconds: 20),
      finalWaitLocal: const Duration(milliseconds: 20),
    );
  });

  tearDown(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissionsChannel, null);
    messenger.setMockMethodCallHandler(flutterTtsChannel, null);
    messenger.setMockMethodCallHandler(systemInfoChannel, null);
  });

  /// Mantiene el botón, dice [phrase] y lo suelta (con internet)
  Future<void> speakOnline(String phrase) async {
    provider.startListening();
    await settle();
    stt.connect();
    stt.say(phrase);
    await settle();
    await provider.stopListening();
    await settle();
  }

  test('a command that works is logged as success', () async {
    await speakOnline('qué hora es');

    final e = store.saved.single;
    expect(e.transcript, 'qué hora es');
    expect(e.online, isTrue);
    expect(e.engine, 'elevenlabs');
    expect(e.parsedBy, 'local');
    expect(e.command, 'getTime');
    expect(e.outcome, VoiceOutcome.success);
    expect(e.reason, isNull);
    expect(e.durationMs, isNotNull);
  });

  test('a phrase nobody understands is logged as not understood, with the exact words', () async {
    await speakOnline('florecitas moradas del jardín');

    final e = store.saved.single;
    expect(e.transcript, 'florecitas moradas del jardín');
    expect(e.command, 'unknown');
    expect(e.outcome, VoiceOutcome.notUnderstood);
    expect(e.reason, 'unknown');
  });

  test('a contact that is not in the agenda is logged as failed with the reason', () async {
    await speakOnline('abrir chat Ángela Cordero');

    final e = store.saved.single;
    expect(e.transcript, 'abrir chat Ángela Cordero');
    expect(e.command, 'openWhatsApp');
    expect(e.outcome, VoiceOutcome.failed);
    expect(e.reason, 'contact_not_found');
  });

  test('a contact that is found is logged as success', () async {
    await speakOnline('abrir chat María López');

    final e = store.saved.single;
    expect(e.command, 'openWhatsApp');
    expect(e.outcome, VoiceOutcome.success);
  });

  test('releasing the button without saying anything is logged', () async {
    provider.startListening();
    await settle();
    stt.connect();
    await settle();
    await provider.stopListening();
    await settle();

    final e = store.saved.single;
    expect(e.transcript, '');
    expect(e.outcome, VoiceOutcome.notUnderstood);
    expect(e.reason, 'no_transcript');
  });

  test('not being able to connect is logged as offline', () async {
    provider.startListening();
    await settle();
    stt.failToConnect();
    await settle();

    final e = store.saved.single;
    expect(e.online, isFalse);
    expect(e.engine, 'elevenlabs');
    expect(e.outcome, VoiceOutcome.failed);
    expect(e.reason, 'stt_unavailable');
  });

  test('offline: the first press (notice only) and the on-device command are both logged', () async {
    connectivity.reportOffline();

    provider.startListening(); // solo aviso
    await settle();
    provider.startListening(); // escucha con el motor del teléfono
    await settle();
    onDevice.say('dime la hora');
    await settle();
    await provider.stopListening();
    await settle();

    expect(store.saved, hasLength(2));
    expect(store.saved.first.reason, 'offline_notice');
    expect(store.saved.first.online, isFalse);

    final e = store.saved.last;
    expect(e.transcript, 'dime la hora');
    expect(e.online, isFalse);
    expect(e.engine, 'on_device');
    expect(e.command, 'getTime');
    expect(e.outcome, VoiceOutcome.success);
  });

  test('a provider without a log works as before', () async {
    final plain = VoiceCommandProvider(
      sttService: stt,
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      finalWaitCloud: const Duration(milliseconds: 20),
    );
    plain.startListening();
    await settle();
    stt.connect();
    stt.say('qué hora es');
    await settle();
    await plain.stopListening();
    await settle();

    expect(store.saved, isEmpty);
    expect(plain.state, VoiceCommandState.idle);
  });
}
