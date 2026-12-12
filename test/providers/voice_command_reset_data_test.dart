import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/mobile_data_service.dart';
import 'package:lamb/services/system_info_service.dart';

import '../helpers/image_reader_fakes.dart';

/// Reinicio de datos móviles falso: el resultado lo decide cada test
class FakeMobileDataService implements MobileDataService {
  FakeMobileDataService(this.result);

  MobileDataResetResult result;
  int resets = 0;

  /// Si se pone, el reinicio espera a que el test lo complete
  Completer<void>? hold;

  /// Lo que la voz había dicho cuando empezó el reinicio
  List<String> spokenAtStart = [];
  late FakeTTSService tts;

  @override
  Future<MobileDataResetResult> reset() async {
    resets++;
    spokenAtStart = List.of(tts.spoken);
    await hold?.future;
    return result;
  }
}

Future<void> settle([int ms = 40]) => Future.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late FakeMobileDataService mobileData;
  late ConnectivityService connectivity;
  late bool online;
  late VoiceCommandProvider provider;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    mobileData = FakeMobileDataService(MobileDataResetResult.ok)..tts = tts;
    online = true;
    connectivity = ConnectivityService(probe: () async => online);
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      connectivityService: connectivity,
      mobileDataService: mobileData,
      reconnectionCheckEvery: const Duration(milliseconds: 20),
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, null);
  });

  test('avisa de no tocar el teléfono ANTES de empezar y de éxito al terminar', () async {
    await provider.runCommand(CommandType.resetMobileData);

    expect(mobileData.resets, 1);
    expect(mobileData.spokenAtStart, hasLength(1));
    expect(mobileData.spokenAtStart.single, contains('No toques ni apagues el teléfono'));
    expect(tts.spoken[1], 'Listo. Los datos móviles se reiniciaron con éxito.');
    expect(provider.lastResponse, contains('éxito'));
    expect(provider.state, VoiceCommandState.idle);
  });

  test('mientras reinicia el botón de voz está ocupado', () async {
    mobileData.hold = Completer<void>();
    final run = provider.runCommand(CommandType.resetMobileData);
    await settle();

    expect(provider.isBusy, isTrue);
    expect(provider.state, VoiceCommandState.processing);

    mobileData.hold!.complete();
    await run;
    expect(provider.isBusy, isFalse);
  });

  test('tras reiniciar comprueba la conexión y avisa cuando vuelve internet', () async {
    online = false;
    connectivity.reportOffline();

    await provider.runCommand(CommandType.resetMobileData);
    online = true; // la señal vuelve unos segundos después
    await settle(150);

    expect(tts.spoken.last, 'Ya tienes internet.');
    expect(provider.isOffline, isFalse);
  });

  test('si no vuelve la señal lo dice, sin culpar al usuario', () async {
    online = false;
    await provider.runCommand(CommandType.resetMobileData);
    await settle(250);

    expect(tts.spoken.last, 'Todavía no hay señal. Puede tardar un poco más.');
  });

  test('datos que estaban apagados: solo los enciende y lo dice', () async {
    mobileData.result = MobileDataResetResult.wasOff;
    await provider.runCommand(CommandType.resetMobileData);

    expect(tts.spoken[1], 'Los datos móviles estaban apagados. Ya los he encendido.');
  });

  test('sin accesibilidad: explica qué falta y quién lo activa', () async {
    mobileData.result = MobileDataResetResult.serviceOff;
    await provider.runCommand(CommandType.resetMobileData);

    expect(tts.spoken.last, contains('permiso de accesibilidad'));
    expect(tts.spoken.last, contains('familiar'));
  });

  test('si los datos se quedan apagados lo avisa con claridad', () async {
    mobileData.result = MobileDataResetResult.leftOff;
    await provider.runCommand(CommandType.resetMobileData);

    expect(tts.spoken.last, startsWith('Atención: los datos móviles se han quedado apagados'));
  });

  test('no encontró el icono: pide ayuda a un familiar, sin términos técnicos', () async {
    for (final failure in [
      MobileDataResetResult.tileNotFound,
      MobileDataResetResult.panelFailed,
      MobileDataResetResult.toggleFailed,
      MobileDataResetResult.timeout,
      MobileDataResetResult.unreadable,
    ]) {
      tts.spoken.clear();
      mobileData.result = failure;
      await provider.runCommand(CommandType.resetMobileData);
      expect(
        tts.spoken.last,
        'No he podido reiniciar los datos móviles. Pide ayuda a un familiar.',
        reason: '$failure',
      );
    }
  });

  test('en iPhone dice que solo funciona en Android', () async {
    mobileData.result = MobileDataResetResult.unsupported;
    await provider.runCommand(CommandType.resetMobileData);

    expect(tts.spoken.last, 'Esto solo funciona en teléfonos Android.');
  });
}
