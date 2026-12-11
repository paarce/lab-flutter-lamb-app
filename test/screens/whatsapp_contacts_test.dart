import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/config/app_colors.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_category.dart';
import 'package:lamb/models/device_contact.dart';
import 'package:lamb/providers/contacts_provider.dart';
import 'package:lamb/providers/device_contacts_provider.dart';
import 'package:lamb/screens/contact_search_screen.dart';
import 'package:lamb/screens/whatsapp_screen.dart';
import 'package:lamb/services/device_contacts_service.dart';
import 'package:lamb/services/tts/tts_service.dart';
import 'package:lamb/services/whatsapp_service.dart';
import 'package:provider/provider.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/whatsapp_fakes.dart';

void main() {
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late FakeWhatsAppService whatsapp;
  late FakeDeviceContactsService deviceService;
  late DeviceContactsProvider device;
  late FakeContactStorageService storage;
  late ContactsProvider favorites;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    whatsapp = FakeWhatsAppService();
    deviceService = FakeDeviceContactsService(
      contacts: [lopez, perez, gomez, ruiz],
    );
    device = DeviceContactsProvider(service: deviceService);
    storage = FakeContactStorageService();
    favorites = ContactsProvider(storageService: storage);
    await favorites.init();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, null);
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<TTSService>.value(value: tts),
          Provider<WhatsAppService>.value(value: whatsapp),
          ChangeNotifierProvider<ContactsProvider>.value(value: favorites),
          ChangeNotifierProvider<DeviceContactsProvider>.value(value: device),
        ],
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('"Mis contactos" (permission, asked once with an explanation)', () {
    testWidgets('before the permission it explains and shows only that',
        (tester) async {
      deviceService.access = ContactsAccess.notDetermined;
      await pump(tester, const WhatsAppScreen());

      expect(find.textContaining('necesito ver tu agenda'), findsOneWidget);
      expect(find.text('Permitir ver contactos'), findsOneWidget);
      expect(find.text('Buscar en mis contactos'), findsNothing);
      expect(deviceService.requests, 0,
          reason: 'the system dialog only appears when the user taps the button');
    });

    testWidgets('accepting shows the recents and the search button',
        (tester) async {
      deviceService.access = ContactsAccess.notDetermined;
      await pump(tester, const WhatsAppScreen());

      await tapText(tester, 'Permitir ver contactos');

      expect(deviceService.requests, 1);
      expect(find.text('Recientes'), findsOneWidget);
      expect(find.text('Buscar en mis contactos'), findsOneWidget);
    });

    testWidgets('denied for good: offers Settings, not the dialog again',
        (tester) async {
      deviceService.access = ContactsAccess.permanentlyDenied;
      await pump(tester, const WhatsAppScreen());

      expect(find.text('Abrir Ajustes'), findsOneWidget);
      expect(find.text('Permitir ver contactos'), findsNothing);

      await tapText(tester, 'Abrir Ajustes');
      expect(deviceService.settingsOpened, 1);
      expect(deviceService.requests, 0);
    });

    testWidgets('with the permission already granted, nothing is asked',
        (tester) async {
      await pump(tester, const WhatsAppScreen());

      expect(find.text('Permitir ver contactos'), findsNothing);
      expect(find.text('Recientes'), findsOneWidget);
      expect(deviceService.requests, 0);
    });
  });

  group('recents (filled automatically, nothing to type or save)', () {
    testWidgets('empty state explains that chats appear here by themselves',
        (tester) async {
      await pump(tester, const WhatsAppScreen());

      expect(find.text('Aún no has abierto ningún chat'), findsOneWidget);
      expect(find.text('Agregar Contacto'), findsNothing);
      expect(find.textContaining('favorit'), findsNothing,
          reason: 'there are no manual favorites any more');
    });

    testWidgets('lists the recent chats, newest first', (tester) async {
      await favorites.recordChatOpened(
        id: 'c-lopez',
        name: 'María López',
        phoneNumber: '+584141112222',
        openedAt: DateTime(2026, 12, 1),
      );
      await favorites.recordChatOpened(
        id: 'c-gomez',
        name: 'Juan Gómez',
        phoneNumber: '+584143334444',
        openedAt: DateTime(2026, 12, 2),
      );
      await pump(tester, const WhatsAppScreen());

      expect(find.text('Recientes'), findsOneWidget);
      final newest = tester.getTopLeft(find.text('Juan Gómez')).dy;
      final oldest = tester.getTopLeft(find.text('María López')).dy;
      expect(newest, lessThan(oldest));
    });

    testWidgets('each recent is a numbered, high-contrast, different-color button',
        (tester) async {
      for (final (id, name, day) in [
        ('c-lopez', 'María López', 1),
        ('c-gomez', 'Juan Gómez', 2),
        ('c-ruiz', 'Ana Ruiz', 3),
      ]) {
        await favorites.recordChatOpened(
          id: id,
          name: name,
          phoneNumber: '+58414000000$day',
          openedAt: DateTime(2026, 12, day),
        );
      }
      await pump(tester, const WhatsAppScreen());

      // 1 = el más reciente
      expect(find.bySemanticsLabel('Opción 1, Ana Ruiz'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 2, Juan Gómez'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 3, María López'), findsOneWidget);

      Color? backgroundOf(String name) => tester
          .widget<Material>(find
              .ancestor(of: find.text(name), matching: find.byType(Material))
              .first)
          .color;

      expect(backgroundOf('Ana Ruiz'), AppColors.contactColor(0));
      expect(backgroundOf('Juan Gómez'), AppColors.contactColor(1));
      expect(backgroundOf('María López'), AppColors.contactColor(2));
      expect(backgroundOf('Ana Ruiz'), isNot(backgroundOf('Juan Gómez')));

      // Cada botón es grande
      final size = tester.getSize(find.bySemanticsLabel('Opción 1, Ana Ruiz'));
      expect(size.height, greaterThanOrEqualTo(96));
    });

    testWidgets('tapping a recent opens its chat and moves it to the top',
        (tester) async {
      await favorites.recordChatOpened(
        id: 'c-lopez',
        name: 'María López',
        phoneNumber: '+584141112222',
        openedAt: DateTime(2026, 12, 1),
      );
      await favorites.recordChatOpened(
        id: 'c-gomez',
        name: 'Juan Gómez',
        phoneNumber: '+584143334444',
        openedAt: DateTime(2026, 12, 2),
      );
      await pump(tester, const WhatsAppScreen());

      await tapText(tester, 'María López');

      expect(whatsapp.chatsOpened, ['+584141112222']);
      expect(favorites.contacts.first.id, 'c-lopez');
    });

    testWidgets('long press removes a recent after confirming', (tester) async {
      await favorites.recordChatOpened(
        id: 'c-lopez',
        name: 'María López',
        phoneNumber: '+584141112222',
      );
      await pump(tester, const WhatsAppScreen());

      await tester.longPress(find.text('María López'));
      await tester.pumpAndSettle();
      expect(find.textContaining('¿Quitar a María López'), findsOneWidget);

      await tester.tap(find.text('Quitar'));
      await tester.pumpAndSettle();

      expect(favorites.contacts, isEmpty);
    });
  });

  group('search in the phone agenda', () {
    testWidgets('lists the contacts and filters ignoring accents',
        (tester) async {
      await pump(tester, const ContactSearchScreen());
      await tester.pump();

      expect(find.text('María López'), findsOneWidget);
      expect(find.text('Juan Gómez'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'gomez');
      await tester.pump();

      expect(find.text('Juan Gómez'), findsOneWidget);
      expect(find.text('María López'), findsNothing);
    });

    testWidgets('opens already filtered when it comes from a voice command',
        (tester) async {
      await pump(tester, const ContactSearchScreen(initialQuery: 'maria'));
      await tester.pump();

      expect(find.text('María López'), findsOneWidget);
      expect(find.text('María Pérez'), findsOneWidget);
      expect(find.text('Juan Gómez'), findsNothing);
    });

    testWidgets('search results are numbered buttons of different colors',
        (tester) async {
      await pump(tester, const ContactSearchScreen());
      await tester.pump();

      // La agenda falsa devuelve López, Pérez, Gómez, Ruiz (el servicio real
      // los ordena alfabéticamente)
      expect(find.bySemanticsLabel('Opción 1, María López'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 2, María Pérez'), findsOneWidget);
      expect(find.bySemanticsLabel('Opción 3, Juan Gómez'), findsOneWidget);

      final first = tester.widget<Material>(find
          .ancestor(of: find.text('María López'), matching: find.byType(Material))
          .first);
      final second = tester.widget<Material>(find
          .ancestor(of: find.text('María Pérez'), matching: find.byType(Material))
          .first);
      expect(first.color, AppColors.contactColor(0));
      expect(second.color, AppColors.contactColor(1));
      expect(first.color, isNot(second.color));
    });

    testWidgets('a contact saved while the app is open shows up when the search opens',
        (tester) async {
      await device.refresh(); // la agenda ya estaba cargada (app abierta desde antes)
      final loadsBefore = deviceService.loads;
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
      deviceService.contacts = [...deviceService.contacts, pedro];

      await pump(tester, const ContactSearchScreen(initialQuery: 'Pedro'));
      await tester.pump();

      expect(deviceService.loads, loadsBefore + 1);
      expect(find.text('Pedro Ramírez'), findsOneWidget);
    });

    testWidgets('a nonexistent name says so', (tester) async {
      await pump(tester, const ContactSearchScreen(initialQuery: 'Pedro'));
      await tester.pump();

      expect(find.textContaining('No encontré ningún contacto'), findsOneWidget);
    });

    testWidgets('tapping a contact with one mobile opens its chat at once',
        (tester) async {
      await pump(tester, const ContactSearchScreen());
      await tester.pump();

      await tapText(tester, 'María López');
      await tester.pumpAndSettle();

      expect(whatsapp.chatsOpened, ['+34600111222'],
          reason: 'no extra menu: one tap, one chat');
      expect(find.text('Abrir chat'), findsNothing);
    });

    testWidgets('the opened chat is saved as a recent by itself',
        (tester) async {
      await pump(tester, const ContactSearchScreen());
      await tester.pump();

      await tapText(tester, 'María López');
      await tester.pumpAndSettle();

      final saved = favorites.contacts.single;
      expect(saved.id, 'c-lopez');
      expect(saved.name, 'María López');
      expect(saved.phoneNumber, '+34600111222');
      expect(saved.lastOpenedAt, isNotNull);
    });

    testWidgets('a chat that fails to open is NOT saved as a recent',
        (tester) async {
      whatsapp.error = AppError(
        category: ErrorCategory.platformChannel,
        code: 'NOT_FOUND',
        userMessage: 'WhatsApp no está instalado en este dispositivo',
      );
      await pump(tester, const ContactSearchScreen());
      await tester.pump();

      await tapText(tester, 'María López');
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();

      expect(favorites.contacts, isEmpty);
    });

    group('choosing among several numbers (modal for low vision)', () {
      testWidgets('options are numbered, in order, with a different color each',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();

        expect(find.textContaining('tiene varios números'), findsOneWidget);
        expect(find.bySemanticsLabel('Opción 1, 91 234 56 78'), findsOneWidget);
        expect(find.bySemanticsLabel('Opción 2, 91 345 67 89'), findsOneWidget);
        // El tipo de número (Casa, Trabajo) se ve debajo
        expect(find.text('Casa'), findsOneWidget);
        expect(find.text('Trabajo'), findsOneWidget);

        Color? backgroundOf(String text) => tester
            .widget<Material>(find
                .ancestor(of: find.text(text), matching: find.byType(Material))
                .first)
            .color;
        expect(backgroundOf('91 234 56 78'), AppColors.contactColor(0));
        expect(backgroundOf('91 345 67 89'), AppColors.contactColor(1));
      });

      testWidgets('there is NO "Cancelar" button: it closes by tapping outside',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Ana Ruiz');
        await tester.pumpAndSettle();
        expect(find.text('Cancelar'), findsNothing);

        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();

        expect(find.textContaining('tiene varios números'), findsNothing);
        expect(whatsapp.chatsOpened, isEmpty);
        expect(favorites.contacts, isEmpty);
      });

      testWidgets('a read-aloud button of another color is not an option',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();

        expect(find.text('Escuchar opciones'), findsOneWidget);
        // No lleva número: "Opción N" son solo los números de teléfono
        expect(find.bySemanticsLabel(RegExp('Opción \\d+, Escuchar')), findsNothing);

        final button = tester.widget<ElevatedButton>(find.ancestor(
          of: find.text('Escuchar opciones'),
          matching: find.byType(ElevatedButton),
        ));
        final readColor = button.style!.backgroundColor!.resolve({});
        expect(readColor, AppColors.menuBack);
        for (var i = 0; i < 2; i++) {
          expect(readColor, isNot(AppColors.contactColor(i)));
        }
      });

      testWidgets('the read-aloud button stays fixed at the bottom while the options scroll',
          (tester) async {
        deviceService.contacts = [
          DeviceContact(
            id: 'c-muchos',
            name: 'Pedro Muchos',
            phones: [
              for (var i = 0; i < 8; i++)
                DevicePhone(
                  raw: '0212 000 000$i',
                  international: '+58212000000$i',
                  isMobile: false,
                  label: 'Casa',
                ),
            ],
          ),
        ];
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Pedro Muchos');
        await tester.pumpAndSettle();

        final button = find.text('Escuchar opciones');
        final buttonBefore = tester.getTopLeft(button);
        final firstBefore = tester.getTopLeft(find.text('0212 000 0000'));

        // Con 8 números no caben: la última opción solo se ve desplazando
        expect(find.text('0212 000 0007').hitTestable(), findsNothing);

        await tester.drag(find.text('0212 000 0000'), const Offset(0, -400));
        await tester.pumpAndSettle();

        expect(tester.getTopLeft(button), buttonBefore,
            reason: 'the button does not move when the list scrolls');
        expect(tester.getTopLeft(find.text('0212 000 0000')), isNot(firstBefore),
            reason: 'the options did scroll');
        expect(button.hitTestable(), findsOneWidget,
            reason: 'always reachable');

        // Se llega a la última opción y se puede elegir
        await tester.scrollUntilVisible(find.text('0212 000 0007'), 100,
            scrollable: find.byType(Scrollable).last);
        await tester.tap(find.text('0212 000 0007'));
        await tester.pumpAndSettle();
        expect(whatsapp.chatsOpened, ['+582120000007']);
      });

      testWidgets('the fixed button reads the options and back still closes the modal',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();
        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();
        tts.spoken.clear();

        await tester.tap(find.text('Escuchar opciones'));
        await tester.pump();
        expect(tts.spoken.single, contains('Opción 1, Casa'));

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Escuchar opciones'), findsNothing);
        expect(whatsapp.chatsOpened, isEmpty);
      });

      testWidgets('the options are read aloud on open, digit by digit',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();
        tts.spoken.clear();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();

        expect(
          tts.spoken.last,
          'Juan Gómez tiene varios números. Elige uno. '
          'Opción 1, Casa, 9 1 2 3 4 5 6 7 8. '
          'Opción 2, Trabajo, 9 1 3 4 5 6 7 8 9.',
        );
      });

      testWidgets('the button reads them again', (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();
        tts.spoken.clear();

        await tester.tap(find.text('Escuchar opciones'));
        await tester.pump();

        expect(tts.spoken.single, contains('Opción 2, Trabajo'));
      });

      testWidgets('with TalkBack on, the app does not read them on its own',
          (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(accessibleNavigation: true);
        addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

        await pump(tester, const ContactSearchScreen());
        await tester.pump();
        tts.spoken.clear();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();

        expect(tts.spoken, isEmpty);
      });

      testWidgets('the Android back button / back swipe closes the modal only',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();
        expect(find.textContaining('tiene varios números'), findsOneWidget);

        // Lo que hace el sistema con el botón Atrás o el gesto de volver
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.textContaining('tiene varios números'), findsNothing,
            reason: 'the modal is closed');
        expect(find.text('Buscar contacto'), findsOneWidget,
            reason: 'the search screen is still there');
        expect(whatsapp.chatsOpened, isEmpty);
      });

      testWidgets('swiping back from the left edge (iOS gesture) closes the modal',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();
        expect(find.textContaining('tiene varios números'), findsOneWidget);

        await tester.dragFrom(const Offset(5, 400), const Offset(150, 0));
        await tester.pumpAndSettle();

        expect(find.textContaining('tiene varios números'), findsNothing);
        expect(find.text('Buscar contacto'), findsOneWidget,
            reason: 'only the modal closes, not the search screen');
        expect(whatsapp.chatsOpened, isEmpty);
      });

      testWidgets('a short swipe, or one that does not start at the edge, does not close it',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();

        // Corto, desde el borde
        await tester.dragFrom(const Offset(5, 400), const Offset(20, 0));
        await tester.pumpAndSettle();
        // Largo, pero desde el centro (por ejemplo, al desplazar el contenido)
        await tester.dragFrom(const Offset(200, 600), const Offset(150, 0));
        await tester.pumpAndSettle();

        expect(find.textContaining('tiene varios números'), findsOneWidget);
      });

      testWidgets('choosing a number still works inside the custom panel',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();
        await tester.tap(find.text('91 234 56 78'));
        await tester.pumpAndSettle();

        expect(whatsapp.chatsOpened, ['+34912345678']);
        expect(find.textContaining('tiene varios números'), findsNothing);
      });

      testWidgets('opening the modal takes the focus (keyboard) away from the search field',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        // El usuario ha escrito en el buscador: el teclado está abierto
        await tester.tap(find.byType(TextField));
        await tester.pump();
        await tester.enterText(find.byType(TextField), 'gomez');
        await tester.pump();
        expect(FocusManager.instance.primaryFocus, isNotNull);

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();

        expect(find.textContaining('tiene varios números'), findsOneWidget);
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.focusNode?.hasFocus ?? false, isFalse);
        final focus = FocusManager.instance.primaryFocus;
        expect(focus?.context?.widget is EditableText, isFalse,
            reason: 'the search field must not keep the focus (keyboard)');
      });

      testWidgets('closing the modal stops the voice', (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();
        final stopsBefore = tts.stops;

        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();

        expect(tts.stops, greaterThan(stopsBefore));
      });

      testWidgets('choosing an option opens that number (not the first one)',
          (tester) async {
        await pump(tester, const ContactSearchScreen());
        await tester.pump();

        await tapText(tester, 'Juan Gómez');
        await tester.pumpAndSettle();
        await tester.tap(find.text('91 345 67 89'));
        await tester.pumpAndSettle();

        expect(whatsapp.chatsOpened, ['+34913456789']);
        expect(favorites.contacts.single.phoneNumber, '+34913456789');
      });
    });

    testWidgets('without permission it shows the explanation instead',
        (tester) async {
      deviceService.access = ContactsAccess.notDetermined;
      await pump(tester, const ContactSearchScreen());

      expect(find.text('Permitir ver contactos'), findsOneWidget);
      expect(find.text('María López'), findsNothing);
    });
  });
}
