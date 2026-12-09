import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_category.dart';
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

    testWidgets('several numbers and no mobile: asks which one, then opens it',
        (tester) async {
      await pump(tester, const ContactSearchScreen());
      await tester.pump();

      await tapText(tester, 'Juan Gómez');
      await tester.pumpAndSettle();
      expect(find.textContaining('tiene varios números'), findsOneWidget);
      expect(find.textContaining('+34912345678'), findsOneWidget);
      expect(find.textContaining('+34913456789'), findsOneWidget);

      await tester.tap(find.textContaining('+34913456789'));
      await tester.pumpAndSettle();

      expect(whatsapp.chatsOpened, ['+34913456789'],
          reason: 'the number the user chose, not the first one');
      expect(favorites.contacts.single.phoneNumber, '+34913456789');
    });

    testWidgets('cancelling the number choice does nothing', (tester) async {
      await pump(tester, const ContactSearchScreen());
      await tester.pump();

      await tapText(tester, 'Ana Ruiz');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(whatsapp.chatsOpened, isEmpty);
      expect(favorites.contacts, isEmpty);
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
