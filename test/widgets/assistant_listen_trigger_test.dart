import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/services/assistant_service.dart';
import 'package:lamb/widgets/assistant_listen_trigger.dart';

class _FakeAssistant implements AssistantService {
  bool pending = false;
  int consumed = 0;
  final _events = StreamController<void>.broadcast();

  @override
  Stream<void> get requests => _events.stream;

  @override
  Future<bool> consumeListenRequest() async {
    consumed++;
    final was = pending;
    pending = false;
    return was;
  }

  void notifyRequest() => _events.add(null);
}

void main() {
  late _FakeAssistant assistant;
  late int triggers;

  Future<void> pumpTrigger(WidgetTester tester) async {
    triggers = 0;
    await tester.pumpWidget(MaterialApp(
      home: AssistantListenTrigger(
        service: assistant,
        onTrigger: () => triggers++,
        child: const Scaffold(body: Text('menú')),
      ),
    ));
    await tester.pump();
  }

  setUp(() => assistant = _FakeAssistant());

  testWidgets('sin petición pendiente no pasa nada', (tester) async {
    await pumpTrigger(tester);
    expect(triggers, 0);
  });

  testWidgets('arranque en frío: la petición ya esperaba y se atiende una vez', (tester) async {
    assistant.pending = true;
    await pumpTrigger(tester);
    expect(triggers, 1);

    await tester.pump();
    expect(triggers, 1, reason: 'una petición, un disparo');
  });

  testWidgets('con la app abierta: llega el aviso y se atiende', (tester) async {
    await pumpTrigger(tester);

    assistant.pending = true;
    assistant.notifyRequest();
    await tester.pump();

    expect(triggers, 1);
  });

  testWidgets('al volver a primer plano con una petición pendiente', (tester) async {
    await pumpTrigger(tester);

    assistant.pending = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(triggers, 1);
  });

  testWidgets('aviso y "volver a primer plano" a la vez: solo una vez (la petición se consume)', (tester) async {
    await pumpTrigger(tester);

    assistant.pending = true;
    assistant.notifyRequest();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(triggers, 1);
  });

  testWidgets('dos peticiones seguidas son dos disparos', (tester) async {
    await pumpTrigger(tester);

    assistant.pending = true;
    assistant.notifyRequest();
    await tester.pump();
    assistant.pending = true;
    assistant.notifyRequest();
    await tester.pump();

    expect(triggers, 2);
  });

  testWidgets('el contenido se muestra tal cual', (tester) async {
    await pumpTrigger(tester);
    expect(find.text('menú'), findsOneWidget);
  });
}
