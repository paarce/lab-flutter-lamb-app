import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/services/usage_analytics.dart';

class FakeBackend implements AnalyticsBackend {
  final events = <String, Map<String, Object>>{};
  final names = <String>[];
  final screens = <String>[];
  bool? collection;
  String? userId;

  @override
  Future<void> setCollectionEnabled(bool enabled) async => collection = enabled;
  @override
  Future<void> setUserId(String? id) async => userId = id;
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    names.add(name);
    events[name] = parameters;
  }

  @override
  Future<void> logScreen(String name) async => screens.add(name);
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('hola'));
}

void main() {
  late FakeBackend backend;
  late UsageAnalytics analytics;

  setUp(() {
    backend = FakeBackend();
    analytics = UsageAnalytics.forTesting(backend);
  });

  test('apagado por defecto: no envía nada', () async {
    analytics.featureUsed(area: 'whatsapp', feature: 'whatsapp_abrir_o_chat', source: 'button');
    analytics.screen('HomeScreen');
    analytics.appError(category: 'network', code: 'E1', service: 'X');
    analytics.phoneHealth({'accessibility': true});
    analytics.voiceResult(
      command: 'getTime',
      outcome: 'success',
      parsedBy: 'local',
      online: true,
      engine: 'elevenlabs',
    );
    await Future<void>.delayed(Duration.zero);
    expect(backend.names, isEmpty);
    expect(backend.screens, isEmpty);
  });

  test('al encender: activa la recogida y pone el identificador al azar', () async {
    await analytics.setEnabled(true, installId: 'abc123');
    expect(backend.collection, isTrue);
    expect(backend.userId, 'abc123');
    await analytics.setEnabled(false);
    expect(backend.collection, isFalse);
  });

  test('botón del menú y pantalla', () async {
    await analytics.setEnabled(true, installId: 'id');
    analytics.featureUsed(area: 'whatsapp', feature: 'whatsapp_abrir_o_chat', source: 'button');
    analytics.screen('HomeScreen');
    await Future<void>.delayed(Duration.zero);
    expect(backend.events['feature_used'],
        {'area': 'whatsapp', 'feature': 'whatsapp_abrir_o_chat', 'source': 'button'});
    expect(backend.screens, ['HomeScreen']);
  });

  test('resultado de voz: nunca lleva la transcripción', () async {
    await analytics.setEnabled(true, installId: 'id');
    analytics.voiceResult(
      command: 'openWhatsAppChat',
      outcome: 'failed',
      reason: 'contact_not_found',
      parsedBy: 'local',
      online: false,
      engine: 'on_device',
    );
    await Future<void>.delayed(Duration.zero);
    final p = backend.events['voice_result']!;
    expect(p['online'], 0);
    expect(p['reason'], 'contact_not_found');
    expect(p.keys, isNot(contains('transcript')));
    expect(p.keys, isNot(contains('originalText')));
  });

  test('estado del teléfono: una sola vez por arranque, con 1 y 0', () async {
    await analytics.setEnabled(true, installId: 'id');
    analytics.phoneHealth({'accessibility': false, 'microphone': true});
    analytics.phoneHealth({'accessibility': true});
    await Future<void>.delayed(Duration.zero);
    expect(backend.names.where((n) => n == 'phone_health'), hasLength(1));
    expect(backend.events['phone_health'], {'accessibility': 0, 'microphone': 1});
  });

  test('los textos largos se recortan a 100 caracteres', () async {
    await analytics.setEnabled(true, installId: 'id');
    analytics.appError(category: 'c', code: 'x' * 300, service: 's');
    await Future<void>.delayed(Duration.zero);
    expect((backend.events['app_error']!['code'] as String).length, 100);
  });

  testWidgets('nombra la pantalla por su clase *Screen', (tester) async {
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [UsageScreenObserver(analytics: analytics)],
      home: const HomeScreen(),
    ));
    await analytics.setEnabled(true, installId: 'id');
    final context = tester.element(find.byType(Scaffold));
    expect(UsageScreenObserver.screenNameOf(context), isNull,
        reason: 'desde dentro de la pantalla no hay otra más abajo');
    final route = ModalRoute.of(context)!;
    expect(UsageScreenObserver.screenNameOf(route.subtreeContext), 'HomeScreen');
  });

  test('función usada: área, función y de dónde vino', () async {
    await analytics.setEnabled(true, installId: 'id');
    analytics.featureUsed(area: 'telefono', feature: 'volumen_subir', source: 'button');
    await Future<void>.delayed(Duration.zero);
    expect(backend.events['feature_used'], {'area': 'telefono', 'feature': 'volumen_subir', 'source': 'button'});
  });

  test('lectura de Salud y lo que se hace después', () async {
    await analytics.setEnabled(true, installId: 'id');
    analytics.healthRead(subject: 'medicine', result: 'unreadable', detail: 'blurry');
    analytics.healthAction(subject: 'medicine', action: 'save', ok: true);
    await Future<void>.delayed(Duration.zero);
    expect(backend.events['health_read'], {'subject': 'medicine', 'result': 'unreadable', 'detail': 'blurry'});
    expect(backend.events['health_action'], {'subject': 'medicine', 'action': 'save', 'ok': 1});
  });

  testWidgets('un menú con nombre propio se anota con ese nombre', (tester) async {
    await analytics.setEnabled(true, installId: 'id');
    await tester.pumpWidget(MaterialApp(
      navigatorObservers: [UsageScreenObserver(analytics: analytics)],
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: 'Menu_Salud'),
              builder: (_) => const Scaffold(body: Text('salud')),
            ),
          ),
          child: const Text('ir'),
        ),
      ),
    ));
    await tester.tap(find.text('ir'));
    await tester.pumpAndSettle();
    expect(backend.screens, contains('Menu_Salud'));
  });
}
