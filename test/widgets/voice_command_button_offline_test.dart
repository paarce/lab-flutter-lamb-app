import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/config/app_colors.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/tts/tts_service.dart';
import 'package:lamb/widgets/voice_command_button.dart';
import 'package:provider/provider.dart';

import '../helpers/image_reader_fakes.dart';

void main() {
  late FakeTTSService tts;
  late ConnectivityService connectivity;
  late VoiceCommandProvider provider;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter_tts'), (_) async => 1);
    tts = FakeTTSService();
    connectivity = ConnectivityService(probe: () async => true);
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      connectivityService: connectivity,
    );
  });

  Future<void> pumpButton(WidgetTester tester) => tester.pumpWidget(
        MaterialApp(
          home: MultiProvider(
            providers: [
              ChangeNotifierProvider<VoiceCommandProvider>.value(value: provider),
              Provider<TTSService>.value(value: tts),
            ],
            child: const Scaffold(body: VoiceCommandButton()),
          ),
        ),
      );

  Color? buttonColor(WidgetTester tester) {
    final container = tester.widgetList<Container>(find.byType(Container)).firstWhere(
          (c) => c.decoration is BoxDecoration && (c.decoration as BoxDecoration).borderRadius != null,
        );
    return (container.decoration as BoxDecoration).color;
  }

  testWidgets('con internet el botón es el normal', (tester) async {
    await pumpButton(tester);
    expect(find.text('Mantén presionado para hablar'), findsOneWidget);
    expect(buttonColor(tester), isNot(AppColors.voiceOffline));
  });

  testWidgets('sin internet el botón se pone naranja y lo dice', (tester) async {
    final handle = tester.ensureSemantics();
    connectivity.reportOffline();
    await pumpButton(tester);

    expect(buttonColor(tester), AppColors.voiceOffline);
    expect(find.text('Sin internet. Mantén presionado para hablar'), findsOneWidget);
    expect(find.text('Sin internet: solo entiendo frases sencillas'), findsOneWidget);
    expect(find.byIcon(Icons.wifi_off), findsOneWidget);
    expect(
      find.bySemanticsLabel('Sin internet. Mantén presionado para hablar'),
      findsOneWidget,
    );

    // Vuelve internet: el botón recupera su aspecto
    await connectivity.check();
    await tester.pump();
    expect(buttonColor(tester), isNot(AppColors.voiceOffline));
    expect(find.byIcon(Icons.wifi_off), findsNothing);
    handle.dispose();
  });
}
