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
  WhatsAppUnreadReading showAllReading = const WhatsAppUnreadReading(WhatsAppUnreadResult.ok);
  bool dirty = false;
  int calls = 0;
  int showAllCalls = 0;

  @override
  Future<WhatsAppUnreadReading> readUnreadChats() async {
    calls++;
    return reading;
  }

  @override
  Future<WhatsAppUnreadReading> showAllChats() async {
    showAllCalls++;
    return showAllReading;
  }

  @override
  Future<bool> filterNeedsReset() async => dirty;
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

  test('avisa antes (no tocar el teléfono) y después con todos los chats sin leer', () async {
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
        'Ya he terminado. Tienes mensajes sin leer de 3 chats. De hoy: María y Grupo Familia. De ayer: Luis.');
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

  group('el filtro "Todos" de WhatsApp (siempre tiene que quedar así)', () {
    test('si la lectura no pudo dejar "Todos", lo dice y explica cómo arreglarlo', () async {
      unread.reading = const WhatsAppUnreadReading(
        WhatsAppUnreadResult.ok,
        [UnreadChat(name: 'María', whenText: '18:10')],
        false,
      );
      await provider.runCommand(CommandType.whatsAppUnread);
      expect(tts.spoken.last, contains('Tienes mensajes sin leer de un chat. De hoy: María.'));
      expect(tts.spoken.last, contains('no he podido dejar WhatsApp mostrando todos los chats'));
      expect(tts.spoken.last, contains('abre WhatsApp todos'));
    });

    test('también lo avisa cuando la lectura falló', () async {
      unread.reading = const WhatsAppUnreadReading(WhatsAppUnreadResult.timeout, [], false);
      await provider.runCommand(CommandType.whatsAppUnread);
      expect(tts.spoken.last, contains('No he podido mirar los chats sin leer'));
      expect(tts.spoken.last, contains('abre WhatsApp todos'));
    });

    test('con el filtro restaurado no dice nada de más', () async {
      await provider.runCommand(CommandType.whatsAppUnread);
      expect(tts.spoken.last, isNot(contains('abre WhatsApp todos')));
    });

    test('"abre WhatsApp todos" abre WhatsApp con todos los chats', () async {
      await provider.runCommand(CommandType.openWhatsAppAll);
      expect(unread.showAllCalls, 1);
      expect(tts.spoken.first, 'Voy a abrir WhatsApp con todos los chats.');
      expect(tts.spoken.last, 'Listo. WhatsApp está abierto con todos los chats.');
    });

    test('si no se puede comprobar, lo dice y manda a tocar "Todos"', () async {
      unread.showAllReading = const WhatsAppUnreadReading(WhatsAppUnreadResult.ok, [], false);
      await provider.runCommand(CommandType.openWhatsAppAll);
      expect(tts.spoken.last, contains('no he podido comprobar'));
      expect(tts.spoken.last, contains('Toca arriba la palabra Todos'));
    });

    test('errores de "abre WhatsApp todos"', () async {
      final cases = {
        WhatsAppUnreadResult.serviceOff: 'permiso de accesibilidad',
        WhatsAppUnreadResult.notInstalled: 'No encuentro WhatsApp',
        WhatsAppUnreadResult.locked: 'está bloqueado',
      };
      for (final entry in cases.entries) {
        unread.showAllReading = WhatsAppUnreadReading(entry.key);
        await provider.runCommand(CommandType.openWhatsAppAll);
        expect(tts.spoken.last, contains(entry.value), reason: entry.key.name);
      }
    });

    test('"abrir WhatsApp" a secas arregla un filtro que quedó mal de otra vez', () async {
      unread.dirty = true;
      await provider.runCommand(CommandType.openWhatsApp);
      expect(unread.showAllCalls, 1, reason: 'se restaura al abrirlo');
    });

    test('"abrir WhatsApp" a secas no toca nada si todo está bien', () async {
      unread.dirty = false;
      await provider.runCommand(CommandType.openWhatsApp);
      expect(unread.showAllCalls, 0);
    });
  });
}
