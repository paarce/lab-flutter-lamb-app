import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/providers/remote_control_provider.dart';
import 'package:lamb/screens/remote_control_host_screen.dart';
import 'package:lamb/services/tts/tts_factory.dart';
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

  testWidgets('con el código ya generado, la flecha de volver termina la sesión', (tester) async {
    final provider = FakeRemoteControlProvider();
    await openScreen(tester, provider);
    expect(find.byType(SessionCodeDisplay), findsOneWidget, reason: 'ya hay un código para compartir');

    await tester.tap(find.bySemanticsLabel('Volver'));
    await settle(tester);

    expect(provider.endCalls, 1);
    expect(find.text('abrir'), findsOneWidget, reason: 'vuelve a la pantalla anterior');
    expect(tts.spoken.last, 'Has dejado de compartir tu pantalla.');
  });

  testWidgets('el gesto de atrás del sistema también la termina', (tester) async {
    final provider = FakeRemoteControlProvider();
    await openScreen(tester, provider);

    await tester.binding.handlePopRoute();
    await settle(tester);

    expect(provider.endCalls, 1);
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('con el familiar ya conectado, antes pregunta (un toque sin querer cortaría la ayuda)', (tester) async {
    final provider = FakeRemoteControlProvider(startStatus: RemoteControlStatus.connected);
    await openScreen(tester, provider);

    await tester.tap(find.bySemanticsLabel('Volver'));
    await settle(tester);
    expect(find.text('¿Terminar sesión?'), findsOneWidget);
    expect(provider.endCalls, 0);

    // Cancelar: sigue compartiendo
    await tester.tap(find.text('Cancelar'));
    await settle(tester);
    expect(provider.endCalls, 0);
    expect(find.text('abrir'), findsNothing);

    // Otra vez, y esta vez termina
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.tap(find.text('Terminar'));
    await settle(tester);
    expect(provider.endCalls, 1);
    expect(find.text('abrir'), findsOneWidget);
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

  testWidgets('red de seguridad: si la pantalla desaparece por otro camino, la sesión se termina', (tester) async {
    final provider = FakeRemoteControlProvider();
    await openScreen(tester, provider);

    // pop directo (como una navegación por voz o un popUntil): no pasa por el gesto de atrás
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await settle(tester);

    expect(provider.endCalls, 1);
    expect(provider.status, RemoteControlStatus.ended);
  });

  testWidgets('el botón "Terminar Sesión" sigue funcionando y no termina dos veces', (tester) async {
    final provider = FakeRemoteControlProvider();
    await openScreen(tester, provider);

    await tester.tap(find.bySemanticsLabel('Terminar Sesión'));
    await settle(tester);
    await tester.tap(find.text('Terminar'));
    await settle(tester);

    expect(provider.endCalls, 1, reason: 'la red de seguridad no repite lo que ya se hizo');
    expect(find.text('abrir'), findsOneWidget);
  });
}
