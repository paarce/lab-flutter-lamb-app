import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/config/remote_support_config.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/providers/contacts_provider.dart';
import 'package:lamb/providers/device_contacts_provider.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/system_info_service.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/whatsapp_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late FakeWhatsAppService whatsapp;
  late FakeDeviceContactsService deviceService;
  late String? code;
  late int endCalls;
  late VoiceCommandProvider provider;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    whatsapp = FakeWhatsAppService();
    deviceService = FakeDeviceContactsService(contacts: [lopez]);
    code = '238967';
    endCalls = 0;
    final favorites = ContactsProvider(storageService: FakeContactStorageService());
    await favorites.init();
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      whatsAppService: whatsapp,
      contactsProvider: favorites,
      deviceContactsProvider: DeviceContactsProvider(service: deviceService),
      sessionCode: () => code,
      endShareSession: () async {
        endCalls++;
        code = null;
      },
      speechWaitMax: Duration.zero,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(flutterTtsChannel, null);
  });

  test('"manda el código a María": abre su chat con el código y la dirección ya escritos', () async {
    await provider.runCommand(CommandType.sendSessionCode, parameters: {'contact': 'maría lópez'});

    expect(whatsapp.chatsOpened, ['+34600111222']);
    final text = whatsapp.chatTexts.single!;
    expect(text, contains('238967'));
    expect(text, contains(RemoteSupportConfig.viewerUrl));
    expect(tts.spoken.last, contains('El código ya está escrito: solo toca enviar'));
  });

  test('sin sesión en marcha no abre ningún chat', () async {
    code = null;
    await provider.runCommand(CommandType.sendSessionCode, parameters: {'contact': 'maría lópez'});

    expect(whatsapp.chatsOpened, isEmpty);
    expect(tts.spoken.last, contains('Todavía no hay un código'));
  });

  test('sin nombre pregunta a quién', () async {
    await provider.runCommand(CommandType.sendSessionCode);

    expect(whatsapp.chatsOpened, isEmpty);
    expect(tts.spoken.last, contains('¿A quién se lo mando?'));
  });

  test('un contacto que no existe lo dice y no abre nada', () async {
    await provider.runCommand(CommandType.sendSessionCode, parameters: {'contact': 'pedro inexistente'});

    expect(whatsapp.chatsOpened, isEmpty);
    expect(tts.spoken.last, contains('No encontré a pedro inexistente'));
  });

  test('"abre el chat de María" (sin código) sigue abriendo el chat sin mensaje', () async {
    await provider.runCommand(CommandType.openWhatsApp, parameters: {'contact': 'maría lópez'});

    expect(whatsapp.chatsOpened, ['+34600111222']);
    expect(whatsapp.chatTexts.single, isNull);
    expect(tts.spoken.last, 'Abriendo chat de María López');
  });

  test('"repite el código" dice el código dígito a dígito, igual que el botón', () async {
    await provider.runCommand(CommandType.repeatSessionCode);

    expect(tts.spoken.last, 'Código de sesión: 2, 3, 8, 9, 6, 7');
    expect(whatsapp.chatsOpened, isEmpty);
  });

  test('"repite el código" sin sesión: dice que todavía no hay código', () async {
    code = null;
    await provider.runCommand(CommandType.repeatSessionCode);

    expect(tts.spoken.last, contains('Todavía no hay un código'));
  });

  test('"termina la sesión" la termina; sin sesión lo dice', () async {
    await provider.runCommand(CommandType.endShareSession);
    expect(endCalls, 1);
    expect(tts.spoken.last, 'Has dejado de compartir tu pantalla.');

    await provider.runCommand(CommandType.endShareSession);
    expect(endCalls, 1, reason: 'ya no hay nada que terminar');
    expect(tts.spoken.last, 'No estás compartiendo la pantalla.');
  });
}
