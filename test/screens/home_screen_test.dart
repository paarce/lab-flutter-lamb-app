import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/config/menu_layout.dart';
import 'package:flutter/widgets.dart' show Widget;
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_category.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/contact.dart';
import 'package:lamb/models/device_contact.dart';
import 'package:lamb/providers/contacts_provider.dart';
import 'package:lamb/models/phone_check.dart';
import 'package:lamb/providers/device_contacts_provider.dart';
import 'package:lamb/providers/phone_status_provider.dart';
import 'package:lamb/screens/phone_status_screen.dart';
import 'package:lamb/screens/contact_search_screen.dart';
import 'package:lamb/services/device_contacts_service.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/screens/home_screen.dart';
import 'package:lamb/screens/whatsapp_screen.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/tts/tts_config.dart';
import 'package:lamb/services/tts/tts_service.dart';
import 'package:lamb/services/whatsapp_service.dart';
import 'package:provider/provider.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/phone_status_fakes.dart';
import '../helpers/whatsapp_fakes.dart';

void main() {
  const systemInfoChannel = MethodChannel('com.accessibilityapp/system_info');
  // ErrorHandlerService usa el TTS real (TTSFactory): sin plugin en tests
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late ThemeProvider theme;
  late FakeWhatsAppService whatsapp;
  late VoiceCommandProvider provider;
  late ContactsProvider contacts;
  late FakeDeviceContactsService deviceService;
  late DeviceContactsProvider deviceContacts;
  late List<Widget> navigated;
  late FakePhoneStatusService phoneService;
  late MemoryPhoneStatusStorage phoneStorage;
  late PhoneStatusProvider phoneStatus;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    theme = ThemeProvider();
    whatsapp = FakeWhatsAppService();
    contacts = ContactsProvider(
      storageService: FakeContactStorageService([
        Contact(id: '1', name: 'María', phoneNumber: '+34600111222'),
      ]),
    );
    deviceService = FakeDeviceContactsService(
      contacts: [lopez, perez, gomez, ruiz],
    );
    deviceContacts = DeviceContactsProvider(service: deviceService);
    await deviceContacts.refresh();
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: theme,
      systemInfoService: SystemInfoService(),
      whatsAppService: whatsapp,
      contactsProvider: contacts,
      deviceContactsProvider: deviceContacts,
    );
    navigated = [];
    // Por defecto: todo concedido y los permisos ya pedidos (otra vez que se abre la app)
    phoneService = FakePhoneStatusService();
    phoneStorage = MemoryPhoneStatusStorage(done: true);
    phoneStatus = PhoneStatusProvider(service: phoneService, storage: phoneStorage);
    provider.setNavigationCallback(navigated.add);
    // La app lo hace al arrancar (main.dart)
    await contacts.init();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(systemInfoChannel, (call) async {
      switch (call.method) {
        case 'getTime':
          return '10:30';
        case 'getDate':
          return 'martes 9 de diciembre';
        case 'getBatteryLevel':
          return 80;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(systemInfoChannel, null)
      ..setMockMethodCallHandler(flutterTtsChannel, null);
  });

  Future<void> pumpHome(WidgetTester tester) async {
    // Tamaño de un móvil real (Samsung A17: 1080x2340)
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<TTSService>.value(value: tts),
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
          ChangeNotifierProvider<VoiceCommandProvider>.value(value: provider),
          ChangeNotifierProvider<ContactsProvider>.value(value: contacts),
          ChangeNotifierProvider<DeviceContactsProvider>.value(value: deviceContacts),
          Provider<WhatsAppService>.value(value: whatsapp),
          ChangeNotifierProvider<PhoneStatusProvider>.value(value: phoneStatus),
        ],
        child: Consumer<ThemeProvider>(
          builder: (_, themeProvider, __) => MaterialApp(
            theme: themeProvider.currentTheme,
            home: const HomeScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Una sola línea: la altura no llega a dos veces el tamaño de letra
  bool isSingleLine(RenderParagraph paragraph) {
    final fontSize = paragraph.text.style!.fontSize!;
    return paragraph.size.height < fontSize * 1.8;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    // La lista es perezosa: con más opciones, las de arriba pueden no estar construidas
    if (find.text(text).evaluate().isEmpty) {
      for (final delta in [200.0, -200.0]) {
        try {
          await tester.scrollUntilVisible(
            find.text(text),
            delta,
            scrollable: find.byType(Scrollable).first,
          );
          break;
        } on StateError {
          // no está en esa dirección: probar la otra
        }
      }
    }
    // En el centro de la pantalla: abajo hay un botón de voz fijo que tapa lo que
    // queda en el borde (con listas más largas el toque caía encima de él)
    await Scrollable.ensureVisible(find.text(text).evaluate().first, alignment: 0.4);
    await tester.pump();
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> openCategory(WidgetTester tester, String label) async {
    await tapText(tester, label);
    await tester.pumpAndSettle();
  }

  group('home', () {
    testWidgets('shows the 4 numbered options and the voice button',
        (tester) async {
      await pumpHome(tester);

      expect(find.text('¿Qué necesitas?'), findsOneWidget);
      for (final (number, label) in [
        (1, 'Asistencia'),
        (2, 'Información'),
        (3, 'WhatsApp'),
        (4, 'Configuración'),
      ]) {
        expect(find.bySemanticsLabel('Opción $number, $label'), findsOneWidget);
        expect(find.text('$number'), findsOneWidget);
      }
      expect(find.text('Mantén presionado para hablar'), findsOneWidget);
    });

    testWidgets('no app bar and no "Volver" on the first screen',
        (tester) async {
      await pumpHome(tester);

      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Volver'), findsNothing);
    });

    testWidgets('the 4 options fit above the voice button without scrolling',
        (tester) async {
      await pumpHome(tester);

      final voiceButtonTop =
          tester.getRect(find.text('Mantén presionado para hablar')).top;
      final lastOption =
          tester.getRect(find.bySemanticsLabel('Opción 4, Configuración'));
      expect(lastOption.bottom, lessThan(voiceButtonTop),
          reason: 'option 4 was hidden behind the footer');
    });

    testWidgets('options are separated by MenuLayout.optionGap', (tester) async {
      await pumpHome(tester);

      final first =
          tester.getRect(find.bySemanticsLabel('Opción 1, Asistencia'));
      final second =
          tester.getRect(find.bySemanticsLabel('Opción 2, Información'));
      final third = tester.getRect(find.bySemanticsLabel('Opción 3, WhatsApp'));

      expect(second.top - first.bottom, closeTo(MenuLayout.optionGap, 0.5));
      expect(third.top - second.bottom, closeTo(MenuLayout.optionGap, 0.5));
      expect(MenuLayout.optionGap, greaterThan(16),
          reason: 'was 16: the product owner asked for more separation');
    });

    testWidgets('no word is split across lines ("Configuració / n")',
        (tester) async {
      await pumpHome(tester);

      // Cada palabra del menú cabe entera en la anchura de su línea
      final labels = [
        for (final element in find.byType(RichText).evaluate())
          element.renderObject! as RenderParagraph,
      ].where((p) => p.text.toPlainText() == 'Configuración');
      expect(labels, isNotEmpty);
      for (final paragraph in labels) {
        expect(isSingleLine(paragraph), isTrue, reason: 'home button');
      }

      await openCategory(tester, 'Configuración');
      final title = find
          .byType(RichText)
          .evaluate()
          .map((e) => e.renderObject! as RenderParagraph)
          .where((p) => p.text.toPlainText() == 'Configuración');
      expect(title, isNotEmpty);
      for (final paragraph in title) {
        expect(isSingleLine(paragraph), isTrue, reason: 'submenu title');
      }
    });

    testWidgets('option buttons are large (>= 96dp) touch targets',
        (tester) async {
      await pumpHome(tester);

      for (final label in ['Asistencia', 'Configuración']) {
        final button = find.bySemanticsLabel(RegExp('Opción \\d, $label'));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(96),
            reason: label);
      }
    });

    testWidgets('TalkBack hint says what each option contains',
        (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHome(tester);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Opción 1, Asistencia')),
        matchesSemantics(
          label: 'Opción 1, Asistencia',
          hint: 'Toca dos veces para ver: '
              'ponme al día, compartir pantalla, tutorial, leer mis fotos y buscar en youtube',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });
  });

  group('submenus', () {
    testWidgets('1 · Asistencia lists its options and reads them aloud',
        (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Asistencia');

      expect(find.text('Volver'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 1, Asistencia'), findsOneWidget,
          reason: 'title with the option number');
      expect(find.bySemanticsLabel('Opción 1, Ponme al día'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 2, Compartir pantalla'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Opción 3, Tutorial'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 4, Leer mis fotos'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 5, Buscar en YouTube'), findsOneWidget);
      expect(
        tts.spoken.last,
        'Asistencia. Hay 5 opciones. Opción 1, ponme al día. '
        'Opción 2, compartir pantalla. Opción 3, tutorial. Opción 4, leer mis fotos. '
        'Opción 5, buscar en youtube.',
      );
      expect(find.text('Mantén presionado para hablar'), findsOneWidget,
          reason: 'voice button also in submenus');
    });

    testWidgets('with TalkBack on, the submenu is not read by the app',
        (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

      await pumpHome(tester);
      await openCategory(tester, 'Asistencia');

      expect(tts.spoken, isNot(contains(startsWith('Asistencia.'))));
    });

    testWidgets('"Volver" returns to the home', (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'WhatsApp');
      expect(find.text('¿Qué necesitas?'), findsNothing);

      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();

      expect(find.text('¿Qué necesitas?'), findsOneWidget);
    });

    testWidgets('2 · Información: the time is spoken and shown big',
        (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Información');

      await tapText(tester, 'Qué hora es');

      expect(tts.spoken.last, 'Son las 10:30');
      expect(find.text('Son las 10:30'), findsOneWidget);
    });

    testWidgets('the shown answer is cleared when going back', (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Información');
      await tapText(tester, 'Batería');
      expect(find.text('Tienes 80 por ciento de batería'), findsOneWidget);

      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();

      expect(find.text('Tienes 80 por ciento de batería'), findsNothing);
    });

    testWidgets('3 · WhatsApp really opens WhatsApp', (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'WhatsApp');

      await tapText(tester, 'Abrir WhatsApp');

      expect(whatsapp.opened, 1);
      expect(tts.spoken, contains('Abriendo WhatsApp'));
    });

    testWidgets('WhatsApp not installed shows the accessible error dialog',
        (tester) async {
      whatsapp.error = AppError(
        category: ErrorCategory.platformChannel,
        code: 'NOT_FOUND',
        userMessage: 'WhatsApp no está instalado en este dispositivo',
      );
      await pumpHome(tester);
      await openCategory(tester, 'WhatsApp');

      await tapText(tester, 'Abrir WhatsApp');
      // ErrorHandlerService habla con el TTS real antes del diálogo: su canal
      // nativo responde con tiempo real, no con el reloj del test
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();

      expect(find.text('WhatsApp no está instalado en este dispositivo'),
          findsWidgets);
    });
  });

  group('3 · WhatsApp (recientes y agenda)', () {
    testWidgets('has "Abrir WhatsApp", "Mis contactos" and "Chats sin leer"', (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'WhatsApp');

      expect(find.bySemanticsLabel('Opción 1, Abrir WhatsApp'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 2, Mis contactos'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 3, Chats sin leer'), findsOneWidget);
      expect(tts.spoken.last,
          'WhatsApp. Hay 4 opciones. Opción 1, abrir whatsapp. '
              'Opción 2, mis contactos. Opción 3, chats sin leer. '
              'Opción 4, whatsapp con todos los chats.');
    });

    testWidgets('"Mis contactos" opens the contacts screen', (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'WhatsApp');

      await tapText(tester, 'Mis contactos');
      await tester.pumpAndSettle();

      expect(find.text('María'), findsWidgets,
          reason: 'the favorites screen lists the saved contact');
    });

    test('"chat de María" opens that recent chat by phone number',
        () async {
      await provider.runCommand(
        CommandType.openWhatsApp,
        parameters: {'contact': 'maria'},
      );

      expect(whatsapp.chatsOpened, ['+34600111222']);
      expect(whatsapp.opened, 0, reason: 'opens the chat, not the main screen');
      expect(tts.spoken.last, 'Abriendo chat de María');
    });

    group('"chat de ..." searches the whole phone agenda', () {
      test('a single contact with one mobile opens its chat directly', () async {
        // "Pérez" no es reciente, pero sí un contacto de la agenda
        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'pérez'},
        );

        expect(whatsapp.chatsOpened, ['+34600333444']);
        expect(tts.spoken.last, 'Abriendo chat de María Pérez');
        expect(navigated, isEmpty);
      });

      test('a chat opened by voice is saved as a recent by itself', () async {
        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'pérez'},
        );

        expect(contacts.contacts.first.name, 'María Pérez');
        expect(contacts.contacts.first.phoneNumber, '+34600333444');
      });

      test('a chat that fails to open is not saved as a recent', () async {
        whatsapp.error = AppError(
          category: ErrorCategory.platformChannel,
          code: 'NOT_FOUND',
          userMessage: 'WhatsApp no está instalado en este dispositivo',
        );

        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'pérez'},
        );

        expect(contacts.contacts.any((c) => c.name == 'María Pérez'), isFalse);
      });

      test('several contacts match: opens the search to choose', () async {
        // "z" aparece en López, Pérez, Gómez y Ruiz, y en ningún reciente
        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'z'},
        );

        expect(whatsapp.chatsOpened, isEmpty, reason: 'ambiguous: nothing opened');
        final screen = navigated.single as ContactSearchScreen;
        expect(screen.initialQuery, 'z');
        expect(tts.spoken.last, 'Encontré 4 contactos. Elige uno.');
      });

      test('one contact with several numbers and no mobile: asks which', () async {
        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'gómez'},
        );

        expect(whatsapp.chatsOpened, isEmpty);
        expect((navigated.single as ContactSearchScreen).initialQuery, 'gómez');
        expect(tts.spoken.last, contains('varios números'));
      });

      test('one contact with two mobiles: asks which', () async {
        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'ruiz'},
        );

        expect(whatsapp.chatsOpened, isEmpty);
        expect(navigated.single, isA<ContactSearchScreen>());
      });

      test('nobody with that name: says so and shows it', () async {
        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'Pedro'},
        );

        expect(whatsapp.chatsOpened, isEmpty);
        expect(navigated, isEmpty);
        expect(tts.spoken.last, 'No encontré a Pedro en tus contactos.');
        expect(provider.lastResponse, contains('Pedro'));
      });

      test('contact saved while the app is open: reloads the agenda and finds it', () async {
        const pedro = DeviceContact(
          id: 'c-pedro',
          name: 'Pedro Ramírez',
          phones: [
            DevicePhone(
              raw: '600 55 66 77',
              international: '+34600556677',
              isMobile: true,
              label: 'Móvil',
            ),
          ],
        );
        final loadsBefore = deviceService.loads;
        // El usuario lo guarda en la agenda del teléfono con la app ya abierta
        deviceService.contacts = [...deviceService.contacts, pedro];

        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'Pedro'},
        );

        expect(deviceService.loads, loadsBefore + 1, reason: 'recargó la agenda una vez');
        expect(whatsapp.chatsOpened, isNotEmpty);
        expect(tts.spoken, isNot(contains('No encontré a Pedro en tus contactos.')));
        expect(tts.spoken.last, contains('Pedro Ramírez'));
      });

      test('still not there after reloading: reloads once, then says it was not found', () async {
        final loadsBefore = deviceService.loads;

        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'Pedro'},
        );

        expect(deviceService.loads, loadsBefore + 1);
        expect(tts.spoken.where((t) => t.startsWith('No encontré')).length, 1);
        expect(tts.spoken.last, 'No encontré a Pedro en tus contactos.');
      });

      test('a contact already in the agenda does not trigger a reload', () async {
        final loadsBefore = deviceService.loads;

        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'López'},
        );

        expect(deviceService.loads, loadsBefore);
      });

      test('no permission: explains and goes to "Mis contactos" (no dialog)',
          () async {
        deviceService.access = ContactsAccess.notDetermined;
        await deviceContacts.refresh();

        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'pérez'},
        );

        expect(deviceService.requests, 0,
            reason: 'the system dialog is only shown from the contacts screen');
        expect(whatsapp.chatsOpened, isEmpty);
        expect(tts.spoken.last, contains('necesito ver tus contactos'));
        expect(navigated.single, isA<WhatsAppScreen>());
      });

      test('recent chats still win over the agenda', () async {
        await provider.runCommand(
          CommandType.openWhatsApp,
          parameters: {'contact': 'maria'},
        );

        // El reciente "María" (+34600111222) se abre sin buscar en la agenda
        expect(whatsapp.chatsOpened, ['+34600111222']);
        expect(navigated, isEmpty);
      });
    });

    test('no contact: just opens WhatsApp', () async {
      await provider.runCommand(CommandType.openWhatsApp);

      expect(whatsapp.opened, 1);
      expect(whatsapp.chatsOpened, isEmpty);
    });

    test('opening a chat fails: the error is published for the screen',
        () async {
      whatsapp.error = AppError(
        category: ErrorCategory.platformChannel,
        code: 'NOT_FOUND',
        userMessage: 'WhatsApp no está instalado en este dispositivo',
      );

      await provider.runCommand(
        CommandType.openWhatsApp,
        parameters: {'contact': 'maria'},
      );

      expect(provider.takePendingError()!.code, 'NOT_FOUND');
    });
  });

  group('4 · Configuración', () {
    testWidgets('"Reiniciar datos móviles" is the first option (1) of Configuración',
        (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Configuración');

      expect(find.bySemanticsLabel('Opción 1, Reiniciar datos móviles'),
          findsOneWidget);
    });

    testWidgets('volume row has separate "Bajar" and "Subir" buttons',
        (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Configuración');

      expect(find.bySemanticsLabel('Opción 2, Volumen de la voz'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Bajar volumen'), findsOneWidget);
      expect(find.bySemanticsLabel('Subir volumen'), findsOneWidget);
      expect(
        tester.getSize(find.bySemanticsLabel('Subir volumen')).height,
        greaterThanOrEqualTo(80),
      );
    });

    testWidgets('"Silencio" leaves the voice at 10% (never fully silent)',
        (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Configuración');

      await tapText(tester, 'Silencio');

      expect(tts.volume, closeTo(0.1, 0.001));
      expect(tts.spoken.last, contains('10 por ciento'));
    });

    testWidgets('"Bajar" never goes below 10%', (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Configuración');
      await tapText(tester, 'Silencio');

      await tapText(tester, 'Bajar');

      expect(tts.volume, closeTo(0.1, 0.001));
      expect(tts.spoken.last, 'La voz ya está al mínimo, 10 por ciento');
    });

    testWidgets('"Subir" raises the voice volume and says the new level',
        (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Configuración');
      await tapText(tester, 'Silencio');

      await tapText(tester, 'Subir');

      expect(tts.volume, closeTo(0.2, 0.001));
      expect(tts.spoken.last, 'Volumen al 20 por ciento');
      expect(find.text('Volumen al 20 por ciento'), findsOneWidget);
    });

    testWidgets('"Alto contraste" switches the theme', (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Configuración');

      await tapText(tester, 'Alto contraste');
      await tester.pumpAndSettle();

      expect(theme.isHighContrast, isTrue);
      expect(tts.spoken.last, 'Cambiando a alto contraste');

      // El menú sigue usable en alto contraste (la respuesta visible acorta
      // la lista: hay que desplazarse hasta la última opción)
      await tester.scrollUntilVisible(find.text('Alto contraste'), 100);
      expect(find.bySemanticsLabel('Opción 5, Alto contraste'), findsOneWidget);
    });
  });

  group('4 · Configuración: velocidad de la voz', () {
    testWidgets('has "Más lenta" and "Más rápida" as the last option (6)',
        (tester) async {
      await pumpHome(tester);
      await openCategory(tester, 'Configuración');
      // La sexta opción queda debajo: la lista solo dibuja lo visible
      await tester.scrollUntilVisible(find.text('Velocidad de la voz'), 100);

      expect(find.bySemanticsLabel('Opción 6, Velocidad de la voz'),
          findsOneWidget);
      expect(find.bySemanticsLabel('Voz más lenta'), findsOneWidget);
      expect(find.bySemanticsLabel('Voz más rápida'), findsOneWidget);
    });

    test('"más lenta" lowers one step and says the new level', () async {
      final before = tts.speed;
      await provider.runCommand(CommandType.decreaseSpeechSpeed);

      expect(tts.speed, closeTo(before - TTSConfig.speedStep, 0.001));
      final level = TTSConfig.speedLevel(tts.speed);
      expect(tts.spoken.last,
          'Voz más lenta. Velocidad $level de ${TTSConfig.speedLevels}');
      expect(provider.lastResponse, tts.spoken.last);
    });

    test('"más rápida" raises one step', () async {
      final before = tts.speed;
      await provider.runCommand(CommandType.increaseSpeechSpeed);

      expect(tts.speed, closeTo(before + TTSConfig.speedStep, 0.001));
      expect(tts.spoken.last, startsWith('Voz más rápida'));
    });

    test('it stops at the slowest and the fastest', () async {
      await tts.setSpeed(TTSConfig.minSpeed);
      await provider.runCommand(CommandType.decreaseSpeechSpeed);
      expect(tts.speed, TTSConfig.minSpeed);
      expect(tts.spoken.last, 'La voz ya está a la velocidad mínima');

      await tts.setSpeed(TTSConfig.maxSpeed);
      await provider.runCommand(CommandType.increaseSpeechSpeed);
      expect(tts.speed, TTSConfig.maxSpeed);
      expect(tts.spoken.last, 'La voz ya está a la velocidad máxima');
    });

    test('many presses never leave the allowed range', () async {
      for (var i = 0; i < 30; i++) {
        await provider.runCommand(CommandType.increaseSpeechSpeed);
      }
      expect(tts.speed, TTSConfig.maxSpeed);
      for (var i = 0; i < 30; i++) {
        await provider.runCommand(CommandType.decreaseSpeechSpeed);
      }
      expect(tts.speed, TTSConfig.minSpeed);
    });
  });

  testWidgets('tutorial explains the numbered menu', (tester) async {
    await pumpHome(tester);
    await openCategory(tester, 'Asistencia');

    await tapText(tester, 'Tutorial');

    final tutorial = tts.spoken.last;
    expect(tutorial, contains('Opción 1, Asistencia. Opción 2, Información.'));
    expect(tutorial, contains('para leer tus fotos, toca 1 y luego 4'));
  });

  group('Estado del teléfono (botón de la cabecera)', () {
    testWidgets('hay un botón de información arriba a la derecha', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHome(tester);
      await tester.pump();

      // El botón y el título son nodos distintos para TalkBack
      expect(
        find.bySemanticsLabel('Estado del teléfono, para quien ayuda'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('¿Qué necesitas?'), findsOneWidget);

      final title = tester.getTopLeft(find.text('¿Qué necesitas?'));
      final buttonBox = tester.getRect(find.byKey(const ValueKey('phone-status-button')));
      expect(buttonBox.center.dx, greaterThan(tester.view.physicalSize.width / 2 / tester.view.devicePixelRatio));
      expect((buttonBox.center.dy - title.dy).abs(), lessThan(60));
      // Área táctil cómoda
      final size = tester.getSize(find.byKey(const ValueKey('phone-status-button')));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      handle.dispose();
    });

    testWidgets('sin nada pendiente no hay punto de aviso', (tester) async {
      await pumpHome(tester);
      await tester.pump();
      expect(find.byKey(const ValueKey('phone-status-missing-dot')), findsNothing);
    });

    testWidgets('si falta algo, aparece un punto de aviso', (tester) async {
      phoneService.states[PhoneCheckId.accessibility] = PhoneCheckState.denied;
      await pumpHome(tester);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('phone-status-missing-dot')), findsOneWidget);
    });

    testWidgets('al tocarlo abre la pantalla Estado del teléfono', (tester) async {
      await pumpHome(tester);
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('phone-status-button')));
      await tester.pumpAndSettle();

      expect(find.byType(PhoneStatusScreen), findsOneWidget);
      expect(find.text('Estado del teléfono'), findsWidgets);
    });
  });

  group('permisos al abrir la app por primera vez', () {
    testWidgets('los pide todos, avisando antes por voz', (tester) async {
      phoneStorage.done = false;
      for (final id in PhoneCheckId.values) {
        phoneService.states[id] = PhoneCheckState.denied;
      }
      await pumpHome(tester);
      await tester.pumpAndSettle();

      expect(tts.spoken.first, contains('permisos'));
      expect(phoneService.requested, [
        PhoneCheckId.microphone,
        PhoneCheckId.contacts,
        PhoneCheckId.photos,
        PhoneCheckId.notifications,
      ]);
    });

    testWidgets('si falta la accesibilidad lo explica y ofrece ir a Ajustes',
        (tester) async {
      phoneStorage.done = false;
      phoneService.states[PhoneCheckId.accessibility] = PhoneCheckState.denied;
      await pumpHome(tester);
      await tester.pumpAndSettle();

      expect(find.text('Un último paso'), findsOneWidget);
      await tester.tap(find.text('Activar ahora'));
      await tester.pumpAndSettle();

      expect(phoneService.settingsOpened, [PhoneCheckId.accessibility]);
      expect(find.text('Un último paso'), findsNothing);
    });

    testWidgets('"Más tarde" cierra el aviso sin abrir Ajustes', (tester) async {
      phoneStorage.done = false;
      phoneService.states[PhoneCheckId.accessibility] = PhoneCheckState.denied;
      await pumpHome(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Más tarde'));
      await tester.pumpAndSettle();

      expect(phoneService.settingsOpened, isEmpty);
      expect(find.text('Un último paso'), findsNothing);
    });

    testWidgets('las veces siguientes no vuelve a pedir nada', (tester) async {
      phoneService.states[PhoneCheckId.microphone] = PhoneCheckState.denied;
      await pumpHome(tester);
      await tester.pumpAndSettle();

      expect(phoneService.requested, isEmpty);
      expect(tts.spoken, isEmpty);
      expect(find.text('Un último paso'), findsNothing);
    });
  });
}
