import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/whatsapp_unread.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/voice_command_log.dart';
import 'package:lamb/services/whatsapp_unread_service.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/voice_log_fakes.dart';

class FakeUnreadService implements WhatsAppUnreadService {
  FakeUnreadService(this.reading);

  WhatsAppUnreadReading reading;
  int calls = 0;

  @override
  Future<WhatsAppUnreadReading> readUnreadChats() async {
    calls++;
    return reading;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late FakeUnreadService unread;
  late MemoryVoiceLogStore store;
  late VoiceCommandProvider provider;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    unread = FakeUnreadService(const WhatsAppUnreadReading(WhatsAppUnreadResult.ok));
    store = MemoryVoiceLogStore();
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      whatsAppUnreadService: unread,
      voiceCommandLog: VoiceCommandLog(store: store, uploader: FakeVoiceLogUploader()),
      now: () => DateTime(2026, 12, 13, 18, 40),
      // El TTS falso se queda "hablando": no hay nada que esperar
      speechWaitMax: Duration.zero,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(flutterTtsChannel, null);
  });

  test('avisa antes (no tocar el teléfono) y después con los chats de hoy', () async {
    unread.reading = const WhatsAppUnreadReading(WhatsAppUnreadResult.ok, [
      UnreadChat(name: 'María', whenText: '18:10', count: 2),
      UnreadChat(name: 'Grupo Familia', whenText: '16:00', count: 5),
      UnreadChat(name: 'Luis', whenText: 'Ayer', count: 1),
    ]);

    await provider.runCommand(CommandType.whatsAppUnread);

    expect(tts.spoken, hasLength(2));
    expect(tts.spoken.first, contains('Voy a abrir WhatsApp'));
    expect(tts.spoken.first, contains('No toques el teléfono'));
    expect(tts.spoken.last,
        'Ya he terminado. Hoy tienes mensajes sin leer de 2 chats: María, 2 mensajes. Y Grupo Familia, 5 mensajes.');
    expect(provider.lastResponse, tts.spoken.last);
    expect(provider.state, VoiceCommandState.idle);
  });

  test('cada fallo tiene su mensaje, y se anota en el registro', () async {
    final cases = {
      WhatsAppUnreadResult.serviceOff: 'permiso de accesibilidad',
      WhatsAppUnreadResult.notInstalled: 'No encuentro WhatsApp',
      WhatsAppUnreadResult.notRegistered: 'todavía no está configurado',
      WhatsAppUnreadResult.locked: 'está bloqueado',
      WhatsAppUnreadResult.filterNotFound: 'No he podido mirar',
      WhatsAppUnreadResult.timeout: 'No he podido mirar',
    };
    for (final entry in cases.entries) {
      tts.spoken.clear();
      unread.reading = WhatsAppUnreadReading(entry.key);
      await provider.runCommand(CommandType.whatsAppUnread);
      expect(tts.spoken.last, contains(entry.value), reason: entry.key.name);
      expect(tts.spoken.last, isNot(startsWith('Ya he terminado')));
    }
  });

  test('sin chats sin leer lo dice', () async {
    await provider.runCommand(CommandType.whatsAppUnread);
    expect(tts.spoken.last, 'Ya he terminado. No tienes mensajes sin leer en WhatsApp.');
  });

  test('por voz: "dime los chats sin leer" lo lanza', () async {
    await provider.runCommand(CommandType.whatsAppUnread);
    expect(unread.calls, 1);
  });
}
