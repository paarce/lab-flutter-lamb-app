import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/phone_check.dart';
import 'package:lamb/providers/phone_status_provider.dart';
import 'package:lamb/models/voice_log_entry.dart';
import 'package:lamb/screens/phone_status_screen.dart';
import 'package:lamb/services/voice_command_log.dart';
import 'package:provider/provider.dart';

import '../helpers/phone_status_fakes.dart';
import '../helpers/voice_log_fakes.dart';

void main() {
  late FakePhoneStatusService service;
  late PhoneStatusProvider provider;

  Future<void> pumpScreen(WidgetTester tester, {double textScale = 1.0}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    provider = PhoneStatusProvider(
      service: service,
      storage: MemoryPhoneStatusStorage(done: true),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<PhoneStatusProvider>.value(
        value: provider,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: const PhoneStatusScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('todo concedido: lo dice y no ofrece botones de arreglo', (tester) async {
    service = FakePhoneStatusService();
    await pumpScreen(tester);

    expect(find.textContaining('Todo listo'), findsOneWidget);
    expect(find.text('Micrófono'), findsOneWidget);
    expect(find.text('Control remoto (Accesibilidad)'), findsOneWidget);
    expect(find.text('Permitir'), findsNothing);
    expect(find.text('Activar en Ajustes'), findsNothing);
    expect(find.textContaining('Ajuste restringido'), findsNothing);
  });

  testWidgets('muestra concedido, en parte y falta con texto, no solo color',
      (tester) async {
    service = FakePhoneStatusService(states: {
      PhoneCheckId.microphone: PhoneCheckState.granted,
      PhoneCheckId.photos: PhoneCheckState.limited,
      PhoneCheckId.contacts: PhoneCheckState.denied,
    });
    await pumpScreen(tester);

    expect(find.textContaining('Concedido · Necesario'), findsOneWidget);
    expect(find.textContaining('Solo en parte'), findsOneWidget);
    expect(find.textContaining('Falta · Necesario'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsWidgets);
    expect(find.byIcon(Icons.remove), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.text('Falta 1 cosa por activar.'), findsNothing);
    expect(find.textContaining('Falta 1 cosa'), findsOneWidget);
  });

  testWidgets('"Permitir" pide el permiso y la fila pasa a concedida', (tester) async {
    service = FakePhoneStatusService(states: {
      PhoneCheckId.contacts: PhoneCheckState.denied,
    });
    await pumpScreen(tester);

    await tester.tap(find.text('Permitir'));
    await tester.pumpAndSettle();

    expect(service.requested, [PhoneCheckId.contacts]);
    expect(find.text('Permitir'), findsNothing);
    expect(find.textContaining('Todo listo'), findsOneWidget);
  });

  testWidgets('permiso bloqueado: el botón lleva a Ajustes', (tester) async {
    service = FakePhoneStatusService(states: {
      PhoneCheckId.microphone: PhoneCheckState.blocked,
    });
    await pumpScreen(tester);

    expect(find.textContaining('hay que activarlo en Ajustes'), findsOneWidget);
    await tester.tap(find.text('Abrir Ajustes'));
    await tester.pumpAndSettle();

    expect(service.requested, isEmpty);
    expect(service.settingsOpened, [PhoneCheckId.microphone]);
  });

  testWidgets('accesibilidad sin activar: enlace a su pantalla de Ajustes y ayuda',
      (tester) async {
    service = FakePhoneStatusService(states: {
      PhoneCheckId.accessibility: PhoneCheckState.denied,
    });
    // Abrir Ajustes no lo activa: eso pasa después, fuera de la app
    service.answers[PhoneCheckId.accessibility] = PhoneCheckState.denied;
    await pumpScreen(tester);

    expect(find.textContaining('Ajuste restringido'), findsOneWidget);

    await tester.ensureVisible(find.text('Activar en Ajustes'));
    await tester.tap(find.text('Activar en Ajustes'));
    await tester.pumpAndSettle();
    // Abre Ajustes (la pantalla de accesibilidad); el estado cambia al volver
    expect(service.requested, [PhoneCheckId.accessibility]);

    await tester.ensureVisible(find.text('Información de la app'));
    await tester.tap(find.text('Información de la app'));
    await tester.pump();
    expect(service.appInfoOpened, 1);
  });

  testWidgets('al volver de Ajustes se actualiza solo', (tester) async {
    service = FakePhoneStatusService(states: {
      PhoneCheckId.accessibility: PhoneCheckState.denied,
    });
    await pumpScreen(tester);
    expect(find.text('Activar en Ajustes'), findsOneWidget);

    // El usuario lo activa en Ajustes y vuelve a la app
    service.states[PhoneCheckId.accessibility] = PhoneCheckState.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('Activar en Ajustes'), findsNothing);
    expect(find.text('Activado · Necesario'), findsOneWidget);
  });

  testWidgets('en iPhone solo muestra lo que existe allí', (tester) async {
    service = FakePhoneStatusService(supported: [
      PhoneCheckId.microphone,
      PhoneCheckId.contacts,
      PhoneCheckId.photos,
    ]);
    await pumpScreen(tester);

    expect(find.text('Micrófono'), findsOneWidget);
    expect(find.text('Control remoto (Accesibilidad)'), findsNothing);
    expect(find.text('Batería sin restricciones'), findsNothing);
  });

  testWidgets('con letra grande no se corta nada', (tester) async {
    service = FakePhoneStatusService(states: {
      for (final id in PhoneCheckId.values) id: PhoneCheckState.denied,
    });
    await pumpScreen(tester, textScale: 1.5);

    expect(tester.takeException(), isNull);
  });

  group('registro de comandos de voz', () {
    late MemoryVoiceLogStore store;
    late FakeVoiceLogUploader uploader;
    late VoiceCommandLog voiceLog;

    Future<void> pumpWithLog(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      store = MemoryVoiceLogStore();
      uploader = FakeVoiceLogUploader();
      voiceLog = VoiceCommandLog(store: store, uploader: uploader);
      await voiceLog.record(sampleEntry(transcript: 'abrir chat Ángela Cordero', outcome: VoiceOutcome.failed));
      await voiceLog.record(sampleEntry(transcript: 'dime la hora'));

      service = FakePhoneStatusService();
      provider = PhoneStatusProvider(
        service: service,
        storage: MemoryPhoneStatusStorage(done: true),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PhoneStatusProvider>.value(value: provider),
            ChangeNotifierProvider<VoiceCommandLog>.value(value: voiceLog),
          ],
          child: const MaterialApp(home: PhoneStatusScreen()),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    testWidgets('explica qué se guarda, está apagado por defecto y muestra lo último', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpWithLog(tester);

      expect(find.text('Registro de comandos de voz'), findsOneWidget);
      expect(find.textContaining('nombres de contactos'), findsOneWidget);
      expect(find.text('Guardados en este teléfono: 2'), findsOneWidget);
      expect(find.textContaining('"dime la hora"'), findsOneWidget);
      expect(find.textContaining('"abrir chat Ángela Cordero"'), findsOneWidget);
      expect(find.textContaining('falló'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      handle.dispose();
    });

    testWidgets('el interruptor activa la subida y se recuerda', (tester) async {
      await pumpWithLog(tester);

      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.pump();

      expect(voiceLog.remoteEnabled, isTrue);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      expect(uploader.uploaded, hasLength(2), reason: 'envía lo que ya estaba guardado');
    });
  });
}
