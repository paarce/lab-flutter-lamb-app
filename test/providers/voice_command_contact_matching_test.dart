import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/device_contact.dart';
import 'package:lamb/providers/contacts_provider.dart';
import 'package:lamb/providers/device_contacts_provider.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/system_info_service.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/whatsapp_fakes.dart';

DeviceContact person(String id, String name, String phone) => DeviceContact(
      id: id,
      name: name,
      phones: [DevicePhone(raw: phone, international: phone, isMobile: true, label: 'Móvil')],
    );

/// Frases reales de los registros de voz (27-28 dic 2026) contra una agenda parecida
/// a la del usuario.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late FakeWhatsAppService whatsapp;
  late VoiceCommandProvider provider;
  late List<Widget> navigated;

  Future<void> say(String phrase) async {
    whatsapp.chatsOpened.clear();
    navigated.clear();
    tts.spoken.clear();
    await provider.processTranscriptForTesting(phrase);
  }

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    whatsapp = FakeWhatsAppService();
    navigated = [];
    final agenda = FakeDeviceContactsService(contacts: [
      person('1', 'Gilbert', '+584140000001'),
      person('2', 'Carla', '+584140000002'),
      person('3', 'Laura 10', '+584140000003'),
      person('4', 'Julia 2', '+584140000004'),
      person('5', 'Beatriz Ferrer', '+584140000005'),
      person('6', 'Pilar Montero', '+584140000006'),
      person('7', 'Alberto Ruiz', '+584140000007'),
      person('8', 'Alberto Soto', '+584140000008'),
      person('9', 'Fernando', '+584140000009'),
      person('10', 'Norma', '+584140000010'),
      person('11', 'Jubilado Pérez', '+584140000011'),
      person('12', 'Jubilado Álvarez', '+584140000012'),
      person('13', 'Jubilado Martínez', '+584140000013'),
      person('14', 'Jubilado Lorena', '+584140000014'),
    ]);
    final favorites = ContactsProvider(storageService: FakeContactStorageService());
    await favorites.init();
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      whatsAppService: whatsapp,
      contactsProvider: favorites,
      deviceContactsProvider: DeviceContactsProvider(service: agenda),
      speechWaitMax: Duration.zero,
    );
    provider.setNavigationCallback(navigated.add);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(flutterTtsChannel, null);
  });

  group('abre el chat aunque el reconocimiento escriba el nombre distinto', () {
    const gilbert = '+584140000001';

    for (final phrase in [
      'Abrir el chat de Gilberd.',
      'Abre el chat de Gilberd en WhatsApp.',
      'Abre el chat de Gilberdd en WhatsApp.',
      '"Abre mi chat de Gilberd".',
      'Abre el WhatsApp de Gilberd.',
      'Ubícame el "chat" de Gilberd en WhatsApp.',
      'Ubícame a Gilberd',
    ]) {
      test('"$phrase" → Gilbert', () async {
        await say(phrase);
        expect(whatsapp.chatsOpened, [gilbert]);
        expect(tts.spoken.last, 'Abriendo chat de Gilbert');
        expect(navigated, isEmpty);
      });
    }

    test('"Gilberde" (una letra de más) no abre a ciegas: pregunta', () async {
      await say('Abre el chat de Gilberde en WhatsApp.');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, contains('¿Es Gilbert?'));
      expect(navigated, hasLength(1));
    });

    test('"Laur a 10" (nombre partido): las letras de "Laur" están en "Laura", sirve', () async {
      await say('Llamar a Laur a 10 con WhatsApp.');
      expect(whatsapp.chatsOpened, ['+584140000003']);
    });

    test('"Lauro 10" no está escrito igual pero se parece: pregunta antes de abrir', () async {
      await say('Llamar a Lauro 10 con WhatsApp.');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, contains('¿Es Laura 10?'));
      expect(navigated, hasLength(1));
    });

    test('Laura Diez / Laura 10', () async {
      for (final phrase in ['Llama a Laura Diez.', 'Enviar mensaje a Laura Diez en WhatsApp.', 'Llama a través de WhatsApp a Laura Diez.']) {
        await say(phrase);
        expect(whatsapp.chatsOpened, ['+584140000003'], reason: phrase);
      }
    });

    test('Julia Dos y "Llame a Julia 2"', () async {
      await say('Sí, quiero enviar un mensaje de WhatsApp a Julia Dos.');
      expect(whatsapp.chatsOpened, ['+584140000004']);
      await say('Llame a Julia 2 en WhatsApp.');
      expect(whatsapp.chatsOpened, ['+584140000004']);
    });
  });

  group('"ubícame a" es lo mismo que "mándale un mensaje a"', () {
    for (final phrase in ['Ubícame a Fernando', 'Ubica a Fernando', 'Ubicar a Fernando en WhatsApp.', 'Mándale un mensaje a Fernando']) {
      test('"$phrase"', () async {
        await say(phrase);
        expect(whatsapp.chatsOpened, ['+584140000009']);
      });
    }
  });

  group('el nombre se busca en toda la frase cuando no se pudo sacar', () {
    test('"Averéchate de Beatriz Ferrer en WhatsApp"', () async {
      await say('Averéchate de Beatriz Ferrer en WhatsApp.');
      expect(whatsapp.chatsOpened, ['+584140000005']);
      expect(tts.spoken.last, 'Abriendo chat de Beatriz Ferrer');
    });

    test('"A ver, checa de Pilar Montero, en WhatsApp"', () async {
      await say('A ver, checa de Pilar Montero, en WhatsApp.');
      expect(whatsapp.chatsOpened, ['+584140000006']);
    });

    test('un nombre mal sacado tiene una segunda oportunidad con la frase entera', () async {
      await say('Abre el chat de Beatriz Montero en WhatsApp. Ah, no, lo dije mal. En Pilar Montero en WhatsApp.');
      expect(whatsapp.chatsOpened, ['+584140000006']);
    });

    test('"Abre WhatsApp" a secas abre WhatsApp, no ningún chat', () async {
      await say('Abre WhatsApp');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(whatsapp.opened, greaterThan(0));
    });
  });

  group('varios con el mismo nombre, o apellido que no está', () {
    test('"Alberto": deja elegir entre los dos', () async {
      await say('Abre el chat de Alberto en WhatsApp.');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, 'Encontré 2 contactos. Elige uno.');
      expect(navigated, hasLength(1));
    });

    test('"Beatriz Ahumada" no está: se ofrece la Beatriz que sí hay', () async {
      await say('Abre el chat de Beatriz Ahumada en WhatsApp.');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, contains('No encontré a beatriz ahumada'));
      expect(tts.spoken.last, contains('Beatriz Ferrer'));
      expect(navigated, hasLength(1));
    });

    test('Carlos no está y hay una Carla: no abre a Carla por parecida', () async {
      await say('Abre el chat de Carlos.');
      expect(whatsapp.chatsOpened, isEmpty);
    });

    test('un nombre que no existe lo dice', () async {
      await say('Abre el chat de Zacarías.');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, contains('No encontré a zacarías'));
    });
  });

  group('"Jubi" por "Jubilado" (el usuario abrevia así a varios contactos)', () {
    test('Jubi / Hubi / Yubi + apellido: abre directamente al jubilado exacto', () async {
      const cases = {
        'Abre el chat de Jubi Álvarez': '+584140000012',
        'Abre el chat de Hubi Martínez': '+584140000013',
        'Abre el chat de Yubi Lorena.': '+584140000014',
        'Ubícame a Jubi Pérez': '+584140000011',
        'Abre mi chat con Jubi Perez en WhatsApp': '+584140000011',
      };
      for (final entry in cases.entries) {
        await say(entry.key);
        expect(whatsapp.chatsOpened, [entry.value], reason: entry.key);
      }
    });

    test('Jovi / Hobby + apellido: se parece pero no es seguro, pregunta', () async {
      await say('Abre el chat de Hobby Lorena en WhatsApp.');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, contains('¿Es Jubilado Lorena?'));
      expect(navigated, hasLength(1));

      await say('Muéstrame el chat de Jovi Álvarez');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, contains('¿Es Jubilado Álvarez?'));
    });

    test('solo "Jubi" (o "Hobby"): deja elegir entre todos los jubilados', () async {
      await say('Abre el chat de Jubi');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, 'Encontré 4 contactos. Elige uno.');

      await say('Abre el chat de Hobby');
      expect(tts.spoken.last, 'Encontré 4 contactos. Elige uno.');
    });
  });

  group('una frase que no es una orden pero nombra a un contacto', () {
    test('"A ver, me llamo de Julia Dos" abre el chat de Julia 2', () async {
      await say('A ver, me llamo de Julia Dos.');
      expect(whatsapp.chatsOpened, ['+584140000004']);
      expect(tts.spoken.last, 'Abriendo chat de Julia 2');
    });

    test('un solo nombre de pila no basta si no habla de chat ni de llamar', () async {
      await say('Fernando es muy simpático.');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, 'No entendí el comando. Intenta de nuevo.');
    });

    test('sin ningún nombre, sigue siendo "no entendí"', () async {
      await say('Bucarest del oeste');
      expect(whatsapp.chatsOpened, isEmpty);
      expect(tts.spoken.last, 'No entendí el comando. Intenta de nuevo.');
    });
  });
}
