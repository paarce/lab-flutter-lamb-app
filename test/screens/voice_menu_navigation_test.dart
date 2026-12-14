import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/providers/phone_status_provider.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/screens/home_screen.dart';
import 'package:lamb/screens/menu_category_screen.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/tts/tts_service.dart';
import 'package:provider/provider.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/phone_status_fakes.dart';

/// "Abre la opción 4, 1" con las pantallas reales: el menú principal, las
/// categorías y otras pantallas encima.
void main() {
  const systemInfoChannel = MethodChannel('com.accessibilityapp/system_info');
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late VoiceCommandProvider provider;

  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    messenger.setMockMethodCallHandler(systemInfoChannel, (call) async {
      switch (call.method) {
        case 'getTime':
          return '10:30';
        case 'getDate':
          return 'martes 9 de diciembre';
      }
      return null;
    });
    tts = FakeTTSService();
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(systemInfoChannel, null)
      ..setMockMethodCallHandler(flutterTtsChannel, null);
  });

  Future<void> pumpHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final phoneStatus = PhoneStatusProvider(
      service: FakePhoneStatusService(),
      storage: MemoryPhoneStatusStorage(done: true),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<TTSService>.value(value: tts),
          ChangeNotifierProvider<VoiceCommandProvider>.value(value: provider),
          ChangeNotifierProvider<PhoneStatusProvider>.value(value: phoneStatus),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
  }

  /// Dice "abre la opción [path]" y deja correr la app mientras se ejecuta
  Future<void> say(WidgetTester tester, List<int> path) async {
    await tester.runAsync(() async {
      var done = false;
      unawaited(provider
          .runCommand(CommandType.openMenuOption, parameters: {'path': path})
          .whenComplete(() => done = true));
      for (var i = 0; i < 100 && !done; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        await tester.pump(const Duration(milliseconds: 30));
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets('menú principal + un número: abre esa categoría', (tester) async {
    await pumpHome(tester);
    await say(tester, [2]);

    expect(find.byType(MenuCategoryScreen), findsOneWidget);
    expect(tts.spoken.last, startsWith('Información. Hay 4 opciones.'));
  });

  testWidgets('menú principal + cadena: abre la categoría y pulsa la opción', (tester) async {
    await pumpHome(tester);
    await say(tester, [2, 1]);

    expect(find.byType(MenuCategoryScreen), findsOneWidget);
    expect(tts.spoken.last, 'Son las 10:30');
  });

  testWidgets('dentro de una categoría el número es una opción de esa categoría', (tester) async {
    await pumpHome(tester);
    await say(tester, [2]);
    await say(tester, [2]);

    expect(tts.spoken.last, 'Hoy es martes 9 de diciembre');
  });

  testWidgets('dentro de una categoría, una opción con dos botones pide cuál', (tester) async {
    await pumpHome(tester);
    await say(tester, [4]);
    await say(tester, [2]);

    expect(tts.spoken.last, 'Esa opción tiene 2 botones. Di "bajar volumen" o "subir volumen".');
  });

  testWidgets('dentro de una categoría, "opción 2, 1" elige el botón', (tester) async {
    await pumpHome(tester);
    await say(tester, [4]);
    await say(tester, [2, 1]);

    expect(tts.spoken.last, anyOf(contains('Volumen'), contains('volumen'), contains('mínimo')));
  });

  testWidgets('un número que no existe lo dice', (tester) async {
    await pumpHome(tester);
    await say(tester, [9]);
    expect(tts.spoken.last, 'El menú solo tiene 5 opciones.');

    await say(tester, [2]);
    await say(tester, [9]);
    expect(tts.spoken.last, 'En Información solo hay 4 opciones.');
  });

  testWidgets('con otra pantalla encima no actúa y lo explica', (tester) async {
    await pumpHome(tester);
    await say(tester, [2]);
    tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Otra pantalla'))),
        );
    await tester.pumpAndSettle();

    await say(tester, [1]);

    expect(tts.spoken.last, 'Ahora no estás en un menú. Toca Volver para ir al menú principal.');
    expect(provider.menuNavigator.current, isNull);
  });

  testWidgets('al volver al menú principal, vuelve a valer su nivel', (tester) async {
    await pumpHome(tester);
    await say(tester, [2]);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.byType(MenuCategoryScreen), findsNothing);

    await say(tester, [3]);

    expect(find.byType(MenuCategoryScreen), findsOneWidget);
    expect(tts.spoken.last, startsWith('WhatsApp. Hay'));
  });
}
