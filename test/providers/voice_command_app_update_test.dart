import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/app_update.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/app_update_service.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/voice_command_log.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/voice_log_fakes.dart';

class FakeAppUpdateService implements AppUpdateService {
  AppUpdateCheckResult checkResult = const AppUpdateCheckResult(AppUpdateCheck.upToDate, currentBuild: 5);
  AppUpdateStart startResult = AppUpdateStart.started;

  /// Respuestas sucesivas de `progress()`; la última se repite
  List<AppUpdateProgress> progressSteps = [const AppUpdateProgress(AppUpdateState.downloaded, percent: 100)];

  bool signInWorks = true;
  int checks = 0;
  int signIns = 0;
  int installs = 0;
  int _progressCalls = 0;
  int build = 5;
  int startedFrom = 0;
  bool cleared = false;

  /// Resultado del 2.º intento tras iniciar sesión
  AppUpdateCheckResult? afterSignIn;

  @override
  Future<AppUpdateCheckResult> check() async {
    checks++;
    if (checks > 1 && afterSignIn != null) return afterSignIn!;
    return checkResult;
  }

  @override
  Future<bool> signIn() async {
    signIns++;
    return signInWorks;
  }

  @override
  Future<AppUpdateStart> install() async {
    installs++;
    return startResult;
  }

  @override
  Future<AppUpdateProgress> progress() async {
    final i = _progressCalls < progressSteps.length ? _progressCalls : progressSteps.length - 1;
    _progressCalls++;
    return progressSteps[i];
  }

  @override
  Future<int> currentBuild() async => build;

  @override
  Future<int> startedFromBuild() async => startedFrom;

