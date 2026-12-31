import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/device_contact.dart';
import 'package:lamb/providers/contacts_provider.dart';
import 'package:lamb/providers/device_contacts_provider.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/usage_analytics.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/whatsapp_fakes.dart';

class _Events extends NoopAnalyticsBackend {
  final log = <(String, Map<String, Object>)>[];
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async => log.add((name, parameters));
  List<Map<String, Object>> used() => [for (final e in log) if (e.$1 == 'feature_used') e.$2];
}

/// Qué funciones se usan y cómo (botón o voz): lo que responde "¿se usan los ajustes del
/// teléfono? ¿se leen medicinas?" en las estadísticas.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late _Events events;
  late UsageAnalytics previous;
  late FakeTTSService tts;
  late VoiceCommandProvider provider;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    previous = UsageAnalytics.instance;
    events = _Events();
    UsageAnalytics.instance = UsageAnalytics.forTesting(events);
    await UsageAnalytics.instance.setEnabled(true, installId: 'id');
    tts = FakeTTSService();
    final favorites = ContactsProvider(storageService: FakeContactStorageService());
    await favorites.init();
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      whatsAppService: FakeWhatsAppService(),
      contactsProvider: favorites,
      deviceContactsProvider: DeviceContactsProvider(
        service: FakeDeviceContactsService(contacts: const [
          DeviceContact(
            id: '1',
            name: 'María López',
            phones: [DevicePhone(raw: '600', international: '+34600111222', isMobile: true, label: 'Móvil')],
          ),
        ]),
      ),
      sessionCode: () => '234567',
      speechWaitMax: Duration.zero,
    );
  });

  tearDown(() {
    UsageAnalytics.instance = previous;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(flutterTtsChannel, null);
  });

  test('un botón del menú: área, función y "button"', () async {
    await provider.runCommand(CommandType.adjustVolumeUp);

    expect(events.used(), [
      {'area': 'telefono', 'feature': 'volumen_subir', 'source': 'button'}
    ]);
  });

  test('la misma función por voz: "voice"', () async {
    await provider.processTranscriptForTesting('sube el volumen');

    expect(events.used().single, {'area': 'telefono', 'feature': 'volumen_subir', 'source': 'voice'});
  });

  test('Salud por botón y por voz', () async {
    await provider.runCommand(CommandType.readMedicine);
    await provider.processTranscriptForTesting('qué medicina es esta');
    await provider.runCommand(CommandType.readHealthDocument);

    expect(events.used().map((e) => '${e['feature']}:${e['source']}'),
        ['salud_medicina:button', 'salud_medicina:voice', 'salud_informe:button']);
  });

  test('un comando que lanza otro cuenta una sola vez (mandar el código abre un chat)', () async {
    await provider.processTranscriptForTesting('manda el código a María López');

    expect(events.used().map((e) => e['feature']), ['whatsapp_mandar_codigo']);
  });

  test('lo que no es una función no cuenta: cancelar, no entendido', () async {
    await provider.processTranscriptForTesting('cancela');
    await provider.processTranscriptForTesting('bla bla bla');

    expect(events.used(), isEmpty);
  });

  test('un chat por voz cuenta como WhatsApp', () async {
    await provider.processTranscriptForTesting('abre el chat de María López');

    expect(events.used().single['feature'], 'whatsapp_abrir_o_chat');
  });

  test('con las estadísticas apagadas no se anota nada', () async {
    await UsageAnalytics.instance.setEnabled(false);
    await provider.runCommand(CommandType.adjustVolumeUp);

    expect(events.log, isEmpty);
  });
}
