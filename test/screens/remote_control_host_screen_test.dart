import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/providers/remote_control_provider.dart';
import 'package:lamb/screens/remote_control_host_screen.dart';
import 'package:lamb/services/tts/tts_factory.dart';
import 'package:lamb/widgets/sharing_banner.dart';
import 'package:lamb/widgets/session_code_display.dart';
import 'package:provider/provider.dart';

import '../helpers/image_reader_fakes.dart';

/// Sesión de control remoto simulada: solo lo que usa la pantalla
class FakeRemoteControlProvider extends ChangeNotifier implements RemoteControlProvider {
  FakeRemoteControlProvider({this.startStatus = RemoteControlStatus.waitingForClient});

  /// Estado en el que queda al empezar la sesión
  final RemoteControlStatus startStatus;

  RemoteControlStatus _status = RemoteControlStatus.idle;
  int endCalls = 0;
  int startCalls = 0;

  @override
  RemoteControlStatus get status => _status;

  void setStatus(RemoteControlStatus value) {
    _status = value;
    notifyListeners();
  }

  @override
  String? get sessionCode => _status == RemoteControlStatus.idle || _status == RemoteControlStatus.ended ? null : '123456';

  @override
  String? get errorMessage => null;

  String? message;

  @override
  String? get helperMessage => message;

  @override
  AppError? get lastError => null;

  @override
  bool get captureDeclined => false;

  @override
  void consumeCaptureDeclined() {}

  @override
  void clearError() {}

  @override
  Future<String?> startRemoteSession() async {
    startCalls++;
    setStatus(startStatus);
    return '123456';
  }