  @override
  Future<void> clearStartedFrom() async {
    cleared = true;
    startedFrom = 0;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late FakeAppUpdateService update;
  late MemoryVoiceLogStore store;
  late VoiceCommandProvider provider;

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);
    tts = FakeTTSService();
    update = FakeAppUpdateService();
    store = MemoryVoiceLogStore();
    provider = VoiceCommandProvider(
      sttService: FakeSpeechService(),
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      appUpdateService: update,
      voiceCommandLog: VoiceCommandLog(store: store, uploader: FakeVoiceLogUploader()),
      // El TTS falso se queda "hablando": no hay nada que esperar
      speechWaitMax: Duration.zero,
      updatePollEvery: Duration.zero,
      updateMaxWait: const Duration(seconds: 2),
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(flutterTtsChannel, null);
  });

  group('buscar actualización', () {
    test('ya tiene la última', () async {
      await provider.runCommand(CommandType.checkAppUpdate);
      expect(tts.spoken.first, 'Voy a buscar si hay una versión nueva.');
      expect(tts.spoken.last, 'Ya tienes la última versión, la 5.');
      expect(update.installs, 0);
    });

    test('hay una nueva: dice cuál, cómo instalarla y NO instala', () async {
      update.checkResult = const AppUpdateCheckResult(AppUpdateCheck.available, currentBuild: 4, newBuild: 5);
      await provider.runCommand(CommandType.checkAppUpdate);
      expect(tts.spoken.last, contains('Hay una versión nueva, la 5. Tú tienes la 4.'));
      expect(tts.spoken.last, contains('actualiza la app'));
      expect(tts.spoken.last, contains('toca 4 y luego 7'));
      expect(update.installs, 0, reason: 'buscar nunca instala');
    });

    test('sin sesión de Google: lo explica, abre el inicio de sesión y vuelve a buscar', () async {
      update.checkResult = const AppUpdateCheckResult(AppUpdateCheck.signInNeeded, currentBuild: 4);
      update.afterSignIn = const AppUpdateCheckResult(AppUpdateCheck.available, currentBuild: 4, newBuild: 5);
      await provider.runCommand(CommandType.checkAppUpdate);

      expect(tts.spoken.any((t) => t.contains('inicies sesión con tu cuenta de Google')), isTrue);
      expect(update.signIns, 1);
      expect(update.checks, 2);
      expect(tts.spoken.last, contains('Hay una versión nueva, la 5.'));
    });

    test('si no se inicia la sesión, no se queda en bucle', () async {
      update.checkResult = const AppUpdateCheckResult(AppUpdateCheck.signInNeeded);
      update.signInWorks = false;
      await provider.runCommand(CommandType.checkAppUpdate);
      expect(update.signIns, 1);
      expect(update.checks, 1);
      expect(tts.spoken.last, contains('No se ha iniciado la sesión de Google'));
    });

    test('cada problema tiene su mensaje, y se anota en el registro', () async {
      final cases = {
        AppUpdateCheck.apiDisabled: 'Falta activar un servicio de Firebase',
        AppUpdateCheck.network: 'Comprueba que tienes internet',
        AppUpdateCheck.failed: 'Inténtalo más tarde',
        AppUpdateCheck.unsupported: 'solo funciona en teléfonos Android',
      };
      for (final entry in cases.entries) {
        tts.spoken.clear();
        update.checkResult = AppUpdateCheckResult(entry.key);
        await provider.runCommand(CommandType.checkAppUpdate);
        expect(tts.spoken.last, contains(entry.value), reason: entry.key.name);
      }
    });
  });

  group('instalar actualización', () {
    setUp(() {
      update.checkResult = const AppUpdateCheckResult(AppUpdateCheck.available, currentBuild: 4, newBuild: 5);
    });

    test('avisa antes (no tocar el teléfono, la app se cierra) y lanza la instalación', () async {
      await provider.runCommand(CommandType.installAppUpdate);

      expect(tts.spoken.any((t) =>
          t.contains('Hay una versión nueva, la 5. Voy a instalarla.') &&
          t.contains('No toques el teléfono') &&
          t.contains('ábrela otra vez')), isTrue);
      expect(update.installs, 1);
      expect(tts.spoken, contains('La descarga ya está. Ahora se instala.'));
    });

    test('ya tiene la última: no instala nada', () async {
      update.checkResult = const AppUpdateCheckResult(AppUpdateCheck.upToDate, currentBuild: 5);
      await provider.runCommand(CommandType.installAppUpdate);
      expect(update.installs, 0);
      expect(tts.spoken.last, 'Ya tienes la última versión, la 5.');
    });

    test('sin accesibilidad: avisa de que tendrá que pulsar Actualizar', () async {
      update.startResult = AppUpdateStart.startedManual;
      await provider.runCommand(CommandType.installAppUpdate);
      expect(tts.spoken.any((t) => t.contains('aparecerá un aviso del teléfono') && t.contains('toca Actualizar')), isTrue);
    });

    test('avisa a mitad de la descarga y cuando termina', () async {
      update.progressSteps = const [
        AppUpdateProgress(AppUpdateState.downloading, percent: 20),
        AppUpdateProgress(AppUpdateState.downloading, percent: 60),
        AppUpdateProgress(AppUpdateState.downloaded, percent: 100),
      ];
      await provider.runCommand(CommandType.installAppUpdate);
      expect(tts.spoken.where((t) => t == 'Voy por la mitad de la descarga.'), hasLength(1));
      expect(tts.spoken.where((t) => t == 'La descarga ya está. Ahora se instala.'), hasLength(1));
    });

    test('si la descarga falla, lo dice y para', () async {
      update.progressSteps = const [AppUpdateProgress(AppUpdateState.failed, failure: 'download_failed')];
      await provider.runCommand(CommandType.installAppUpdate);
      expect(tts.spoken.last, contains('No he podido descargar la actualización'));
    });

    test('si se cancela la instalación, lo dice', () async {
      update.progressSteps = const [AppUpdateProgress(AppUpdateState.failed, failure: 'install_canceled')];
      await provider.runCommand(CommandType.installAppUpdate);
      expect(tts.spoken.last, 'La instalación se canceló. Si quieres, vuelve a pedirla.');
    });

    test('si tarda demasiado, no se queda esperando para siempre', () async {
      update.progressSteps = const [AppUpdateProgress(AppUpdateState.downloading, percent: 10)];
      await provider.runCommand(CommandType.installAppUpdate);
      expect(tts.spoken.last, contains('está tardando demasiado'));
      expect(provider.state, VoiceCommandState.idle);
    });

    test('no se puede empezar', () async {
      update.startResult = AppUpdateStart.failed;
      await provider.runCommand(CommandType.installAppUpdate);
      expect(tts.spoken.last, contains('No he podido empezar la actualización'));
    });
  });

  group('al abrir la app tras actualizar', () {
    test('dice la versión nueva, una sola vez', () async {
      update.startedFrom = 4;
      update.build = 5;
      await provider.announceUpdateIfDone();
      expect(tts.spoken.single, 'La aplicación se ha actualizado. Ahora tienes la versión 5.');
      expect(update.cleared, isTrue);

      tts.spoken.clear();
      await provider.announceUpdateIfDone();
      expect(tts.spoken, isEmpty);
    });

    test('si no se completó, lo dice', () async {
      update.startedFrom = 5;
      update.build = 5;
      await provider.announceUpdateIfDone();
      expect(tts.spoken.single, 'La actualización no se completó. Sigues con la versión 5.');
    });

    test('si no se estaba actualizando, calla', () async {
      await provider.announceUpdateIfDone();
      expect(tts.spoken, isEmpty);
    });
  });
}