  @override
  Future<void> endRemoteSession() async {
    endCalls++;
    setStatus(RemoteControlStatus.ended);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const flutterTtsChannel = MethodChannel('flutter_tts');
  late FakeTTSService tts;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    TTSFactory.setInstanceForTesting(tts);
  });

  tearDown(() {
    TTSFactory.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(flutterTtsChannel, null);
  });

  /// Hay un indicador que anima sin parar: `pumpAndSettle` no termina. Se avanza el reloj a mano
  /// (cubre diálogos, navegación y la espera de 500 ms al terminar).
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  /// Pantalla de inicio con un botón que abre "Compartir pantalla"
  Future<void> openScreen(WidgetTester tester, FakeRemoteControlProvider provider) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<RemoteControlProvider>.value(
        value: provider,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const RemoteControlHostScreen()),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await settle(tester);
  }

  testWidgets('con el código ya generado, la flecha de volver NO termina la sesión', (tester) async {
    final provider = FakeRemoteControlProvider();
    await openScreen(tester, provider);
    expect(find.byType(SessionCodeDisplay), findsOneWidget, reason: 'ya hay un código para compartir');

    await tester.tap(find.bySemanticsLabel('Volver'));
    await settle(tester);

    expect(provider.endCalls, 0, reason: 'la sesión sigue abierta');
    expect(provider.status, RemoteControlStatus.waitingForClient);
    expect(find.text('abrir'), findsOneWidget, reason: 'vuelve a la pantalla anterior');
    expect(tts.spoken.last, 'La sesión sigue abierta.');
  });

  testWidgets('el gesto de atrás del sistema tampoco la termina', (tester) async {
    final provider = FakeRemoteControlProvider();
    await openScreen(tester, provider);

    await tester.binding.handlePopRoute();
    await settle(tester);

    expect(provider.endCalls, 0);
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('con el familiar conectado, atrás sale sin preguntar y la sesión sigue', (tester) async {
    final provider = FakeRemoteControlProvider(startStatus: RemoteControlStatus.connected);
    await openScreen(tester, provider);

    await tester.tap(find.bySemanticsLabel('Volver'));
    await settle(tester);

    expect(find.text('¿Terminar sesión?'), findsNothing);
    expect(provider.endCalls, 0);
    expect(provider.status, RemoteControlStatus.connected);
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('al volver a entrar con la sesión en marcha, se ve tal cual y no se genera otro código', (tester) async {
    final provider = FakeRemoteControlProvider(startStatus: RemoteControlStatus.connected);
    await openScreen(tester, provider);
    expect(provider.startCalls, 1);

    await tester.tap(find.bySemanticsLabel('Volver'));
    await settle(tester);
    await tester.tap(find.text('abrir'));
    await settle(tester);

    expect(provider.startCalls, 1, reason: 'no se vuelve a iniciar nada');
    expect(find.byType(SessionCodeDisplay), findsOneWidget);
    expect(find.text('Terminar Sesión'), findsOneWidget);
  });

  testWidgets('desde la pantalla vuelta a abrir se puede terminar la sesión', (tester) async {
    final provider = FakeRemoteControlProvider(startStatus: RemoteControlStatus.connected);
    await openScreen(tester, provider);
    await tester.tap(find.bySemanticsLabel('Volver'));
    await settle(tester);
    await tester.tap(find.text('abrir'));
    await settle(tester);

    await tester.ensureVisible(find.text('Terminar Sesión'));
    await tester.tap(find.text('Terminar Sesión'));
    await settle(tester);
    await tester.tap(find.text('Terminar'));
    await settle(tester);

    expect(provider.endCalls, 1);
    expect(provider.status, RemoteControlStatus.ended);
  });

  testWidgets('el mensaje de quien ayuda se muestra en grande mientras dura la sesión', (tester) async {
    final provider = FakeRemoteControlProvider(startStatus: RemoteControlStatus.connected);
    await openScreen(tester, provider);
    expect(find.text('Tu familiar dice:'), findsNothing);

    provider.message = 'No toques la pantalla, te estoy ayudando.';
    provider.notifyListeners();
    await settle(tester);

    expect(find.text('Tu familiar dice:'), findsOneWidget);
    expect(find.text('No toques la pantalla, te estoy ayudando.'), findsOneWidget);

    provider.message = null;
    provider.notifyListeners();
    await settle(tester);
    expect(find.text('Tu familiar dice:'), findsNothing);
  });

  testWidgets('sin sesión en marcha, volver solo cierra la pantalla', (tester) async {
    final provider = FakeRemoteControlProvider(startStatus: RemoteControlStatus.idle);
    await openScreen(tester, provider);

    await tester.tap(find.bySemanticsLabel('Volver'));
    await settle(tester);

    expect(provider.endCalls, 0);
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('si la pantalla desaparece por otro camino, la sesión sigue en marcha', (tester) async {
    final provider = FakeRemoteControlProvider();
    await openScreen(tester, provider);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await settle(tester);

    expect(provider.endCalls, 0);
    expect(provider.status, RemoteControlStatus.waitingForClient);
  });

  group('aviso de los menús (SharingBanner)', () {
    Future<void> pumpBanner(WidgetTester tester, FakeRemoteControlProvider provider) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<RemoteControlProvider>.value(
          value: provider,
          child: const MaterialApp(home: Scaffold(body: Column(children: [SharingBanner()]))),
        ),
      );
    }

    testWidgets('sin sesión no se ve', (tester) async {
      await pumpBanner(tester, FakeRemoteControlProvider()..setStatus(RemoteControlStatus.idle));
      expect(find.text('Compartiendo pantalla'), findsNothing);
    });

    testWidgets('esperando al familiar: solo dice "Compartiendo pantalla", sin botón aparte', (tester) async {
      await pumpBanner(tester, FakeRemoteControlProvider()..setStatus(RemoteControlStatus.waitingForClient));
      expect(find.text('Compartiendo pantalla'), findsOneWidget);
      expect(find.byType(ElevatedButton), findsNothing, reason: 'todo el aviso es el botón');
      expect(find.text('Ver'), findsNothing);
    });

    testWidgets('con el familiar conectado dice lo mismo y desaparece al terminar', (tester) async {
      final provider = FakeRemoteControlProvider()..setStatus(RemoteControlStatus.connected);
      await pumpBanner(tester, provider);
      expect(find.text('Compartiendo pantalla'), findsOneWidget);

      provider.setStatus(RemoteControlStatus.ended);
      await tester.pump();
      expect(find.text('Compartiendo pantalla'), findsNothing);
    });

    testWidgets('tocar el aviso abre la sesión: mismo código y Terminar Sesión', (tester) async {
      final provider = FakeRemoteControlProvider(startStatus: RemoteControlStatus.connected)
        ..setStatus(RemoteControlStatus.connected);
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<RemoteControlProvider>.value(
          value: provider,
          child: const MaterialApp(home: Scaffold(body: Column(children: [SharingBanner()]))),
        ),
      );

      await tester.tap(find.text('Compartiendo pantalla'));
      await settle(tester);

      expect(find.byType(SessionCodeDisplay), findsOneWidget);
      expect(provider.startCalls, 0, reason: 'no se inicia otra sesión');
    });

    testWidgets('mide poco: una sola línea', (tester) async {
      await pumpBanner(tester, FakeRemoteControlProvider()..setStatus(RemoteControlStatus.connected));
      expect(tester.getSize(find.byType(SharingBanner)).height, lessThan(100));
    });

    testWidgets('sin proveedor de sesión (pruebas, pantallas sueltas) no falla', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SharingBanner())));
      expect(find.text('Compartiendo pantalla'), findsNothing);
    });
  });

  testWidgets('el botón "Terminar Sesión" sigue funcionando y no termina dos veces', (tester) async {
    final provider = FakeRemoteControlProvider();
    await openScreen(tester, provider);

    await tester.ensureVisible(find.text('Terminar Sesión'));
    await tester.tap(find.text('Terminar Sesión'));
    await settle(tester);
    await tester.tap(find.text('Terminar'));
    await settle(tester);

    expect(provider.endCalls, 1);
    expect(find.text('abrir'), findsOneWidget);
  });
}
